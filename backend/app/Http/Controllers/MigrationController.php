<?php

namespace App\Http\Controllers;

use App\Models\MigrationBatch;
use App\Models\MigrationRecord;
use App\Models\User;
use App\Services\WorkspaceMigration;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\Storage;

class MigrationController extends Controller
{
    private function owned(Request $request, string $id): MigrationBatch
    {
        return MigrationBatch::where('user_id', $request->user()->id)->lockForUpdate()->findOrFail($id);
    }

    public function start(Request $request): JsonResponse
    {
        $data = $request->validate(['id' => 'required|uuid', 'workspace_id' => 'required|uuid', 'manifest' => 'present|array|max:20000', 'manifest.*.entity' => 'required|in:documents,notes,highlights,reading_progress,collections,tags', 'manifest.*.local_id' => 'required|uuid', 'manifest.*.payload_hash' => 'required|regex:/^[a-f0-9]{64}$/', 'manifest.*.file_hash' => 'nullable|regex:/^[a-f0-9]{64}$/', 'manifest.*.file_size' => 'nullable|integer|min:0|max:20971520']);
        $keys = [];
        foreach ($data['manifest'] as $entry) {
            $key = $entry['entity'].':'.$entry['local_id'];
            abort_if(isset($keys[$key]), 422, 'Duplicate manifest record.');
            $keys[$key] = true;
            abort_if(isset($entry['file_hash']) && ($entry['entity'] !== 'documents' || ! isset($entry['file_size'])), 422, 'Files must belong to a document.');
        }
        User::whereKey($request->user()->id)->lockForUpdate()->firstOrFail();
        $batch = MigrationBatch::find($data['id']);
        if ($batch) {
            abort_unless($batch->user_id === $request->user()->id, 404);
            abort_unless($batch->workspace_id === $data['workspace_id'] && $batch->manifest == $data['manifest'], 409, 'Migration snapshot changed. Keep the local snapshot or start a new migration.');
        } else {
            MigrationBatch::where('user_id', $request->user()->id)->where('workspace_id', $data['workspace_id'])->where('status', 'completed')->delete();
            $batch = new MigrationBatch;
            $batch->id = $data['id'];
            $batch->fill(['user_id' => $request->user()->id, 'workspace_id' => $data['workspace_id'], 'manifest' => $data['manifest']])->save();
        }

        return response()->json($this->status($batch), $batch->wasRecentlyCreated ? 201 : 200);
    }

    private function status(MigrationBatch $batch): array
    {
        return ['id' => $batch->id, 'status' => $batch->status, 'result' => $batch->result, 'received' => MigrationRecord::where('user_id', $batch->user_id)->where('batch_id', $batch->id)->get()->map(fn ($record) => ['entity' => $record->entity, 'local_id' => $record->local_id, 'payload_hash' => $record->payload_hash, 'file_hash' => $record->file_hash])];
    }

    public function show(Request $request, string $id): array
    {
        return $this->status($this->owned($request, $id));
    }

    public function records(Request $request, string $id): array
    {
        $batch = $this->owned($request, $id);
        abort_unless($batch->status === 'uploading', 409, 'Migration is already complete.');
        $data = $request->validate(['records' => 'required|array|min:1|max:50', 'records.*.entity' => 'required|string', 'records.*.local_id' => 'required|uuid', 'records.*.payload_json' => 'required|string|max:4000000']);
        foreach ($data['records'] as $item) {
            $entry = collect($batch->manifest)->first(fn ($e) => $e['entity'] === $item['entity'] && $e['local_id'] === $item['local_id']);
            abort_unless($entry, 422, 'Record not in manifest.');
            $hash = hash('sha256', $item['payload_json']);
            abort_unless(hash_equals($entry['payload_hash'], $hash), 422, 'Record hash does not match the snapshot.');
            $payload = json_decode($item['payload_json'], true, 32);
            abort_unless(is_array($payload) && json_last_error() === JSON_ERROR_NONE, 422, 'Invalid record JSON.');
            app(WorkspaceMigration::class)->validateRecord($item['entity'], $payload);
            abort_if($item['entity'] === 'documents' && ($payload['has_file'] ?? false) === true && ! isset($entry['file_hash']), 422, 'Document original file is not included in the manifest.');
            MigrationRecord::updateOrCreate(['user_id' => $request->user()->id, 'batch_id' => $batch->id, 'entity' => $item['entity'], 'local_id' => $item['local_id']], ['payload_json' => $item['payload_json'], 'payload_hash' => $hash]);
        }

        return $this->status($batch);
    }

    public function file(Request $request, string $id, string $localId): array
    {
        $batch = $this->owned($request, $id);
        abort_unless($batch->status === 'uploading', 409, 'Migration is complete.');
        $request->validate(['file' => 'required|file|max:20480']);
        $entry = collect($batch->manifest)->first(fn ($e) => $e['entity'] === 'documents' && $e['local_id'] === $localId);
        abort_unless($entry && isset($entry['file_hash']), 422, 'File is not in manifest.');
        $record = MigrationRecord::where('user_id', $request->user()->id)->where('batch_id', $id)->where('entity', 'documents')->where('local_id', $localId)->firstOrFail();
        $bytes = file_get_contents($request->file('file')->getRealPath());
        $hash = hash('sha256', $bytes);
        abort_unless(strlen($bytes) === $entry['file_size'] && hash_equals($entry['file_hash'], $hash), 422, 'File integrity check failed.');
        $key = 'migrations/'.$request->user()->id.'/'.$id.'/'.$localId.'.enc';
        Storage::disk(config('workspace.storage_disk'))->put($key, Crypt::encryptString($bytes));
        $record->update(['file_storage_key' => $key, 'file_hash' => $hash]);

        return ['local_id' => $localId, 'file_hash' => $hash];
    }

    public function complete(Request $request, string $id): array
    {
        return app(WorkspaceMigration::class)->complete($this->owned($request, $id));
    }
}
