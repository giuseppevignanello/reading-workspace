<?php
require __DIR__.'/../backend/vendor/autoload.php';
$app=require __DIR__.'/../backend/bootstrap/app.php';$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
use Illuminate\Support\Facades\DB;
if(!app()->environment('local'))throw new RuntimeException('Demo fixtures are local-development only');
DB::transaction(function(){
 $u=App\Models\User::firstOrCreate(['email'=>'reader@workspace.test'],['name'=>'Local Reader','password'=>'LocalReader2026!']);
 DB::select("select set_config('app.user_id', ?, true)",[(string)$u->id]);
 App\Models\Collection::firstOrCreate(['user_id'=>$u->id,'name'=>'A place for ideas']);
 if(!App\Models\Document::where('user_id',$u->id)->where('title','Welcome to your reading workspace')->exists()){
  $passages=[['id'=>'p0','type'=>'h2','text'=>'Make room for what matters.'],['id'=>'p1','type'=>'p','text'=>'Reading Workspace gives your sources a quiet home. Save a link, wait for readable content to be prepared, and return whenever you have time to read.'],['id'=>'p2','type'=>'p','text'=>'Select a passage to highlight it. Add a note to preserve your thoughts, then organize the source with collections and tags. Everything remains connected to the source.'],['id'=>'p3','type'=>'p','text'=>'AI answers are available when a provider is configured and you consent to processing. Citations point back to exact source passages so you can verify the evidence.']];
  App\Models\Document::create(['user_id'=>$u->id,'type'=>'text','title'=>'Welcome to your reading workspace','captured_at'=>now(),'extraction_status'=>'ready','extracted_text'=>implode("\n\n",array_column($passages,'text')),'passages'=>$passages,'content_hash'=>hash('sha256',json_encode($passages)),'reading_status'=>'reading']);
 }
});
echo "Created a local demonstration account and an original welcome source. See docs/setup.md for its development-only login.\n";
