<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('usage_metrics', function (Blueprint $t) {
            $t->id();
            $t->string('pseudonym', 64);
            $t->string('period', 10);
            $t->string('event', 50);
            $t->unsignedBigInteger('count')->default(0);
            $t->timestamps();
            $t->unique(['pseudonym', 'period', 'event']);
        });
        if (DB::getDriverName() === 'pgsql') {
            foreach (['document_collection' => 'collections', 'document_tag' => 'tags'] as $table => $target) {
                $fk = $target === 'tags' ? 'tag_id' : 'collection_id';
                DB::statement("ALTER TABLE $table ENABLE ROW LEVEL SECURITY");
                DB::statement("ALTER TABLE $table FORCE ROW LEVEL SECURITY");
                DB::statement("CREATE POLICY tenant_isolation ON $table USING (EXISTS (SELECT 1 FROM documents d WHERE d.id=document_id) AND EXISTS (SELECT 1 FROM $target t WHERE t.id=$fk)) WITH CHECK (EXISTS (SELECT 1 FROM documents d WHERE d.id=document_id) AND EXISTS (SELECT 1 FROM $target t WHERE t.id=$fk))");
            }
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('usage_metrics');
        if (DB::getDriverName() === 'pgsql') {
            foreach (['document_collection', 'document_tag'] as $t) {
                DB::statement("DROP POLICY IF EXISTS tenant_isolation ON $t");
                DB::statement("ALTER TABLE $t DISABLE ROW LEVEL SECURITY");
            }
        }
    }
};
