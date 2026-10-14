<?php

namespace Tests\Feature;

use App\Models\Subscription;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Tests\TestCase;

class BillingProviderTest extends TestCase
{
    use RefreshDatabase;

    public function test_checkout_uses_server_price_and_customer_and_does_not_grant_access(): void
    {
        $user = User::factory()->create();
        $this->actingAs($user, 'sanctum');
        config(['workspace.billing.stripe_secret' => 'test-server-secret', 'workspace.billing.stripe_price' => 'price_workspace', 'workspace.billing.web_url' => 'https://reading.example/']);
        Http::preventStrayRequests();
        Http::fake(['https://api.stripe.com/v1/customers' => Http::response(['id' => 'cus_owner']), 'https://api.stripe.com/v1/checkout/sessions' => Http::response(['url' => 'https://checkout.stripe.com/test'])]);
        $this->postJson('/api/v1/billing/checkout', ['request_id' => (string) Str::uuid(), 'price' => 'price_attacker', 'user_id' => 999])->assertOk()->assertJsonPath('url', 'https://checkout.stripe.com/test');
        Http::assertSent(fn ($request) => $request->url() === 'https://api.stripe.com/v1/checkout/sessions' && $request['customer'] === 'cus_owner' && $request['line_items'][0]['price'] === 'price_workspace' && $request['subscription_data']['metadata']['user_id'] === (string) $user->id);
        $this->assertDatabaseCount('subscriptions', 0);
        $this->assertDatabaseHas('users', ['id' => $user->id, 'stripe_customer_id' => 'cus_owner']);
    }

    public function test_portal_uses_only_authenticated_customers_and_active_accounts_cannot_buy_again(): void
    {
        $user = User::factory()->create();
        $user->forceFill(['stripe_customer_id' => 'cus_owner'])->save();
        Subscription::factory()->create(['user_id' => $user->id]);
        $this->actingAs($user, 'sanctum');
        config(['workspace.billing.stripe_secret' => 'test-secret']);
        Http::preventStrayRequests();
        Http::fake(['https://api.stripe.com/v1/billing_portal/sessions' => Http::response(['url' => 'https://billing.stripe.com/test'])]);
        $this->postJson('/api/v1/billing/checkout', ['request_id' => (string) Str::uuid()])->assertConflict();
        $this->postJson('/api/v1/billing/portal', ['customer' => 'cus_other'])->assertOk();
        Http::assertSent(fn ($request) => $request['customer'] === 'cus_owner');
        Http::assertSentCount(1);
    }

    public function test_stripe_verifies_signatures_and_current_state_before_granting_or_canceling(): void
    {
        $user = User::factory()->create();
        $user->forceFill(['stripe_customer_id' => 'cus_owner'])->save();
        $secret = 'whsec_test_signature';
        config(['workspace.billing.stripe_secret' => 'test-secret', 'workspace.billing.stripe_webhook_secret' => $secret, 'workspace.billing.stripe_price' => 'price_workspace']);
        $subscription = ['id' => 'sub_owner', 'object' => 'subscription', 'customer' => 'cus_owner', 'metadata' => ['user_id' => (string) $user->id], 'status' => 'trialing', 'current_period_start' => time() - 10, 'current_period_end' => time() + 86400, 'cancel_at_period_end' => true, 'items' => ['data' => [['price' => ['id' => 'price_workspace']]]]];
        $event = ['id' => 'evt_verified', 'object' => 'event', 'type' => 'customer.subscription.updated', 'data' => ['object' => $subscription]];
        Http::preventStrayRequests();
        Http::fake(['https://api.stripe.com/v1/subscriptions/sub_owner' => Http::response($subscription)]);
        $this->postJson('/api/v1/billing/stripe/webhook', $event)->assertUnauthorized();
        Http::assertNothingSent();
        $body = json_encode($event);
        $timestamp = time();
        $signature = 't='.$timestamp.',v1='.hash_hmac('sha256', $timestamp.'.'.$body, $secret);
        $this->call('POST', '/api/v1/billing/stripe/webhook', [], [], [], ['CONTENT_TYPE' => 'application/json', 'HTTP_ACCEPT' => 'application/json', 'HTTP_STRIPE_SIGNATURE' => $signature], $body)->assertOk();
        $this->assertDatabaseHas('subscriptions', ['user_id' => $user->id, 'provider' => 'stripe', 'kind' => 'trial', 'status' => 'trialing', 'cancel_at_period_end' => true]);
        Http::assertSentCount(1);
    }

    public function test_revenuecat_refresh_uses_authenticated_id_and_verified_server_expiry(): void
    {
        $this->freezeTime();
        $user = User::factory()->create();
        $this->actingAs($user, 'sanctum');
        config(['workspace.billing.revenuecat_secret' => 'secret-server-key', 'workspace.billing.revenuecat_entitlement' => 'premium']);
        Http::preventStrayRequests();
        Http::fake(['https://api.revenuecat.com/v1/subscribers/reading-user-'.$user->id => Http::response(['subscriber' => ['entitlements' => ['premium' => ['product_identifier' => 'monthly', 'purchase_date' => now()->subDay()->toISOString(), 'expires_date' => now()->addMonth()->toISOString()]], 'subscriptions' => ['monthly' => ['period_type' => 'trial', 'unsubscribe_detected_at' => now()->toISOString()]]]])]);
        $this->postJson('/api/v1/billing/mobile/refresh', ['user_id' => 999, 'active' => true])->assertOk()->assertJsonPath('active', true)->assertJsonPath('kind', 'trial')->assertJsonPath('cancel_at_period_end', true);
        Http::assertSentCount(1);
        $this->assertDatabaseHas('subscriptions', ['user_id' => $user->id, 'provider' => 'revenuecat']);
    }

    public function test_revenuecat_webhook_rejects_unverified_calls_and_refresh_revokes_missing_entitlement(): void
    {
        $user = User::factory()->create();
        Subscription::factory()->create(['user_id' => $user->id, 'provider' => 'revenuecat']);
        config(['workspace.billing.revenuecat_webhook_secret' => str_repeat('s', 32), 'workspace.billing.revenuecat_secret' => 'server-key']);
        Http::preventStrayRequests();
        $body = ['event' => ['id' => 'event-1', 'type' => 'EXPIRATION', 'app_user_id' => 'reading-user-'.$user->id]];
        $this->postJson('/api/v1/billing/revenuecat/webhook', $body)->assertUnauthorized();
        Http::assertNothingSent();
        Http::fake(['https://api.revenuecat.com/v1/subscribers/reading-user-'.$user->id => Http::response(['subscriber' => ['entitlements' => []]])]);
        $this->withHeader('Authorization', 'Bearer '.str_repeat('s', 32))->postJson('/api/v1/billing/revenuecat/webhook', $body)->assertOk();
        $this->assertDatabaseHas('subscriptions', ['user_id' => $user->id, 'status' => 'expired']);
        Http::assertSentCount(1);
    }

    public function test_account_deletion_cannot_leave_an_external_subscription_renewing(): void
    {
        $user = User::factory()->create(['password' => Hash::make('longpassword123')]);
        Subscription::factory()->create(['user_id' => $user->id, 'provider' => 'stripe']);
        $this->actingAs($user, 'sanctum');
        $this->deleteJson('/api/v1/me', ['password' => 'longpassword123'])->assertConflict();
        $this->assertModelExists($user);
    }
}
