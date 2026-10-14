<?php

namespace Tests\Feature;

use App\Jobs\ExtractDocument;
use App\Models\Collection;
use App\Models\Document;
use App\Models\Note;
use App\Models\Subscription;
use App\Models\User;
use App\Services\ArticleExtractor;
use App\Services\SafeUrl;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Tests\TestCase;

class WorkspaceTest extends TestCase
{
    use RefreshDatabase;

    private function user(): User
    {
        $u = User::factory()->create();
        Subscription::factory()->create(['user_id' => $u->id]);
        $this->actingAs($u, 'sanctum');

        return $u;
    }

    private function doc(User $u): Document
    {
        return Document::create(['user_id' => $u->id, 'title' => 'A private source', 'type' => 'web_article', 'original_url' => 'https://example.com/article', 'captured_at' => now(), 'extraction_status' => 'ready', 'extracted_text' => 'A clear source passage.', 'content_hash' => 'hash', 'passages' => [['id' => 'p0', 'type' => 'p', 'text' => 'A clear source passage.']]]);
    }

    public function test_private_routes_require_authentication(): void
    {
        $this->getJson('/api/v1/documents')->assertUnauthorized();
    }

    public function test_mobile_registration_returns_token_and_never_password(): void
    {
        $this->postJson('/api/v1/auth/register', ['name' => 'Reader', 'email' => 'reader@example.com', 'password' => 'longpassword123', 'password_confirmation' => 'longpassword123', 'client' => 'mobile'])->assertCreated()->assertJsonStructure(['token', 'user' => ['id', 'email']])->assertJsonMissingPath('user.password');
    }

    public function test_login_rejects_wrong_password(): void
    {
        User::factory()->create(['email' => 'reader@example.com']);
        $this->postJson('/api/v1/auth/login', ['email' => 'reader@example.com', 'password' => 'wrong'])->assertUnprocessable();
    }

    public function test_owner_isolation_for_documents_and_notes(): void
    {
        $other = User::factory()->create();
        $d = $this->doc($other);
        $n = Note::create(['user_id' => $other->id, 'body' => 'secret']);
        $this->user();
        $this->getJson('/api/v1/documents/'.$d->id)->assertNotFound();
        $this->patchJson('/api/v1/notes/'.$n->id, ['version' => 1, 'body' => 'overwrite'])->assertNotFound();
        $this->getJson('/api/v1/documents')->assertJsonPath('total', 0);
    }

    public function test_capture_is_durable_queued_and_deduplicated(): void
    {
        Queue::fake();
        $u = $this->user();
        $this->mock(SafeUrl::class, function ($mock) {
            $mock->shouldReceive('normalize')->andReturn('https://example.com/article');
            $mock->shouldReceive('resolve')->andReturn(['93.184.216.34']);
        });
        $this->postJson('/api/v1/captures', ['url' => 'https://example.com/article?utm_source=x'])->assertStatus(202)->assertJsonPath('extraction_status', 'queued');
        $this->postJson('/api/v1/captures', ['url' => 'https://example.com/article'])->assertOk();
        $this->assertDatabaseCount('documents', 1);
        Queue::assertPushed(ExtractDocument::class, 1);
    }

    public function test_capture_rejects_private_address(): void
    {
        $this->user();
        $this->postJson('/api/v1/captures', ['url' => 'http://127.0.0.1/'])->assertUnprocessable();
        $this->assertDatabaseCount('documents', 0);
    }

    public function test_extraction_failure_preserves_annotations_and_url(): void
    {
        $u = $this->user();
        $d = $this->doc($u);
        $d->update(['extraction_status' => 'queued']);
        $n = Note::create(['user_id' => $u->id, 'document_id' => $d->id, 'body' => 'Keep me']);
        $safe = $this->mock(SafeUrl::class, function ($mock) {
            $mock->shouldReceive('fetch')->andThrow(new \InvalidArgumentException('blocked_address'));
        });
        (new ExtractDocument($d->id, $u->id))->handle($safe, app(ArticleExtractor::class));
        $this->assertSame('failed', $d->fresh()->extraction_status);
        $this->assertSame('https://example.com/article', $d->fresh()->original_url);
        $this->assertNotNull($n->fresh());
    }

    public function test_retry_is_queued(): void
    {
        Queue::fake();
        $u = $this->user();
        $d = $this->doc($u);
        $d->update(['extraction_status' => 'failed']);
        $this->postJson('/api/v1/documents/'.$d->id.'/retry-extraction')->assertStatus(202)->assertJsonPath('extraction_status', 'queued');
        Queue::assertPushed(ExtractDocument::class);
    }

    public function test_highlight_must_match_exact_source_and_locator(): void
    {
        $u = $this->user();
        $d = $this->doc($u);
        $this->postJson('/api/v1/documents/'.$d->id.'/highlights', ['selected_text' => 'clear', 'locator_json' => ['passage_id' => 'p0', 'start' => 2, 'end' => 7]])->assertCreated()->assertJsonPath('locator_json.content_hash', 'hash');
        $this->postJson('/api/v1/documents/'.$d->id.'/highlights', ['selected_text' => 'invented', 'locator_json' => ['passage_id' => 'p0', 'start' => 2, 'end' => 7]])->assertUnprocessable();
    }

    public function test_note_conflict_preserves_original(): void
    {
        $u = $this->user();
        $n = Note::create(['user_id' => $u->id, 'body' => 'Original', 'version' => 2]);
        $this->patchJson('/api/v1/notes/'.$n->id, ['version' => 1, 'body' => 'Conflict'])->assertConflict()->assertJsonPath('current.body', 'Original');
        $this->assertSame('Original', $n->fresh()->body);
    }

    public function test_notes_cannot_reference_another_users_source(): void
    {
        $other = User::factory()->create();
        $d = $this->doc($other);
        $this->user();
        $this->postJson('/api/v1/notes', ['body' => 'wrong', 'document_id' => $d->id])->assertNotFound();
    }

    public function test_progress_version_conflicts(): void
    {
        $u = $this->user();
        $d = $this->doc($u);
        $payload = ['progress_value' => 0.5, 'position_data_json' => ['passage_id' => 'p0'], 'version' => 0];
        $this->putJson('/api/v1/documents/'.$d->id.'/progress', $payload)->assertOk()->assertJsonPath('version', 1);
        $this->putJson('/api/v1/documents/'.$d->id.'/progress', $payload)->assertConflict();
    }

    public function test_sync_operation_is_idempotent(): void
    {
        $this->user();
        $op = ['id' => (string) Str::uuid(), 'type' => 'create_note', 'payload' => ['body' => 'Offline idea']];
        $this->postJson('/api/v1/sync', ['operations' => [$op]])->assertOk();
        $this->postJson('/api/v1/sync', ['operations' => [$op]])->assertOk();
        $this->assertDatabaseCount('notes', 1);
    }

    public function test_sync_pull_includes_deletion_tombstones(): void
    {
        $u = $this->user();
        $d = $this->doc($u);
        $d->delete();
        $this->getJson('/api/v1/sync')->assertOk()->assertJsonPath('documents.0.id', $d->id);
        $this->assertNotNull($this->getJson('/api/v1/sync')->json('documents.0.deleted_at'));
    }

    public function test_collection_assignment_rejects_foreign_collection(): void
    {
        $other = User::factory()->create();
        $c = Collection::create(['user_id' => $other->id, 'name' => 'Private']);
        $u = $this->user();
        $d = $this->doc($u);
        $this->patchJson('/api/v1/documents/'.$d->id, ['version' => 1, 'collection_ids' => [$c->id]])->assertUnprocessable();
    }

    public function test_search_excludes_other_user_text(): void
    {
        $other = User::factory()->create();
        $this->doc($other);
        $this->user();
        $this->getJson('/api/v1/search?q=private')->assertOk()->assertJsonPath('documents', []);
    }

    public function test_uploads_are_encrypted_and_file_access_is_owned(): void
    {
        Storage::fake('local');
        Queue::fake();
        $u = $this->user();
        $response = $this->postJson('/api/v1/documents', ['file' => UploadedFile::fake()->createWithContent('source.txt', 'My private source')])->assertStatus(202);
        $d = Document::find($response->json('id'));
        $stored = Storage::disk('local')->get($d->file_storage_key);
        $this->assertStringNotContainsString('My private source', $stored);
        $this->get('/api/v1/documents/'.$d->id.'/file')->assertOk()->assertSee('My private source');
        $this->user();
        $this->getJson('/api/v1/documents/'.$d->id.'/file')->assertNotFound();
    }

    public function test_ai_requires_configuration_and_consent(): void
    {
        $u = $this->user();
        $d = $this->doc($u);
        $this->postJson('/api/v1/ai/ask', ['document_id' => $d->id, 'question' => 'What?'])->assertStatus(503);
        config(['workspace.ai.enabled' => true, 'workspace.ai.policy_approved' => true, 'workspace.ai.provider' => 'openai-compatible']);
        $this->postJson('/api/v1/ai/ask', ['document_id' => $d->id, 'question' => 'What?'])->assertForbidden();
    }

    public function test_ai_answer_has_valid_source_and_usage(): void
    {
        $u = $this->user();
        $u->forceFill(['ai_consent' => true])->save();
        $d = $this->doc($u);
        config(['workspace.ai.enabled' => true, 'workspace.ai.policy_approved' => true, 'workspace.ai.provider' => 'openai-compatible', 'workspace.ai.base_url' => 'https://ai.example.com/v1', 'workspace.ai.model' => 'test-model']);
        Http::fake(['*' => Http::response(['choices' => [['message' => ['content' => json_encode(['answer' => 'A clear passage.', 'insufficient_evidence' => false, 'citations' => [['passage_id' => 'p0', 'quoted_text' => 'clear source']]])]]], 'usage' => ['total_tokens' => 42]])]);
        $this->postJson('/api/v1/ai/ask', ['document_id' => $d->id, 'question' => 'What is this?'])->assertOk()->assertJsonPath('message.citations.0.document_id', $d->id);
        $this->assertDatabaseHas('usage_counters', ['ai_tokens' => 42, 'ai_requests' => 1]);
    }

    public function test_export_and_account_deletion(): void
    {
        $u = $this->user();
        $u->forceFill(['password' => 'longpassword123'])->save();
        $d = $this->doc($u);
        Note::create(['user_id' => $u->id, 'body' => 'Export this']);
        $this->getJson('/api/v1/export')->assertOk()->assertJsonPath('notes.0.body', 'Export this');
        $this->deleteJson('/api/v1/me', ['password' => 'wrong'])->assertUnprocessable();
        $this->deleteJson('/api/v1/me', ['password' => 'longpassword123'])->assertNoContent();
        $this->assertDatabaseMissing('users', ['id' => $u->id]);
        $this->assertDatabaseMissing('documents', ['id' => $d->id]);
    }

    public function test_sync_paginates_and_preserves_collection_tombstones(): void
    {
        $u = $this->user();
        for ($i = 0; $i < 101; $i++) {
            Note::create(['user_id' => $u->id, 'body' => 'Page '.$i]);
        }
        $c = Collection::create(['user_id' => $u->id, 'name' => 'Deleted collection']);
        $c->delete();
        $first = $this->getJson('/api/v1/sync')->assertOk()->assertJsonCount(50, 'notes')->assertJsonPath('last_page', 3);
        $this->assertNotNull($first->json('collections.0.deleted_at'));
        $this->getJson('/api/v1/sync?page=3&until='.urlencode($first->json('cursor')))->assertOk()->assertJsonCount(1, 'notes');
    }

    public function test_failed_worker_marks_capture_without_losing_source(): void
    {
        $u = $this->user();
        $d = $this->doc($u);
        $d->update(['extraction_status' => 'processing']);
        (new ExtractDocument($d->id, $u->id))->failed(new \RuntimeException('worker interrupted'));
        $this->assertSame('failed', $d->fresh()->extraction_status);
        $this->assertSame('processing_interrupted', $d->fresh()->extraction_error_code);
        $this->assertSame('https://example.com/article', $d->fresh()->original_url);
    }

    public function test_read_polling_does_not_consume_capture_rate_limit(): void
    {
        Queue::fake();
        $this->user();
        $this->mock(SafeUrl::class, function ($mock) {
            $mock->shouldReceive('normalize')->andReturn('https://example.com/limit');
            $mock->shouldReceive('resolve')->andReturn(['93.184.216.34']);
        });
        for ($i = 0; $i < 25; $i++) {
            $this->getJson('/api/v1/documents')->assertOk();
        }
        $this->postJson('/api/v1/captures', ['url' => 'https://example.com/limit'])->assertStatus(202);
    }

    public function test_hostname_capture_does_not_wait_for_dns(): void
    {
        Queue::fake();
        $this->user();
        $this->mock(SafeUrl::class, function ($mock) {
            $mock->shouldReceive('normalize')->andReturn('https://unresolvable.example/article');
            $mock->shouldNotReceive('resolve');
        });
        $this->postJson('/api/v1/captures', ['url' => 'https://unresolvable.example/article'])->assertStatus(202)->assertJsonPath('extraction_status', 'queued');
        Queue::assertPushed(ExtractDocument::class);
    }
}
