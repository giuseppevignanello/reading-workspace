<?php

namespace App\Console\Commands;

use App\Models\Subscription;
use App\Models\User;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class GrantCloudSubscription extends Command
{
    protected $signature = 'subscriptions:grant {email} {--days=30} {--kind=trial}';

    protected $description = 'Grant an explicit development-only cloud entitlement (never charges a payment method)';

    public function handle(): int
    {
        if (! app()->environment('local', 'testing')) {
            $this->error('Development grants are disabled in production.');

            return self::FAILURE;
        }
        $days = filter_var($this->option('days'), FILTER_VALIDATE_INT);
        $kind = $this->option('kind');
        if (! $days || $days < 1 || $days > 366 || ! in_array($kind, ['paid', 'trial', 'promotional'])) {
            $this->error('Invalid grant duration or kind.');

            return self::FAILURE;
        }
        $user = User::where('email', $this->argument('email'))->firstOrFail();
        DB::transaction(function () use ($user, $days, $kind) {
            if (DB::getDriverName() === 'pgsql') {
                DB::select("select set_config('app.user_id', ?, true)", [(string) $user->id]);
            }Subscription::create(['user_id' => $user->id, 'provider' => 'manual', 'external_id' => (string) Str::uuid(), 'kind' => $kind, 'status' => $kind === 'trial' ? 'trialing' : 'active', 'starts_at' => now(), 'ends_at' => now()->addDays($days)]);
        });
        $this->info('Development entitlement granted. No payment was created.');

        return self::SUCCESS;
    }
}
