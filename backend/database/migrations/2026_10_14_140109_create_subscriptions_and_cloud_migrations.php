<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('subscriptions', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->string('provider');
            $t->string('external_id');
            $t->string('kind')->default('paid');
            $t->string('status');
            $t->timestamp('starts_at');
            $t->timestamp('ends_at');
            $t->boolean('cancel_at_period_end')->default(false);
            $t->unsignedBigInteger('event_version')->default(0);
            $t->timestamps();
            $t->unique(['provider', 'external_id']);
            $t->index(['user_id', 'ends_at']);
        });
        Schema::table('users', fn (Blueprint $t) => $t->timestamp('cloud_purged_at')->nullable());
        Schema::create('migration_batches', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->uuid('workspace_id');
            $t->string('status')->default('uploading');
            $t->json('manifest');
            $t->json('result')->nullable();
            $t->timestamps();
        });
        Schema::create('migration_records', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->foreignUuid('batch_id')->constrained('migration_batches')->cascadeOnDelete();
            $t->string('entity');
            $t->uuid('local_id');
            $t->string('payload_hash', 64);
            $t->longText('payload_json');
            $t->string('file_storage_key')->nullable();
            $t->string('file_hash', 64)->nullable();
            $t->timestamps();
            $t->unique(['batch_id', 'entity', 'local_id']);
        });
        Schema::create('cloud_identities', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->uuid('workspace_id');
            $t->string('entity');
            $t->uuid('local_id');
            $t->unsignedBigInteger('remote_id');
            $t->timestamps();
            $t->unique(['user_id', 'workspace_id', 'entity', 'local_id']);
        });
        foreach (['notes', 'highlights', 'reading_progress', 'collections', 'tags'] as $name) {
            Schema::table($name, fn (Blueprint $t) => $t->json('metadata_json')->nullable());
        }
        Schema::table('ai_conversations', fn (Blueprint $t) => $t->json('document_ids')->nullable());
        if (DB::getDriverName() === 'pgsql') {
            foreach (['subscriptions', 'migration_batches', 'migration_records', 'cloud_identities'] as $table) {
                DB::statement("ALTER TABLE $table ENABLE ROW LEVEL SECURITY");
                DB::statement("ALTER TABLE $table FORCE ROW LEVEL SECURITY");
                DB::statement("CREATE POLICY tenant_isolation ON $table USING (user_id = NULLIF(current_setting('app.user_id', true), '')::bigint) WITH CHECK (user_id = NULLIF(current_setting('app.user_id', true), '')::bigint)");
            }
        }
    }

    public function down(): void
    {
        Schema::table('ai_conversations', fn (Blueprint $t) => $t->dropColumn('document_ids'));
        foreach (['notes', 'highlights', 'reading_progress', 'collections', 'tags'] as $name) {
            Schema::table($name, fn (Blueprint $t) => $t->dropColumn('metadata_json'));
        }foreach (['cloud_identities', 'migration_records', 'migration_batches', 'subscriptions'] as $name) {
            Schema::dropIfExists($name);
        }Schema::table('users', fn (Blueprint $t) => $t->dropColumn('cloud_purged_at'));
    }
};
