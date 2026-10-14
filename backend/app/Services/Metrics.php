<?php

namespace App\Services;

use Illuminate\Support\Facades\DB;

class Metrics
{
    public static function increment(int $userId, string $event): void
    {
        if (! config('workspace.telemetry_enabled')) {
            return;
        }
        $period = now()->format('Y-m');
        $pseudonym = hash_hmac('sha256', $period.':'.$userId, config('app.key'));
        $query = DB::table('usage_metrics')->where(['pseudonym' => $pseudonym, 'period' => $period, 'event' => $event]);
        DB::table('usage_metrics')->insertOrIgnore(['pseudonym' => $pseudonym, 'period' => $period, 'event' => $event, 'count' => 0, 'created_at' => now(), 'updated_at' => now()]);
        $query->increment('count', 1, ['updated_at' => now()]);
    }
}
