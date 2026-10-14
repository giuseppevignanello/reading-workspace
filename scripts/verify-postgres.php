<?php
require __DIR__.'/../backend/vendor/autoload.php';
$app=require __DIR__.'/../backend/bootstrap/app.php';$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
use Illuminate\Support\Facades\DB;
DB::transaction(function(){
 $role=DB::selectOne('SELECT rolsuper, rolbypassrls FROM pg_roles WHERE rolname=current_user');
 if($role->rolsuper||$role->rolbypassrls)throw new RuntimeException('Runtime role bypasses RLS');
 $user=App\Models\User::factory()->create();$other=App\Models\User::factory()->create();
 DB::select("select set_config('app.user_id', ?, true)",[(string)$user->id]);
 $doc=App\Models\Document::create(['user_id'=>$user->id,'title'=>'RLS fixture','type'=>'text','captured_at'=>now(),'extracted_text'=>'A searchable private passage']);
 if(DB::table('documents')->where('id',$doc->id)->count()!==1)throw new RuntimeException('Owner could not read fixture');
 if(DB::table('documents')->whereRaw("search_vector @@ plainto_tsquery('simple', ?)",['searchable'])->count()!==1)throw new RuntimeException('Full text index failed');
 DB::select("select set_config('app.user_id', ?, true)",[(string)$other->id]);
 if(DB::table('documents')->where('id',$doc->id)->count()!==0)throw new RuntimeException('RLS leaked other tenant');
 DB::statement('SAVEPOINT reject_cross_tenant');
 try{DB::table('documents')->insert(['user_id'=>$user->id,'title'=>'Denied','type'=>'text','captured_at'=>now()]);throw new RuntimeException('Cross-tenant write succeeded');}catch(Illuminate\Database\QueryException $e){DB::statement('ROLLBACK TO SAVEPOINT reject_cross_tenant');}
 DB::select("select set_config('app.user_id', '', true)");
 if(DB::table('documents')->count()!==0)throw new RuntimeException('Missing tenant context leaks content');
 DB::rollBack();
});
echo "PostgreSQL: restricted role, owner access, cross-tenant read/write denial, missing-context denial, and full-text search passed.\n";
