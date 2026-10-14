<?php

namespace App\Http\Controllers;

use App\Models\Subscription;
use App\Models\User;
use App\Services\SubscriptionAccess;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class SubscriptionController extends Controller
{
    public function show(Request $request): array
    {
        return app(SubscriptionAccess::class)->snapshot($request->user());
    }

    public function cancel(Request $request): array
    {
        $subscription = Subscription::where('user_id', $request->user()->id)->whereIn('status', ['active', 'trialing'])->where('ends_at', '>', now())->orderByDesc('ends_at')->lockForUpdate()->firstOrFail();
        abort_unless($subscription->provider === 'manual' && app()->environment('local', 'testing'), 503, 'Use the configured billing provider to cancel renewal. Cancellation is not yet confirmed.');
        $subscription->update(['cancel_at_period_end' => true]);

        return $this->show($request);
    }

    public function webhook(Request $request): JsonResponse
    {
        $secret = config('workspace.billing.webhook_secret');
        $timestamp = $request->header('X-Billing-Timestamp');
        $signature = $request->header('X-Billing-Signature');
        abort_unless(is_string($secret) && strlen($secret) >= 32 && ctype_digit($timestamp ?? '') && abs(time() - (int) $timestamp) <= 300 && is_string($signature) && hash_equals(hash_hmac('sha256', $timestamp.'.'.$request->getContent(), $secret), $signature), 401, 'Invalid billing signature.');
        $data = $request->validate(['user_id' => 'required|integer|exists:users,id', 'provider' => 'required|string|max:40|not_in:manual', 'external_id' => 'required|string|max:200', 'kind' => 'required|in:paid,trial,promotional', 'status' => 'required|in:active,trialing,past_due,canceled,expired', 'starts_at' => 'required|date', 'ends_at' => 'required|date|after:starts_at', 'cancel_at_period_end' => 'required|boolean', 'event_version' => 'required|integer|min:1']);
        DB::transaction(function () use ($data) {
            User::whereKey($data['user_id'])->lockForUpdate()->firstOrFail();
            if (DB::getDriverName() === 'pgsql') {
                DB::select("select set_config('app.user_id', ?, true)", [(string) $data['user_id']]);
            }
            $subscription = Subscription::where('provider', $data['provider'])->where('external_id', $data['external_id'])->first();
            if ($subscription) {
                abort_unless($subscription->user_id === $data['user_id'], 409, 'Subscription ownership mismatch.');
                if ($subscription->event_version >= $data['event_version']) {
                    return;
                }$subscription->update($data);
            } else {
                Subscription::create($data);
            }
            if (in_array($data['status'], ['active', 'trialing'])) {
                User::whereKey($data['user_id'])->update(['cloud_purged_at' => null]);
            }
        });

        return response()->json(['received' => true]);
    }
}
