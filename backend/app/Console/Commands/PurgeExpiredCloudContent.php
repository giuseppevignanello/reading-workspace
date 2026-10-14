<?php

namespace App\Console\Commands;

use App\Models\AiConversation;
use App\Models\CloudIdentity;
use App\Models\Collection;
use App\Models\Document;
use App\Models\Highlight;
use App\Models\MigrationBatch;
use App\Models\MigrationRecord;
use App\Models\Note;
use App\Models\ReadingProgress;
use App\Models\Subscription;
use App\Models\SyncOperation;
use App\Models\Tag;
use App\Models\User;
use App\Services\SubscriptionAccess;
use Carbon\Carbon;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class PurgeExpiredCloudContent extends Command
{
    protected $signature = 'subscriptions:purge {--execute : Permanently delete cloud content past retention}';

    protected $description = 'Dry-run expired subscription retention purge; local device content is never touched';

    public function handle(): int
    {
        $count = 0;
        foreach (User::whereNull('cloud_purged_at')->cursor() as $user) {
            DB::transaction(function () use ($user, &$count) {
                if (DB::getDriverName() === 'pgsql') {
                    DB::select("select set_config('app.user_id', ?, true)", [(string) $user->id]);
                }User::whereKey($user->id)->lockForUpdate()->firstOrFail();
                if (app(SubscriptionAccess::class)->active($user)) {
                    return;
                }$last = Subscription::where('user_id', $user->id)->max('ends_at');
                if (! $last || Carbon::parse($last)->addDays(config('workspace.cloud_retention_days', 90))->isFuture()) {
                    return;
                }$count++;
                if (! $this->option('execute')) {
                    return;
                }
                $keys = Document::withTrashed()->where('user_id', $user->id)->whereNotNull('file_storage_key')->pluck('file_storage_key')->merge(MigrationRecord::where('user_id', $user->id)->whereNotNull('file_storage_key')->pluck('file_storage_key'))->unique();
                foreach ($keys as $key) {
                    Storage::disk(config('workspace.storage_disk'))->delete($key);
                }
                Storage::disk(config('workspace.storage_disk'))->deleteDirectory('migrations/'.$user->id);
                foreach ([Note::class, Highlight::class, Document::class, Collection::class, Tag::class] as $model) {
                    $model::withTrashed()->where('user_id', $user->id)->forceDelete();
                }foreach ([ReadingProgress::class, AiConversation::class, SyncOperation::class, MigrationBatch::class, CloudIdentity::class] as $model) {
                    $model::where('user_id', $user->id)->delete();
                }$user->forceFill(['cloud_purged_at' => now()])->save();
            });
        }$this->info(($this->option('execute') ? 'Purged ' : 'Dry-run: eligible ').$count.' inactive cloud workspace(s).');

        return self::SUCCESS;
    }
}
