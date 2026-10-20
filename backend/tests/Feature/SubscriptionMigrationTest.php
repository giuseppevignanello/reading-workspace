<?php

namespace Tests\Feature;

use App\Jobs\ExtractDocument;
use App\Models\Document;
use App\Models\Note;
use App\Models\Subscription;
use App\Models\User;
use App\Services\ArticleExtractor;
use App\Services\SafeUrl;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Tests\TestCase;

class SubscriptionMigrationTest extends TestCase
{
    use RefreshDatabase;

    private function subscriber(): User
    {
        $user = User::factory()->create();
        Subscription::factory()->create(['user_id' => $user->id]);
        $this->actingAs($user, 'sanctum');

        return $user;
    }

    private function batch(array $payloads, array $files = []): array
    {
        $id = (string) Str::uuid();
        $manifest = [];
        $records = [];
        foreach ($payloads as $entity => $entries) {
            foreach ($entries as $uuid => $payload) {
                $json = json_encode($payload, JSON_UNESCAPED_UNICODE);
                $manifest[] = ['entity' => $entity, 'local_id' => $uuid, 'payload_hash' => hash('sha256', $json)] + (isset($files[$uuid]) ? ['file_hash' => hash('sha256', $files[$uuid]), 'file_size' => strlen($files[$uuid])] : []);
                $records[] = ['entity' => $entity, 'local_id' => $uuid, 'payload_json' => $json];
            }
        }
        $start = ['id' => $id, 'workspace_id' => (string) Str::uuid(), 'manifest' => $manifest];
        $this->postJson('/api/v1/migrations', $start)->assertCreated();

        return [$id, $records, $start];
    }

    public function test_migrated_deleted_notes_stay_hidden_and_acknowledged_with_document_snapshots(): void
    {
        $this->subscriber();
        $uuid = (string) Str::uuid();
        $draft = (string) Str::uuid();
        $key = (string) Str::uuid();
        [$id, $records] = $this->batch(['notes' => [
            $uuid => ['body' => 'Deleted thought', 'deleted_at' => now()->toISOString(), 'metadata_json' => ['note_key' => $key]],
            $draft => ['body' => 'Authored prose', 'metadata_json' => ['kind' => 'draft', 'references' => [['note_key' => $key, 'title' => 'Source', 'note_body' => 'Historical thought']]]],
        ]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $result = $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertOk();
        $noteId = $result->json('mappings.notes.'.$uuid);
        $this->assertNotNull($result->json('records.notes.'.$uuid.'.deleted_at'));
        $this->assertSoftDeleted('notes', ['id' => $noteId]);
        $this->getJson('/api/v1/notes')->assertJsonCount(1)->assertJsonPath('0.body', 'Authored prose')->assertJsonPath('0.metadata_json.references.0.note_body', 'Historical thought');
        $this->patchJson('/api/v1/notes/'.$noteId, ['version' => 1, 'body' => 'Revived'])->assertNotFound();
        $this->getJson('/api/v1/sync')->assertOk()->assertJsonCount(2, 'notes');
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertOk()->assertJsonPath('mappings.notes.'.$uuid, $noteId);
    }

    public function test_offline_deletion_checks_cloud_version_and_never_deletes_a_foreign_note(): void
    {
        $user = $this->subscriber();
        $note = Note::create(['user_id' => $user->id, 'body' => 'Latest cloud thought', 'version' => 3]);
        [$id, $records] = $this->batch(['notes' => [(string) Str::uuid() => ['body' => 'Old thought', 'remote_id' => $note->id, 'cloud_version' => 2, 'local_dirty' => true, 'deleted_at' => now()->toISOString()]]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertConflict();
        $this->assertNotSoftDeleted('notes', ['id' => $note->id]);
        $other = User::factory()->create();
        $foreign = Note::create(['user_id' => $other->id, 'body' => 'Private thought']);
        [$id, $records] = $this->batch(['notes' => [(string) Str::uuid() => ['body' => 'Private thought', 'remote_id' => $foreign->id, 'cloud_version' => 1, 'deleted_at' => now()->toISOString()]]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertUnprocessable();
        $this->assertNotSoftDeleted('notes', ['id' => $foreign->id]);
        $this->deleteJson('/api/v1/notes/'.$foreign->id)->assertNotFound();
        Subscription::where('user_id', $user->id)->update(['ends_at' => now()->subSecond()]);
        $this->deleteJson('/api/v1/notes/'.$note->id)->assertStatus(402);
    }

    public function test_acknowledged_offline_deletion_is_not_resurrected_by_stale_device_snapshots(): void
    {
        $user = $this->subscriber();
        $note = Note::create(['user_id' => $user->id, 'body' => 'Cloud thought']);
        $payload = ['body' => $note->body, 'remote_id' => $note->id, 'cloud_version' => 1, 'local_dirty' => true, 'deleted_at' => now()->toISOString()];
        $uuid = (string) Str::uuid();
        [$id, $records] = $this->batch(['notes' => [$uuid => $payload]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertOk();
        $this->assertSoftDeleted('notes', ['id' => $note->id]);
        // A fresh batch reusing the remote identity acknowledges the existing tombstone.
        [$id, $records] = $this->batch(['notes' => [$uuid => $payload]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertOk()->assertJsonPath('mappings.notes.'.$uuid, $note->id);
        unset($payload['deleted_at']);
        $payload['local_dirty'] = false;
        [$id, $records] = $this->batch(['notes' => [$uuid => $payload]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $result = $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertOk();
        $this->assertNotNull($result->json('records.notes.'.$uuid.'.deleted_at'));
        $payload['local_dirty'] = true;
        [$id, $records] = $this->batch(['notes' => [$uuid => $payload]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertConflict();
        $this->assertDatabaseCount('notes', 1);
        $this->getJson('/api/v1/notes')->assertExactJson([]);
    }

    public function test_account_does_not_grant_cloud_or_ai_and_export_remains_available(): void
    {
        $user = User::factory()->create();
        $this->actingAs($user, 'sanctum');
        Http::preventStrayRequests();
        $this->getJson('/api/v1/me')->assertOk()->assertJsonPath('entitlement.active', false);
        foreach (['documents', 'sync', 'search?q=test'] as $path) {
            $this->getJson('/api/v1/'.$path)->assertStatus(402)->assertJsonPath('code', 'subscription_required');
        }
        $this->postJson('/api/v1/ai/ask', ['document_id' => 1, 'question' => 'Why?'])->assertStatus(402);
        $this->getJson('/api/v1/export')->assertOk();
        Http::assertNothingSent();
        $this->assertDatabaseCount('subscriptions', 0);
    }

    public function test_trial_and_promotional_entitlements_expire_and_cancellation_keeps_period_access(): void
    {
        $this->freezeTime();
        $user = $this->subscriber();
        $subscription = Subscription::where('user_id', $user->id)->first();
        $subscription->update(['kind' => 'trial', 'ends_at' => now()->addMonth()]);
        $this->postJson('/api/v1/subscription/cancel')->assertOk()->assertJsonPath('active', true)->assertJsonPath('cancel_at_period_end', true);
        $this->travel(32)->days();
        $this->getJson('/api/v1/documents')->assertStatus(402);
        Subscription::factory()->create(['user_id' => $user->id, 'kind' => 'promotional']);
        $this->getJson('/api/v1/documents')->assertOk();
    }

    public function test_migration_keeps_empty_drafts_and_source_reference_snapshots(): void
    {
        $this->subscriber();
        $draft = (string) Str::uuid();
        $ref = ['title' => 'Original source', 'content_hash' => 'hash', 'quoted_text' => 'café', 'locator_json' => ['passage_id' => 'p0', 'start' => 0, 'end' => 4, 'content_hash' => 'hash']];
        [$id, $records] = $this->batch(['notes' => [$draft => ['body' => '', 'metadata_json' => ['kind' => 'draft', 'references' => [$ref]]]]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertSuccessful();
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertOk();
        $this->getJson('/api/v1/notes')->assertJsonPath('0.body', '')->assertJsonPath('0.metadata_json.kind', 'draft')->assertJsonPath('0.metadata_json.references.0', $ref);
    }

    public function test_shared_note_identity_and_independent_attachments_survive_migration(): void
    {
        $this->subscriber();
        $key = (string) Str::uuid();
        $note = (string) Str::uuid();
        $first = (string) Str::uuid();
        $second = (string) Str::uuid();
        $ref = ['title' => 'Source', 'note_key' => $key, 'note_body' => 'Historical text'];
        [$id, $records] = $this->batch(['notes' => [
            $first => ['body' => 'Authored', 'metadata_json' => ['kind' => 'draft', 'references' => [$ref]]],
            $note => ['body' => 'Current shared text', 'metadata_json' => ['note_key' => $key]],
            $second => ['body' => '', 'metadata_json' => ['kind' => 'draft', 'references' => [$ref]]],
        ]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $result = $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertOk();
        $result->assertJsonPath('records.notes.'.$note.'.metadata_json.note_key', $key)->assertJsonPath('records.notes.'.$first.'.metadata_json.references.0.note_key', $key)->assertJsonPath('records.notes.'.$second.'.metadata_json.references.0.note_key', $key);
        $this->assertSame('Current shared text', Note::find($result->json('mappings.notes.'.$note))->body);
    }

    public function test_migration_requires_subscription_and_owner_and_full_manifest(): void
    {
        $user = $this->subscriber();
        $uuid = (string) Str::uuid();
        [$id,$records] = $this->batch(['notes' => [$uuid => ['body' => 'Keep this']]]);
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertConflict();
        $this->assertDatabaseCount('notes', 0);
        $this->subscriber();
        $this->getJson('/api/v1/migrations/'.$id)->assertNotFound();
        $this->actingAs($user, 'sanctum');
        Subscription::where('user_id', $user->id)->update(['ends_at' => now()->subSecond()]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertStatus(402);
        $this->assertDatabaseCount('migration_records', 0);
    }

    public function test_complete_preserves_relations_passages_originals_and_is_idempotent(): void
    {
        Storage::fake('local');
        config(['workspace.storage_disk' => 'local']);
        $user = $this->subscriber();
        $doc = (string) Str::uuid();
        $note = (string) Str::uuid();
        $highlight = (string) Str::uuid();
        $group = (string) Str::uuid();
        $tag = (string) Str::uuid();
        $progress = (string) Str::uuid();
        $bytes = 'Original UTF-8 file café';
        $payloads = ['collections' => [$group => ['name' => 'Reading']], 'tags' => [$tag => ['name' => 'Ideas']], 'documents' => [$doc => ['title' => 'Local café', 'type' => 'text', 'captured_at' => now()->toISOString(), 'extraction_status' => 'ready', 'reading_status' => 'reading', 'archived' => false, 'extracted_text' => 'Local café', 'passages' => [['id' => 'local-p0', 'type' => 'p', 'text' => 'Local café']], 'content_hash' => 'original-hash', 'collection_ids' => [$group], 'tag_ids' => [$tag], 'custom' => ['preserve' => true]]], 'highlights' => [$highlight => ['document_id' => $doc, 'selected_text' => 'café', 'locator_json' => ['passage_id' => 'local-p0', 'start' => 6, 'end' => 10, 'content_hash' => 'original-hash'], 'color' => 'yellow', 'metadata_json' => ['removed' => true]]], 'notes' => [$note => ['body' => 'My note', 'document_id' => $doc, 'highlight_id' => $highlight]], 'reading_progress' => [$progress => ['document_id' => $doc, 'progress_value' => 0.4, 'position_data_json' => ['passage_id' => 'local-p0']]]];
        [$id,$records,$start] = $this->batch($payloads, [$doc => $bytes]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertConflict();
        $this->assertDatabaseCount('documents', 0);
        $this->post('/api/v1/migrations/'.$id.'/files/'.$doc, ['file' => UploadedFile::fake()->createWithContent('original.txt', $bytes)], ['Accept' => 'application/json'])->assertOk();
        $response = $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertOk()->assertJsonPath('status', 'completed');
        $remote = $response->json('mappings.documents.'.$doc);
        $response->assertJsonPath('records.highlights.'.$highlight.'.metadata_json.removed', true);
        $this->getJson('/api/v1/highlights')->assertExactJson([]);
        $this->assertDatabaseHas('notes', ['user_id' => $user->id, 'document_id' => $remote, 'body' => 'My note']);
        $this->assertDatabaseHas('reading_progress', ['document_id' => $remote, 'progress_value' => 0.4]);
        $this->assertSame('Local café', Document::find($remote)->passages[0]['text']);
        $this->assertSame(true, Document::find($remote)->metadata_json['local_snapshot']['custom']['preserve']);
        $this->get('/api/v1/documents/'.$remote.'/file')->assertOk()->assertContent($bytes);
        $this->postJson('/api/v1/migrations', $start)->assertOk()->assertJsonPath('status', 'completed');
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertOk()->assertJsonPath('mappings.documents.'.$doc, $remote);
        $this->assertDatabaseCount('documents', 1);
    }

    public function test_changed_cloud_version_preserves_local_draft_and_remote_note(): void
    {
        $user = $this->subscriber();
        $note = Note::create(['user_id' => $user->id, 'body' => 'New cloud edit', 'version' => 3]);
        $uuid = (string) Str::uuid();
        [$id,$records] = $this->batch(['notes' => [$uuid => ['body' => 'Local draft', 'cloud_version' => 2, 'remote_id' => $note->id]]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertConflict()->assertJsonPath('code', 'migration_conflict');
        $this->assertSame('New cloud edit', $note->fresh()->body);
        $this->assertDatabaseHas('migration_batches', ['id' => $id, 'status' => 'uploading']);
    }

    public function test_changed_record_hash_is_rejected_without_staging(): void
    {
        $this->subscriber();
        $uuid = (string) Str::uuid();
        [$id,$records] = $this->batch(['notes' => [$uuid => ['body' => 'Original']]]);
        $records[0]['payload_json'] = '{"body":"Changed"}';
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertUnprocessable();
        $this->assertDatabaseCount('migration_records', 0);
    }

    public function test_webhook_requires_signature_and_ignores_stale_versions(): void
    {
        $this->freezeTime();
        $user = User::factory()->create();
        $secret = str_repeat('s', 32);
        config(['workspace.billing.webhook_secret' => $secret]);
        $data = ['user_id' => $user->id, 'provider' => 'verified-adapter', 'external_id' => 'sub_example', 'kind' => 'trial', 'status' => 'trialing', 'starts_at' => now()->toISOString(), 'ends_at' => now()->addMonth()->toISOString(), 'cancel_at_period_end' => false, 'event_version' => 2];
        $this->postJson('/api/v1/billing/webhook', $data)->assertUnauthorized();
        $this->assertDatabaseCount('subscriptions', 0);
        $send = function (array $event) use ($secret) {
            $body = json_encode($event);
            $timestamp = (string) time();

            return $this->call('POST', '/api/v1/billing/webhook', [], [], [], ['CONTENT_TYPE' => 'application/json', 'HTTP_ACCEPT' => 'application/json', 'HTTP_X_BILLING_TIMESTAMP' => $timestamp, 'HTTP_X_BILLING_SIGNATURE' => hash_hmac('sha256', $timestamp.'.'.$body, $secret)], $body);
        };
        $send($data)->assertOk();
        $send([...$data, 'status' => 'expired', 'event_version' => 1])->assertOk();
        $this->assertDatabaseHas('subscriptions', ['external_id' => 'sub_example', 'status' => 'trialing', 'event_version' => 2]);
    }

    public function test_retention_defaults_to_dry_run_and_purges_only_expired_content(): void
    {
        $this->freezeTime();
        $expired = User::factory()->create();
        Subscription::factory()->create(['user_id' => $expired->id, 'starts_at' => now()->subDays(130), 'ends_at' => now()->subDays(91)]);
        $old = Note::create(['user_id' => $expired->id, 'body' => 'Old cloud']);
        $active = $this->subscriber();
        $keep = Note::create(['user_id' => $active->id, 'body' => 'Keep cloud']);
        $this->artisan('subscriptions:purge')->assertSuccessful();
        $this->assertModelExists($old);
        $this->artisan('subscriptions:purge --execute')->assertSuccessful();
        $this->assertModelMissing($old);
        $this->assertModelExists($keep);
        $this->assertModelExists($expired);
    }

    public function test_missing_relation_rolls_back_every_imported_record(): void
    {
        $this->subscriber();
        $group = (string) Str::uuid();
        $note = (string) Str::uuid();
        [$id,$records] = $this->batch(['collections' => [$group => ['name' => 'Must roll back']], 'notes' => [$note => ['body' => 'Bad reference', 'document_id' => (string) Str::uuid()]]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertUnprocessable();
        $this->assertDatabaseCount('collections', 0);
        $this->assertDatabaseCount('cloud_identities', 0);
        $this->assertDatabaseHas('migration_batches', ['id' => $id, 'status' => 'uploading']);
    }

    public function test_multi_source_ai_citations_resolve_to_owned_original_passages(): void
    {
        $user = $this->subscriber();
        $user->forceFill(['ai_consent' => true])->save();
        config(['workspace.ai.enabled' => true, 'workspace.ai.policy_approved' => true, 'workspace.ai.provider' => 'openai-compatible', 'workspace.ai.base_url' => 'https://ai.example.com/v1']);
        $one = Document::create(['user_id' => $user->id, 'title' => 'One', 'type' => 'text', 'captured_at' => now(), 'extraction_status' => 'ready', 'extracted_text' => 'First fact', 'content_hash' => 'hash-one', 'passages' => [['id' => 'p0', 'type' => 'p', 'text' => 'First fact']]]);
        $two = Document::create(['user_id' => $user->id, 'title' => 'Two', 'type' => 'text', 'captured_at' => now(), 'extraction_status' => 'ready', 'extracted_text' => 'Second fact', 'content_hash' => 'hash-two', 'passages' => [['id' => 'p0', 'type' => 'p', 'text' => 'Second fact']]]);
        Http::preventStrayRequests();
        Http::fake(['https://ai.example.com/v1/chat/completions' => Http::response(['choices' => [['message' => ['content' => json_encode(['answer' => 'Two facts', 'insufficient_evidence' => false, 'citations' => [['passage_id' => $one->id.':p0', 'quoted_text' => 'First fact'], ['passage_id' => $two->id.':p0', 'quoted_text' => 'Second fact']]])]]], 'usage' => ['total_tokens' => 10]])]);
        $this->postJson('/api/v1/ai/ask', ['document_ids' => [$one->id, $two->id], 'question' => 'Compare facts'])->assertOk()->assertJsonPath('message.citations.0.document_id', $one->id)->assertJsonPath('message.citations.1.document_id', $two->id)->assertJsonPath('message.citations.1.source_locator_json.passage_id', 'p0');
        Http::assertSentCount(1);
    }

    public function test_multi_source_ai_rejects_another_users_source_before_provider_call(): void
    {
        $user = $this->subscriber();
        $user->forceFill(['ai_consent' => true])->save();
        $other = User::factory()->create();
        $doc = Document::create(['user_id' => $other->id, 'title' => 'Other', 'type' => 'text', 'captured_at' => now(), 'extraction_status' => 'ready', 'extracted_text' => 'Private']);
        config(['workspace.ai.enabled' => true, 'workspace.ai.policy_approved' => true, 'workspace.ai.provider' => 'openai-compatible']);
        Http::preventStrayRequests();
        $this->postJson('/api/v1/ai/ask', ['document_ids' => [$doc->id], 'question' => 'Leak?'])->assertNotFound();
        Http::assertNothingSent();
        $this->assertDatabaseCount('ai_conversations', 0);
    }

    public function test_expired_subscriptions_stop_extraction_before_source_fetch(): void
    {
        $user = $this->subscriber();
        Subscription::where('user_id', $user->id)->update(['ends_at' => now()->subSecond()]);
        $doc = Document::create(['user_id' => $user->id, 'title' => 'Pending', 'type' => 'web_article', 'original_url' => 'https://example.com/', 'captured_at' => now(), 'extraction_status' => 'queued']);
        $urls = $this->mock(SafeUrl::class, fn ($mock) => $mock->shouldNotReceive('fetch'));
        (new ExtractDocument($doc->id, $user->id))->handle($urls, app(ArticleExtractor::class));
        $this->assertSame('queued', $doc->fresh()->extraction_status);
    }

    public function test_two_local_records_cannot_overwrite_the_same_cloud_note(): void
    {
        $user = $this->subscriber();
        $note = Note::create(['user_id' => $user->id, 'body' => 'Original', 'version' => 1]);
        [$id,$records] = $this->batch(['notes' => [(string) Str::uuid() => ['body' => 'First draft', 'remote_id' => $note->id, 'cloud_version' => 1], (string) Str::uuid() => ['body' => 'Second draft', 'remote_id' => $note->id, 'cloud_version' => 1]]]);
        $this->postJson('/api/v1/migrations/'.$id.'/records', ['records' => $records])->assertOk();
        $this->postJson('/api/v1/migrations/'.$id.'/complete')->assertUnprocessable();
        $this->assertSame('Original', $note->fresh()->body);
        $this->assertDatabaseCount('cloud_identities', 0);
    }
}
