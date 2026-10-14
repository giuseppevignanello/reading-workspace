<?php

namespace App\Services;

use App\Models\Subscription;
use App\Models\User;
use Illuminate\Support\Facades\DB;

class SubscriptionAccess
{
    public function snapshot(User $user): array
    {
        return DB::transaction(function () use ($user) {
            if (DB::getDriverName() === 'pgsql') {
                DB::select("select set_config('app.user_id', ?, true)", [(string) $user->id]);
            }
            $now = now();
            $subscription = Subscription::where('user_id', $user->id)->where('starts_at', '<=', $now)->where('ends_at', '>', $now)->whereIn('status', ['active', 'trialing'])->orderByDesc('ends_at')->first();
            $latest = $subscription ?? Subscription::where('user_id', $user->id)->orderByDesc('ends_at')->first();

            return ['active' => $subscription !== null, 'provider' => $latest?->provider, 'checkout_available' => (bool) (config('workspace.billing.stripe_secret') && config('workspace.billing.stripe_price')), 'kind' => $latest?->kind, 'status' => $latest?->status ?? 'none', 'ends_at' => $latest?->ends_at?->toISOString(), 'cancel_at_period_end' => $latest?->cancel_at_period_end ?? false, 'retention_ends_at' => $latest?->ends_at?->copy()->addDays(config('workspace.cloud_retention_days', 90))->toISOString(), 'manage_url' => config('workspace.billing.manage_url') ?: null];
        });
    }

    public function active(User $user): bool
    {
        return $this->snapshot($user)['active'];
    }
}
