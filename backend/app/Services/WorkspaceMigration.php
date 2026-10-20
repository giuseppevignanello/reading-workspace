<?php

namespace App\Services;

use App\Models\CloudIdentity;
use App\Models\Collection;
use App\Models\Document;
use App\Models\Highlight;
use App\Models\MigrationBatch;
use App\Models\MigrationRecord;
use App\Models\Note;
use App\Models\ReadingProgress;
use App\Models\Tag;
use App\Models\User;
use Illuminate\Http\Exceptions\HttpResponseException;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\Validator;

class WorkspaceMigration
{
    private const MODELS = ['documents' => Document::class, 'notes' => Note::class, 'highlights' => Highlight::class, 'reading_progress' => ReadingProgress::class, 'collections' => Collection::class, 'tags' => Tag::class];

    public function validateRecord(string $entity, array $payload): void
    {
        $rules = match ($entity) {
            'documents' => ['title' => 'required|string|max:255', 'type' => 'required|in:web_article,pdf,epub,text', 'author' => 'nullable|string|max:255', 'publisher' => 'nullable|string|max:255', 'language' => 'nullable|string|max:35', 'content_hash' => 'nullable|string|max:64', 'metadata_json' => 'nullable|array', 'extraction_error_code' => 'nullable|string|max:255', 'passages.*.links' => 'nullable|array', 'passages.*.links.*.url' => 'required|url:http,https|max:4096', 'passages.*.links.*.text' => 'required|string|max:20000', 'original_url' => 'nullable|url:http,https|max:4096', 'canonical_url' => 'nullable|url:http,https|max:4096', 'captured_at' => 'required|date', 'extracted_text' => 'nullable|string|max:2000000', 'passages' => 'nullable|array|max:10000', 'passages.*.id' => 'required|string|max:100', 'passages.*.text' => 'required|string|max:1000000', 'passages.*.type' => 'required|in:p,h1,h2,h3,h4,li,blockquote', 'extraction_status' => 'required|in:queued,processing,ready,partial,failed,unsupported', 'reading_status' => 'required|in:unread,reading,completed', 'archived' => 'required|boolean'],
            'notes' => ['deleted_at' => 'nullable|date', 'metadata_json.note_key' => 'sometimes|uuid', 'metadata_json.references.*.note_key' => 'sometimes|uuid', 'body' => ($payload['metadata_json']['kind'] ?? null) === 'draft' ? 'present|nullable|string|max:100000' : 'required|string|max:100000', 'metadata_json' => 'nullable|array', 'title' => 'nullable|string|max:255', 'document_id' => 'nullable|uuid', 'highlight_id' => 'nullable|uuid'],
            'highlights' => ['document_id' => 'required|uuid', 'selected_text' => 'required|string|max:20000', 'locator_json' => 'required|array', 'locator_json.passage_id' => 'required|string|max:100', 'locator_json.start' => 'required|integer|min:0', 'locator_json.end' => 'required|integer|gt:locator_json.start', 'note_text' => 'nullable|string|max:100000', 'color' => 'required|in:yellow,green,blue,pink'],
            'reading_progress' => ['document_id' => 'required|uuid', 'progress_value' => 'required|numeric|between:0,1', 'position_data_json' => 'required|array'],
            'collections','tags' => ['name' => 'required|string|max:100', 'description' => 'nullable|string|max:2000'],
            default => abort(422, 'Unsupported entity.')
        };
        Validator::make($payload, $rules + ['metadata_json' => 'nullable|array', 'cloud_version' => 'nullable|integer|min:1', 'remote_id' => 'nullable|integer|min:1', 'created_at' => 'nullable|date', 'published_at' => 'nullable|date', 'collection_ids' => 'nullable|array', 'collection_ids.*' => 'uuid', 'tag_ids' => 'nullable|array', 'tag_ids.*' => 'uuid'])->validate();
    }

    public function complete(MigrationBatch $batch): array
    {
        User::whereKey($batch->user_id)->lockForUpdate()->firstOrFail();
        $batch->refresh();
        if ($batch->status === 'completed') {
            return $batch->result;
        }
        $rows = MigrationRecord::where('user_id', $batch->user_id)->where('batch_id', $batch->id)->get()->keyBy(fn ($record) => $record->entity.':'.$record->local_id);
        abort_unless($rows->count() === count($batch->manifest), 409, 'Migration is incomplete. Local data remains intact.');
        foreach ($batch->manifest as $entry) {
            $row = $rows->get($entry['entity'].':'.$entry['local_id']);
            abort_unless($row && hash_equals($entry['payload_hash'], $row->payload_hash), 409, 'Missing or changed record.');
            if (isset($entry['file_hash'])) {
                abort_unless($row->file_hash === $entry['file_hash'] && $row->file_storage_key && Storage::disk(config('workspace.storage_disk'))->exists($row->file_storage_key), 409, 'Original file is missing.');
                $bytes = Crypt::decryptString(Storage::disk(config('workspace.storage_disk'))->get($row->file_storage_key));
                abort_unless(hash_equals($entry['file_hash'], hash('sha256', $bytes)), 409, 'Stored file integrity check failed.');
            }
        }
        $maps = [];
        $records = [];
        $resolve = function (string $entity, ?string $uuid) use (&$maps): ?int {
            if ($uuid === null) {
                return null;
            }abort_unless(isset($maps[$entity][$uuid]), 422, 'Missing related '.$entity.' record.');

            return $maps[$entity][$uuid];
        };
        foreach (['collections', 'tags', 'documents', 'highlights', 'notes', 'reading_progress'] as $entity) {
            foreach ($rows->where('entity', $entity) as $row) {
                $payload = json_decode($row->payload_json, true, 32, JSON_THROW_ON_ERROR);
                $this->validateRecord($entity, $payload);
                $model = self::MODELS[$entity];
                $identity = CloudIdentity::where(['user_id' => $batch->user_id, 'workspace_id' => $batch->workspace_id, 'entity' => $entity, 'local_id' => $row->local_id])->first();
                $query = $entity === 'notes' ? $model::withTrashed() : $model::query();
                $record = $identity ? (clone $query)->where('user_id', $batch->user_id)->find($identity->remote_id) : null;
                if (! $record && isset($payload['remote_id'])) {
                    $record = (clone $query)->where('user_id', $batch->user_id)->find($payload['remote_id']);
                    abort_unless($record, 422, 'Cloud record is unavailable to this account.');
                }
                abort_if($record && in_array($record->id, array_values($maps[$entity] ?? []), true), 422, 'Two local records cannot overwrite the same cloud record.');
                // Deleted cloud notes never reappear from an older device snapshot.
                if ($entity === 'notes' && $record?->trashed()) {
                    abort_if(empty($payload['deleted_at']) && ($payload['local_dirty'] ?? false), 409, 'This note was deleted in the cloud. Your local snapshot is preserved.');
                    $maps[$entity][$row->local_id] = $record->id;
                    $records[$entity][$row->local_id] = $record;

                    continue;
                }
                if ($record && array_key_exists('local_dirty', $payload) && $payload['local_dirty'] === false) {
                    $maps[$entity][$row->local_id] = $record->id;
                    $records[$entity][$row->local_id] = $record;
                    if ($entity === 'documents') {
                        $record->load(['collections', 'tags']);
                    }

                    continue;
                }
                if ($record && isset($record->version) && ($payload['cloud_version'] ?? null) !== $record->version) {
                    throw new HttpResponseException(response()->json(['code' => 'migration_conflict', 'message' => 'Cloud content changed. Your local snapshot is preserved; review it before replacing cloud data.', 'entity' => $entity, 'local_id' => $row->local_id, 'current' => $record], 409));
                }
                $metadata = ['local_snapshot' => $payload, 'workspace_id' => $batch->workspace_id, 'local_id' => $row->local_id];
                $attributes = ['user_id' => $batch->user_id, 'metadata_json' => array_merge($payload['metadata_json'] ?? [], $metadata)];
                if (in_array($entity, ['collections', 'tags'])) {
                    $name = $payload['name'];
                    $same = $model::where('user_id', $batch->user_id)->where('name', $name)->first();
                    if (! $record && $same) {
                        $name = mb_substr($name, 0, 85).' ('.substr($row->local_id, 0, 8).')';
                    }
                    $attributes += ['name' => $name, 'description' => $payload['description'] ?? null];
                } elseif ($entity === 'documents') {
                    $attributes += array_intersect_key($payload, array_flip(['type', 'title', 'original_url', 'canonical_url', 'author', 'publisher', 'published_at', 'captured_at', 'language', 'extracted_text', 'passages', 'content_hash', 'extraction_status', 'extraction_error_code', 'reading_status', 'archived']));
                    if (isset($attributes['extraction_error_code'])) {
                        $attributes['extraction_error_code'] = mb_substr($attributes['extraction_error_code'], 0, 255);
                    }
                    $attributes['metadata_json'] = array_merge($payload['metadata_json'] ?? [], $metadata);
                    $attributes['mime_type'] = match ($payload['type']) {
                        'pdf' => 'application/pdf','epub' => 'application/epub+zip',default => 'text/plain'
                    };
                    $attributes['file_storage_key'] = $row->file_storage_key ?? $record?->file_storage_key;
                    if (! $record) {
                        $attributes['url_hash'] = null;
                    }
                } elseif ($entity === 'highlights') {
                    $docId = $resolve('documents', $payload['document_id']);
                    $doc = Document::where('user_id', $batch->user_id)->findOrFail($docId);
                    $loc = $payload['locator_json'];
                    $passage = collect($doc->passages)->firstWhere('id', $loc['passage_id']);
                    // Stale annotations remain recoverable and explicitly marked rather than silently dropped.
                    $matches = $passage && mb_substr($passage['text'], $loc['start'], $loc['end'] - $loc['start']) === $payload['selected_text'];
                    $attributes['metadata_json']['locator_stale'] = ! $matches;
                    $attributes += ['document_id' => $docId, 'selected_text' => $payload['selected_text'], 'locator_json' => $loc, 'color' => $payload['color'], 'note_text' => $payload['note_text'] ?? null];
                } elseif ($entity === 'notes') {
                    $docId = $resolve('documents', $payload['document_id'] ?? null);
                    $highlightId = $resolve('highlights', $payload['highlight_id'] ?? null);
                    if ($highlightId) {
                        $highlight = Highlight::where('user_id', $batch->user_id)->findOrFail($highlightId);
                        abort_if($docId !== null && $docId !== $highlight->document_id, 422, 'Mismatched note relationships.');
                        $docId = $highlight->document_id;
                    }
                    $attributes += ['document_id' => $docId, 'highlight_id' => $highlightId, 'title' => $payload['title'] ?? null, 'body' => $payload['body'] ?? ''];
                    if (! empty($payload['deleted_at'])) {
                        $attributes['deleted_at'] = $payload['deleted_at'];
                        if ($record) {
                            SharedNotes::adoptLegacy($record);
                        }
                    }
                } else {
                    $attributes += ['document_id' => $resolve('documents', $payload['document_id']), 'progress_value' => $payload['progress_value'], 'position_data_json' => $payload['position_data_json']];
                }
                if (in_array($entity, ['documents', 'highlights', 'notes', 'reading_progress'])) {
                    $attributes['version'] = $record ? $record->version + 1 : max(1, (int) ($payload['version'] ?? 1));
                }
                if ($record) {
                    $record->fill($attributes);
                } else {
                    $record = new $model($attributes);
                }
                if (! empty($payload['created_at'])) {
                    $record->created_at = $payload['created_at'];
                }$record->save();
                CloudIdentity::updateOrCreate(['user_id' => $batch->user_id, 'workspace_id' => $batch->workspace_id, 'entity' => $entity, 'local_id' => $row->local_id], ['remote_id' => $record->id]);
                $maps[$entity][$row->local_id] = $record->id;
                $records[$entity][$row->local_id] = $record;
            }
        }
        foreach ($rows->where('entity', 'documents') as $row) {
            $payload = json_decode($row->payload_json, true);
            $doc = $records['documents'][$row->local_id];
            if (isset($payload['local_dirty']) && $payload['local_dirty'] === false) {
                continue;
            }$doc->collections()->sync(array_map(fn ($id) => $resolve('collections', $id), $payload['collection_ids'] ?? []));
            $doc->tags()->sync(array_map(fn ($id) => $resolve('tags', $id), $payload['tag_ids'] ?? []));
            $doc->load(['collections', 'tags']);
        }
        foreach ($records['notes'] ?? [] as $uuid => $note) {
            $records['notes'][$uuid] = $note->fresh();
        }
        $result = ['status' => 'completed', 'workspace_id' => $batch->workspace_id, 'mappings' => $maps, 'records' => $records];
        $batch->update(['status' => 'completed', 'result' => $result]);

        return $result;
    }
}
