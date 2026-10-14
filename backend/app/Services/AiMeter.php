<?php

namespace App\Services;

use Illuminate\Support\Facades\DB;

class AiMeter
{
    private function transaction(int $userId, \Closure $fn)
    {
        // Production metering commits independently of request failures, so charged/failed attempts still consume quota.
        $name = DB::getDriverName() === 'pgsql' ? 'metering' : config('database.default');
        if ($name === 'metering') {
            config(['database.connections.metering' => config('database.connections.'.config('database.default'))]);
        }
        $db = DB::connection($name);

        return $db->transaction(function () use ($userId, $fn, $db) {
            if ($db->getDriverName() === 'pgsql') {
                $db->select("select set_config('app.user_id', ?, true)", [(string) $userId]);
            }

return $fn($db);
        });
    }

    public function reserve(int $userId): void
    {
        $this->transaction($userId, function ($db) use ($userId) {
            $period = now()->format('Y-m');
            $db->table('usage_counters')->insertOrIgnore(['user_id' => $userId, 'period' => $period, 'ai_requests' => 0, 'ai_tokens' => 0, 'created_at' => now(), 'updated_at' => now()]);
            $counter = $db->table('usage_counters')->where(['user_id' => $userId, 'period' => $period])->lockForUpdate()->first();
            abort_if($counter->ai_requests >= config('workspace.ai.monthly_requests'), 429, 'Monthly AI limit reached.');
            $db->table('usage_counters')->where('id', $counter->id)->increment('ai_requests', 1, ['updated_at' => now()]);
        });
    }

    public function tokens(int $userId, int $tokens): void
    {
        $this->transaction($userId, fn ($db) => $db->table('usage_counters')->where(['user_id' => $userId, 'period' => now()->format('Y-m')])->increment('ai_tokens', max(0, $tokens), ['updated_at' => now()]));
    }
}
