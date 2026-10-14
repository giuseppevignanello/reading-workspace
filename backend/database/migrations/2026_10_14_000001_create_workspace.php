<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $t) {
            $t->string('locale')->default('en');
            $t->boolean('ai_consent')->default(false);
        });
        Schema::create('documents', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->string('type', 30);
            $t->string('title');
            $t->text('original_url')->nullable();
            $t->text('canonical_url')->nullable();
            $t->string('url_hash', 64)->nullable();
            $t->string('author')->nullable();
            $t->string('publisher')->nullable();
            $t->timestamp('published_at')->nullable();
            $t->timestamp('captured_at');
            $t->string('language', 20)->nullable();
            $t->string('mime_type')->nullable();
            $t->string('file_storage_key')->nullable();
            $t->longText('extracted_text')->nullable();
            $t->json('passages')->nullable();
            $t->string('extraction_status', 20)->default('queued');
            $t->string('extraction_error_code')->nullable();
            $t->timestamp('extraction_completed_at')->nullable();
            $t->string('content_hash', 64)->nullable();
            $t->json('metadata_json')->nullable();
            $t->string('reading_status', 20)->default('unread');
            $t->boolean('archived')->default(false);
            $t->unsignedInteger('version')->default(1);
            $t->timestamps();
            $t->softDeletes();
            $t->unique(['user_id', 'url_hash']);
            $t->index(['user_id', 'updated_at']);
        });
        Schema::create('reading_progress', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->foreignId('document_id')->constrained()->cascadeOnDelete();
            $t->float('progress_value')->default(0);
            $t->json('position_data_json')->nullable();
            $t->unsignedInteger('version')->default(1);
            $t->timestamps();
            $t->unique(['user_id', 'document_id']);
        });
        Schema::create('highlights', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->foreignId('document_id')->constrained()->cascadeOnDelete();
            $t->text('selected_text');
            $t->json('locator_json');
            $t->string('color', 20)->default('yellow');
            $t->text('note_text')->nullable();
            $t->unsignedInteger('version')->default(1);
            $t->timestamps();
            $t->softDeletes();
        });
        Schema::create('notes', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->foreignId('document_id')->nullable()->constrained()->cascadeOnDelete();
            $t->foreignId('highlight_id')->nullable()->constrained()->cascadeOnDelete();
            $t->string('title')->nullable();
            $t->text('body');
            $t->unsignedInteger('version')->default(1);
            $t->timestamps();
            $t->softDeletes();
        });
        foreach (['collections', 'tags'] as $table) {
            Schema::create($table, function (Blueprint $t) {
                $t->id();
                $t->foreignId('user_id')->constrained()->cascadeOnDelete();
                $t->string('name', 100);
                $t->text('description')->nullable();
                $t->timestamps();
                $t->unique(['user_id', 'name']);
            });
        }
        foreach (['collection', 'tag'] as $kind) {
            Schema::create('document_'.$kind, function (Blueprint $t) use ($kind) {
                $t->foreignId('document_id')->constrained()->cascadeOnDelete();
                $t->foreignId($kind.'_id')->constrained()->cascadeOnDelete();
                $t->primary(['document_id', $kind.'_id']);
            });
        }
        Schema::create('ai_conversations', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->string('title');
            $t->foreignId('document_id')->constrained()->cascadeOnDelete();
            $t->timestamps();
        });
        Schema::create('ai_messages', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->foreignId('conversation_id')->constrained('ai_conversations')->cascadeOnDelete();
            $t->string('role', 20);
            $t->text('content');
            $t->string('model_identifier')->nullable();
            $t->json('citations')->nullable();
            $t->json('token_usage_json')->nullable();
            $t->timestamps();
        });
        Schema::create('sync_operations', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->uuid('client_operation_id');
            $t->json('result');
            $t->timestamps();
            $t->unique(['user_id', 'client_operation_id']);
        });
        Schema::create('usage_counters', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->string('period', 10);
            $t->unsignedInteger('ai_requests')->default(0);
            $t->unsignedBigInteger('ai_tokens')->default(0);
            $t->timestamps();
            $t->unique(['user_id', 'period']);
        });
        if (DB::getDriverName() === 'pgsql') {
            DB::statement("ALTER TABLE documents ADD COLUMN search_vector tsvector GENERATED ALWAYS AS (to_tsvector('simple', coalesce(title,'') || ' ' || coalesce(extracted_text,''))) STORED");
            DB::statement('CREATE INDEX documents_search_idx ON documents USING GIN(search_vector)');
            foreach (['documents', 'reading_progress', 'highlights', 'notes', 'collections', 'tags', 'ai_conversations', 'ai_messages', 'sync_operations', 'usage_counters'] as $table) {
                DB::statement("ALTER TABLE $table ENABLE ROW LEVEL SECURITY");
                DB::statement("ALTER TABLE $table FORCE ROW LEVEL SECURITY");
                DB::statement("CREATE POLICY tenant_isolation ON $table USING (user_id = NULLIF(current_setting('app.user_id', true), '')::bigint) WITH CHECK (user_id = NULLIF(current_setting('app.user_id', true), '')::bigint)");
            }
        }
    }

    public function down(): void
    {
        foreach (['usage_counters', 'sync_operations', 'ai_messages', 'ai_conversations', 'document_tag', 'document_collection', 'tags', 'collections', 'notes', 'highlights', 'reading_progress', 'documents'] as $table) {
            Schema::dropIfExists($table);
        }Schema::table('users', fn (Blueprint $t) => $t->dropColumn(['locale', 'ai_consent']));
    }
};
