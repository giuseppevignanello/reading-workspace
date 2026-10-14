<?php

namespace App\Http\Controllers;

use App\Models\Subscription;
use App\Models\User;
use App\Services\SubscriptionAccess;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Stripe\Stripe;
use Stripe\Webhook;

class BillingController extends Controller
{
    private function stripe(string $method, string $path, array $data = [], ?string $key = null): array
    {
        $secret = config('workspace.billing.stripe_secret');
        abort_unless($secret, 503, 'Stripe billing is not configured.');
        $request = Http::timeout(20)->connectTimeout(5)->withToken($secret)->withHeaders(['Stripe-Version' => Stripe::getApiVersion()]);
        if ($key) {
            $request = $request->withHeaders(['Idempotency-Key' => $key]);
        }
        $response = $method === 'GET' ? $request->get('https://api.stripe.com/v1/'.$path) : $request->asForm()->post('https://api.stripe.com/v1/'.$path, $data);
        abort_unless($response->successful(), 502, 'Billing provider is temporarily unavailable.');

        return $response->json();
    }

    public function checkout(Request $request): array
    {
        $data = $request->validate(['request_id' => 'required|uuid']);
        $user = User::whereKey($request->user()->id)->lockForUpdate()->firstOrFail();
        abort_if(app(SubscriptionAccess::class)->active($user), 409, 'A subscription is already active. Manage the existing subscription.');
        $price = config('workspace.billing.stripe_price');
        $return = config('workspace.billing.web_url');
        abort_unless($price && $return, 503, 'Stripe checkout is not configured.');
        if (! $user->stripe_customer_id) {
            $customer = $this->stripe('POST', 'customers', ['email' => $user->email, 'metadata' => ['user_id' => (string) $user->id]], 'reading-customer-'.$user->id);
            $user->forceFill(['stripe_customer_id' => $customer['id']])->save();
        }
        $subscription = ['metadata' => ['user_id' => (string) $user->id]];
        // Trials are enabled by the operator and only once per account, never by client input.
        $days = (int) config('workspace.billing.trial_days', 0);
        if ($days > 0 && ! Subscription::where('user_id', $user->id)->exists()) {
            $subscription['trial_period_days'] = min($days, 30);
        }
        $session = $this->stripe('POST', 'checkout/sessions', ['mode' => 'subscription', 'customer' => $user->stripe_customer_id, 'client_reference_id' => (string) $user->id, 'line_items' => [['price' => $price, 'quantity' => 1]], 'subscription_data' => $subscription, 'allow_promotion_codes' => 'true', 'success_url' => $return.'?billing=success', 'cancel_url' => $return.'?billing=canceled'], 'reading-checkout-'.$user->id.'-'.$data['request_id']);

        return ['url' => $session['url']];
    }

    public function portal(Request $request): array
    {
        abort_unless($request->user()->stripe_customer_id, 422, 'No Stripe subscription is associated with this account.');
        $session = $this->stripe('POST', 'billing_portal/sessions', ['customer' => $request->user()->stripe_customer_id, 'return_url' => config('workspace.billing.web_url')]);

        return ['url' => $session['url']];
    }

    public function stripeWebhook(Request $request): array
    {
        $secret = config('workspace.billing.stripe_webhook_secret');
        abort_unless($secret, 503, 'Stripe webhook is not configured.');
        try {
            $event = Webhook::constructEvent($request->getContent(), $request->header('Stripe-Signature', ''), $secret);
        } catch (\Throwable) {
            abort(401, 'Invalid Stripe signature.');
        }
        if (! in_array($event->type, ['customer.subscription.created', 'customer.subscription.updated', 'customer.subscription.deleted'])) {
            return ['received' => true];
        }
        $object = $event->data->object;
        $id = $object->metadata->user_id ?? null;
        abort_unless(ctype_digit((string) $id), 422, 'Subscription account metadata is missing.');
        DB::transaction(function () use ($id, $object, $event) {
            $user = User::whereKey($id)->lockForUpdate()->firstOrFail();
            $this->tenant($user);
            abort_unless($user->stripe_customer_id === $object->customer, 409, 'Subscription customer does not match the account.');
            // Fetch current provider state under the owner lock; reordered notifications cannot roll back access.
            $subscription = $event->type === 'customer.subscription.deleted' ? $object->toArray() : $this->stripe('GET', 'subscriptions/'.rawurlencode($object->id));
            abort_unless(($subscription['customer'] ?? null) === $user->stripe_customer_id && ($subscription['metadata']['user_id'] ?? null) === (string) $user->id, 409, 'Subscription ownership mismatch.');
            $item = collect($subscription['items']['data'] ?? [])->first(fn ($item) => ($item['price']['id'] ?? null) === config('workspace.billing.stripe_price'));
            abort_unless($item, 422, 'Subscription price is not a workspace plan.');
            $end = $subscription['current_period_end'] ?? $item['current_period_end'] ?? $subscription['trial_end'] ?? null;
            $start = $subscription['current_period_start'] ?? $item['current_period_start'] ?? $subscription['start_date'] ?? null;
            abort_unless($start && $end, 422, 'Subscription period is missing.');
            $status = $subscription['status'];
            $this->save($user, 'stripe', $subscription['id'], ['kind' => $status === 'trialing' ? 'trial' : 'paid', 'status' => in_array($status, ['active', 'trialing']) ? $status : ($status === 'past_due' ? 'past_due' : 'expired'), 'starts_at' => Carbon::createFromTimestampUTC($start), 'ends_at' => Carbon::createFromTimestampUTC($end), 'cancel_at_period_end' => (bool) ($subscription['cancel_at_period_end'] ?? false)]);
        });

        return ['received' => true];
    }

    private function tenant(User $user): void
    {
        if (DB::getDriverName() === 'pgsql') {
            DB::select("select set_config('app.user_id', ?, true)", [(string) $user->id]);
        }
    }

    private function save(User $user, string $provider, string $externalId, array $data): void
    {
        $record = Subscription::where('provider', $provider)->where('external_id', $externalId)->first();
        if ($record) {
            abort_unless($record->user_id === $user->id, 409, 'Subscription ownership mismatch.');
        }
        Subscription::updateOrCreate(['provider' => $provider, 'external_id' => $externalId], $data + ['user_id' => $user->id, 'event_version' => ($record?->event_version ?? 0) + 1]);
        if (in_array($data['status'], ['active', 'trialing'])) {
            $user->forceFill(['cloud_purged_at' => null])->save();
        }
    }

    public function revenuecatWebhook(Request $request): array
    {
        $secret = config('workspace.billing.revenuecat_webhook_secret');
        abort_unless(is_string($secret) && strlen($secret) >= 32 && hash_equals('Bearer '.$secret, $request->header('Authorization', '')), 401, 'Invalid RevenueCat authorization.');
        $event = $request->validate(['event' => 'required|array', 'event.id' => 'required|string', 'event.app_user_id' => 'required|string', 'event.type' => 'required|string']);
        if ($event['event']['type'] === 'TEST') {
            return ['received' => true];
        }
        abort_unless(preg_match('/^reading-user-([1-9][0-9]*)$/', $event['event']['app_user_id'], $matches), 422, 'Use the authenticated workspace app user ID.');
        $user = User::findOrFail((int) $matches[1]);
        $this->refreshRevenuecat($user);

        return ['received' => true];
    }

    public function refreshMobile(Request $request): array
    {
        $this->refreshRevenuecat($request->user());

        return app(SubscriptionAccess::class)->snapshot($request->user());
    }

    private function refreshRevenuecat(User $user): void
    {
        $secret = config('workspace.billing.revenuecat_secret');
        abort_unless($secret, 503, 'App Store billing is not configured.');
        DB::transaction(function () use ($user, $secret) {
            User::whereKey($user->id)->lockForUpdate()->firstOrFail();
            $this->tenant($user);
            $response = Http::timeout(20)->connectTimeout(5)->withToken($secret)->get('https://api.revenuecat.com/v1/subscribers/reading-user-'.$user->id);
            abort_unless($response->successful(), 502, 'App Store billing verification is temporarily unavailable.');
            $subscriber = $response->json('subscriber');
            abort_unless(is_array($subscriber), 502, 'Invalid subscriber response.');
            $entitlement = $subscriber['entitlements'][config('workspace.billing.revenuecat_entitlement', 'premium')] ?? null;
            if (! $entitlement || empty($entitlement['expires_date'])) {
                Subscription::where('user_id', $user->id)->where('provider', 'revenuecat')->update(['status' => 'expired']);

                return;
            }
            $product = $entitlement['product_identifier'];
            $detail = $subscriber['subscriptions'][$product] ?? [];
            abort_unless(! empty($entitlement['purchase_date']), 502, 'Invalid entitlement period.');
            $end = Carbon::parse($entitlement['expires_date']);
            $start = Carbon::parse($entitlement['purchase_date']);
            $active = $end->isFuture() && empty($detail['refunded_at']);
            $kind = ($detail['period_type'] ?? '') === 'trial' ? 'trial' : (($detail['store'] ?? '') === 'promotional' ? 'promotional' : 'paid');
            $this->save($user, 'revenuecat', 'reading-user-'.$user->id, ['kind' => $kind, 'status' => $active ? ($kind === 'trial' ? 'trialing' : 'active') : 'expired', 'starts_at' => $start, 'ends_at' => $end, 'cancel_at_period_end' => ! empty($detail['unsubscribe_detected_at'])]);
        });
    }
}
