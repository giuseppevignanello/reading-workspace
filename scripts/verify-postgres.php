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
 $subscription=App\Models\Subscription::factory()->create(['user_id'=>$user->id]);
 $batch=new App\Models\MigrationBatch;$batch->id=(string)Illuminate\Support\Str::uuid();$batch->fill(['user_id'=>$user->id,'workspace_id'=>(string)Illuminate\Support\Str::uuid(),'manifest'=>[]])->save();
 $staged=App\Models\MigrationRecord::create(['user_id'=>$user->id,'batch_id'=>$batch->id,'entity'=>'notes','local_id'=>(string)Illuminate\Support\Str::uuid(),'payload_hash'=>hash('sha256','{}'),'payload_json'=>'{}']);
 $identity=App\Models\CloudIdentity::create(['user_id'=>$user->id,'workspace_id'=>$batch->workspace_id,'entity'=>'documents','local_id'=>(string)Illuminate\Support\Str::uuid(),'remote_id'=>$doc->id]);
 $pivotFixtures=[];
 foreach(['subscriptions'=>$subscription,'migration_batches'=>$batch,'migration_records'=>$staged,'cloud_identities'=>$identity] as $table=>$record){$row=(array)DB::table($table)->where('id',$record->id)->first();if(!$row)throw new RuntimeException('Owner read failed for '.$table);$pivotFixtures[$table]=$row;}
 if(DB::table('documents')->where('id',$doc->id)->count()!==1)throw new RuntimeException('Owner could not read fixture');
 if(DB::table('documents')->whereRaw("search_vector @@ plainto_tsquery('simple', ?)",['searchable'])->count()!==1)throw new RuntimeException('Full text index failed');
 DB::select("select set_config('app.user_id', ?, true)",[(string)$other->id]);
 if(DB::table('documents')->where('id',$doc->id)->count()!==0)throw new RuntimeException('RLS leaked other tenant');
 foreach($pivotFixtures as $table=>$row){
  if(DB::table($table)->where('id',$row['id'])->count()!==0)throw new RuntimeException('Other tenant read leaked '.$table);
  if($table==='migration_batches')$row['id']=(string)Illuminate\Support\Str::uuid();else unset($row['id']);
  if($table==='subscriptions')$row['external_id']=(string)Illuminate\Support\Str::uuid();
  if(in_array($table,['migration_records','cloud_identities']))$row['local_id']=(string)Illuminate\Support\Str::uuid();
  DB::statement('SAVEPOINT reject_pivot_tenant');
  try{DB::table($table)->insert($row);throw new RuntimeException('Cross-tenant write succeeded for '.$table);}catch(Illuminate\Database\QueryException $e){DB::statement('ROLLBACK TO SAVEPOINT reject_pivot_tenant');if(($e->errorInfo[0]??'')!=='42501')throw $e;}
 }
 DB::statement('SAVEPOINT reject_cross_tenant');
 try{DB::table('documents')->insert(['user_id'=>$user->id,'title'=>'Denied','type'=>'text','captured_at'=>now()]);throw new RuntimeException('Cross-tenant write succeeded');}catch(Illuminate\Database\QueryException $e){DB::statement('ROLLBACK TO SAVEPOINT reject_cross_tenant');}
 DB::select("select set_config('app.user_id', '', true)");
 foreach(array_keys($pivotFixtures) as $table){if(DB::table($table)->count()!==0)throw new RuntimeException('Missing context leaked '.$table);}
 if(DB::table('documents')->count()!==0)throw new RuntimeException('Missing tenant context leaks content');
 DB::rollBack();
});
echo "PostgreSQL: restricted role, owner access, cross-tenant read/write denial, missing-context denial, full-text search, and subscription/migration table isolation passed.\n";
