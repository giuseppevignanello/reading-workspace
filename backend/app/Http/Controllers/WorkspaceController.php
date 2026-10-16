<?php

namespace App\Http\Controllers;

use App\Jobs\ExtractDocument;
use App\Models\AiConversation;
use App\Models\AiMessage;
use App\Models\Collection;
use App\Models\Document;
use App\Models\Highlight;
use App\Models\Note;
use App\Models\ReadingProgress;
use App\Models\Subscription;
use App\Models\SyncOperation;
use App\Models\Tag;
use App\Models\User;
use App\Services\Metrics;
use App\Services\SafeUrl;
use App\Services\SharedNotes;
use Illuminate\Http\Exceptions\HttpResponseException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;

class WorkspaceController extends Controller
{
    private function own(Request $r, string $model, $id)
    {
        return $model::where('user_id', $r->user()->id)->findOrFail($id);
    }

    private function version(Request $r, $entity): void
    {
        $r->validate(['version' => 'required|integer|min:0']);
        if ((int) $r->input('version') !== $entity->version) {
            throw new HttpResponseException(response()->json(['message' => 'This item changed on another device. Your edit has not been discarded.', 'current' => $entity], 409));
        }
    }

    public function documents(Request $r)
    {
        $r->validate(['since' => 'nullable|date']);
        $q = Document::where('user_id', $r->user()->id)->with(['tags', 'collections']);
        foreach (['type', 'reading_status', 'extraction_status'] as $key) {
            if ($r->filled($key)) {
                $q->where($key, $r->input($key));
            }
        }
        if ($r->boolean('inbox')) {
            $q->where('archived', false);
        }
        if ($r->filled('collection_id')) {
            $q->whereHas('collections', fn ($q) => $q->where('collections.id', $r->input('collection_id')));
        }
        if ($r->filled('tag_id')) {
            $q->whereHas('tags', fn ($q) => $q->where('tags.id', $r->input('tag_id')));
        }
        if ($r->filled('source')) {
            $q->where('publisher', $r->input('source'));
        }
        if ($r->filled('since')) {
            $q->where('captured_at', '>=', $r->date('since'));
        }
        $sort = in_array($r->input('sort'), ['title', 'published_at', 'captured_at']) ? $r->input('sort') : 'captured_at';

        return $q->orderBy($sort, $sort === 'title' ? 'asc' : 'desc')->paginate(50)->through(fn ($d) => $d->makeHidden(['passages', 'extracted_text']));
    }

    public function document(Request $r, $id)
    {
        Metrics::increment($r->user()->id, 'article_opened');

        return $this->own($r, Document::class, $id)->load(['tags', 'collections']);
    }

    private function assignments(Request $r, Document $doc): void
    {
        if ($r->has('collection_ids')) {
            $ids = $r->input('collection_ids');
            $valid = Collection::where('user_id', $r->user()->id)->whereIn('id', $ids)->count();
            abort_unless($valid === count(array_unique($ids)), 422, 'Invalid collection.');
            $doc->collections()->sync($ids);
        }
        if ($r->has('tags')) {
            $ids = [];
            foreach (array_unique($r->input('tags')) as $name) {
                $ids[] = Tag::firstOrCreate(['user_id' => $r->user()->id, 'name' => trim($name)])->id;
            }$doc->tags()->sync($ids);
        }
    }

    public function capture(Request $r)
    {
        $data = $r->validate(['url' => 'required|string|max:4096', 'title' => 'nullable|string|max:255', 'collection_ids' => 'sometimes|array|max:30', 'collection_ids.*' => 'integer', 'tags' => 'sometimes|array|max:30', 'tags.*' => 'string|min:1|max:100']);
        try {
            $normalized = app(SafeUrl::class)->normalize($data['url']);
            $host = trim(parse_url($normalized, PHP_URL_HOST), '[]');
            if (filter_var($host, FILTER_VALIDATE_IP) && ! app(SafeUrl::class)->publicIp($host)) {
                throw new \InvalidArgumentException('blocked_address');
            }
            // Hostname DNS lookup belongs to the worker: outages must not prevent durable capture acknowledgement.
        } catch (\InvalidArgumentException $e) {
            abort(422, $e->getMessage());
        }
        $doc = Document::withTrashed()->firstOrCreate(['user_id' => $r->user()->id, 'url_hash' => hash('sha256', $normalized)], ['type' => 'web_article', 'title' => $data['title'] ?? parse_url($normalized, PHP_URL_HOST), 'original_url' => $data['url'], 'canonical_url' => $normalized, 'captured_at' => now(), 'extraction_status' => 'queued']);
        $new = $doc->wasRecentlyCreated;
        if ($doc->trashed()) {
            $doc->restore();
        }$this->assignments($r, $doc);
        if ($new) {
            Metrics::increment($r->user()->id, 'article_capture_succeeded');
        }
        if ($new) {
            ExtractDocument::dispatch($doc->id, $doc->user_id)->afterCommit();
        }

        return response()->json($doc->load(['tags', 'collections']), $new ? 202 : 200);
    }

    public function upload(Request $r)
    {
        $r->validate(['file' => 'required|file|max:'.config('workspace.max_file_kb'), 'title' => 'nullable|string|max:255']);
        $f = $r->file('file');
        $mime = $f->getMimeType();
        abort_unless(in_array($mime, ['application/pdf', 'text/plain', 'application/epub+zip']), 422, 'Supported uploads: PDF, EPUB and UTF-8 TXT.');
        $bytes = file_get_contents($f->getRealPath());
        if ($mime === 'text/plain') {
            abort_unless(mb_check_encoding($bytes, 'UTF-8'), 422, 'Text must be UTF-8.');
        }
        $key = $r->user()->id.'/'.Str::uuid().'.enc';
        Storage::disk(config('workspace.storage_disk'))->put($key, Crypt::encryptString($bytes));
        $doc = Document::create(['user_id' => $r->user()->id, 'type' => $mime === 'application/pdf' ? 'pdf' : ($mime === 'application/epub+zip' ? 'epub' : 'text'), 'title' => $r->input('title') ?: mb_substr($f->getClientOriginalName(), 0, 255), 'mime_type' => $mime, 'file_storage_key' => $key, 'captured_at' => now(), 'extraction_status' => 'queued']);
        ExtractDocument::dispatch($doc->id, $doc->user_id)->afterCommit();

        return response()->json($doc, 202);
    }

    public function file(Request $r, $id)
    {
        $d = $this->own($r, Document::class, $id);
        abort_unless($d->file_storage_key, 404);

        return response(Crypt::decryptString(Storage::disk(config('workspace.storage_disk'))->get($d->file_storage_key)), 200, ['Content-Type' => $d->mime_type, 'Content-Disposition' => 'inline; filename="document.'.($d->type === 'epub' ? 'epub' : ($d->type === 'pdf' ? 'pdf' : 'txt')).'"', 'Cache-Control' => 'private, no-store', 'X-Content-Type-Options' => 'nosniff']);
    }

    public function updateDocument(Request $r, $id)
    {
        $d = $this->own($r, Document::class, $id);
        $this->version($r, $d);
        $data = $r->validate(['title' => 'sometimes|string|max:255', 'reading_status' => ['sometimes', Rule::in(['unread', 'reading', 'completed'])], 'archived' => 'sometimes|boolean', 'collection_ids' => 'sometimes|array|max:30', 'collection_ids.*' => 'integer', 'tags' => 'sometimes|array|max:30', 'tags.*' => 'string|min:1|max:100']);
        $this->assignments($r, $d);
        $d->update(collect($data)->except(['tags', 'collection_ids'])->all() + ['version' => $d->version + 1]);

        return $d->load(['tags', 'collections']);
    }

    public function archive(Request $r, $id)
    {
        $d = $this->own($r, Document::class, $id);
        $d->update(['archived' => true, 'version' => $d->version + 1]);

        return $d;
    }

    public function deleteDocument(Request $r, $id)
    {
        $this->own($r, Document::class, $id)->delete();

        return response()->noContent();
    }

    public function retry(Request $r, $id)
    {
        $d = $this->own($r, Document::class, $id);
        abort_unless(in_array($d->extraction_status, ['failed', 'partial', 'unsupported']), 409, 'This capture is not retryable.');
        $d->update(['extraction_status' => 'queued', 'extraction_error_code' => null, 'version' => $d->version + 1]);
        ExtractDocument::dispatch($d->id, $d->user_id)->afterCommit();

        return response()->json($d, 202);
    }

    public function progress(Request $r, $id)
    {
        $this->own($r, Document::class, $id);

        return ReadingProgress::firstOrNew(['user_id' => $r->user()->id, 'document_id' => $id], ['progress_value' => 0, 'version' => 0]);
    }

    public function saveProgress(Request $r, $id)
    {
        $d = $this->own($r, Document::class, $id);
        $data = $r->validate(['progress_value' => 'required|numeric|between:0,1', 'position_data_json' => 'required|array', 'position_data_json.passage_id' => 'sometimes|string|max:100', 'position_data_json.page' => 'sometimes|integer|min:1', 'version' => 'required|integer|min:0']);
        $position = $data['position_data_json'];
        if (isset($position['passage_id'])) {
            abort_unless(collect($d->passages)->contains('id', $position['passage_id']), 422, 'Reading position does not match the source.');
        }
        $p = ReadingProgress::where('user_id', $r->user()->id)->where('document_id', $id)->lockForUpdate()->first();
        if ($p) {
            $this->version($r, $p);
            $p->update($data + []);
            $p->increment('version');
        } else {
            abort_unless($data['version'] === 0, 409, 'Progress changed.');
            $p = ReadingProgress::create($data + ['user_id' => $r->user()->id, 'document_id' => $id]);
            $p->update(['version' => 1]);
        }Metrics::increment($r->user()->id, $data['progress_value'] >= 1 ? 'article_reading_completed' : 'reading_position_saved');
        $d->update(['reading_status' => $data['progress_value'] >= 1 ? 'completed' : 'reading', 'version' => $d->version + 1]);

        return $p->fresh();
    }

    public function notes(Request $r)
    {
        return Note::where('user_id', $r->user()->id)->latest()->get();
    }

    public function createNote(Request $r)
    {
        $data = $r->validate(['title' => 'nullable|string|max:255', 'body' => 'nullable|string|max:100000', 'kind' => 'sometimes|in:draft', 'locator_json' => 'sometimes|array', 'locator_json.passage_id' => 'required_with:locator_json|string|max:100', 'locator_json.start' => 'required_with:locator_json|integer|min:0', 'locator_json.end' => 'required_with:locator_json|integer|gt:locator_json.start', 'selected_text' => 'required_with:locator_json|string|max:20000', 'document_id' => 'nullable|integer', 'highlight_id' => 'nullable|integer']);
        if (isset($data['document_id'])) {
            $this->own($r, Document::class, $data['document_id']);
        }if (isset($data['highlight_id'])) {
            $h = $this->own($r, Highlight::class, $data['highlight_id']);
            abort_if(isset($data['document_id']) && $data['document_id'] !== $h->document_id, 422, 'Highlight belongs to another document.');
            $data['document_id'] = $h->document_id;
        }
        $isDraft = ($data['kind'] ?? null) === 'draft';
        abort_if($isDraft && isset($data['document_id']), 422, 'Drafts cannot be source annotations.');
        abort_unless($isDraft || (isset($data['body']) && $data['body'] !== ''), 422, 'A note needs text.');
        $metadata = $isDraft ? ['kind' => 'draft', 'references' => []] : [];
        if (isset($data['locator_json'])) {
            abort_unless(isset($data['document_id']), 422, 'A passage note needs a source.');
            $doc = $this->own($r, Document::class, $data['document_id']);
            $loc = $data['locator_json'];
            $passage = collect($doc->passages)->firstWhere('id', $loc['passage_id']);
            abort_unless($passage && $loc['end'] <= mb_strlen($passage['text']) && mb_substr($passage['text'], $loc['start'], $loc['end'] - $loc['start']) === $data['selected_text'], 422, 'Selection does not match the source.');
            $loc = array_intersect_key($loc, array_flip(['passage_id', 'start', 'end']));
            $loc['content_hash'] = $doc->content_hash;
            $metadata['source_reference'] = ['title' => $doc->title, 'original_url' => $doc->original_url, 'content_hash' => $doc->content_hash, 'locator_json' => $loc, 'quoted_text' => $data['selected_text']];
        }
        unset($data['kind'], $data['locator_json'], $data['selected_text']);
        $data['body'] = $data['body'] ?? '';
        $data['metadata_json'] = $metadata;
        Metrics::increment($r->user()->id, 'note_created');

        return response()->json(Note::create($data + ['user_id' => $r->user()->id]), 201);
    }

    public function updateNote(Request $r, $id)
    {
        User::whereKey($r->user()->id)->lockForUpdate()->firstOrFail();
        $n = Note::where('user_id', $r->user()->id)->lockForUpdate()->findOrFail($id);
        $this->version($r, $n);
        $data = $r->validate(['body' => ($n->metadata_json['kind'] ?? null) === 'draft' ? 'present|nullable|string|max:100000' : 'required|string|max:100000', 'title' => 'nullable|string|max:255']);
        abort_if(($n->metadata_json['kind'] ?? null) !== 'draft' && array_key_exists('title', $data), 422, 'Notes are edited by content only.');
        $data['body'] = $data['body'] ?? '';
        if (($n->metadata_json['kind'] ?? null) === 'draft') {
            $metadata = $n->metadata_json;
            $metadata['legacy_body'] ??= $n->body;
            foreach ($metadata['references'] ?? [] as $index => $reference) {
                $block = trim(($reference['quoted_text'] ?? '')."\n".($reference['note_body'] ?? '')."\n— ".($reference['title'] ?? ''));
                $metadata['references'][$index]['legacy_embedded'] = str_contains($data['body'], $block);
            }
            $data['metadata_json'] = $metadata;
        }
        $n->update($data + ['version' => $n->version + 1]);

        return $n;
    }

    public function appendNote(Request $r, $id)
    {
        User::whereKey($r->user()->id)->lockForUpdate()->firstOrFail();
        $draft = Note::where('user_id', $r->user()->id)->lockForUpdate()->findOrFail($id);
        $this->version($r, $draft);
        $data = $r->validate(['note_id' => 'required|integer']);
        $note = $this->own($r, Note::class, $data['note_id']);
        abort_unless(($draft->metadata_json['kind'] ?? null) === 'draft' && $note->document_id, 422, 'Choose a source note and a draft.');
        $doc = $this->own($r, Document::class, $note->document_id);
        $reference = $note->metadata_json['source_reference'] ?? ['title' => $doc->title, 'original_url' => $doc->original_url, 'content_hash' => $doc->content_hash];
        unset($reference['quoted_text']);
        $reference['note_body'] = $note->body;
        $reference['note_key'] = $note->metadata_json['note_key'] ?? null;
        if (! $reference['note_key']) {
            $note->save();
            $reference['note_key'] = $note->metadata_json['note_key'];
        }
        $metadata = $draft->metadata_json;
        if (collect($metadata['references'] ?? [])->contains(fn ($ref) => ($ref['note_key'] ?? null) === $reference['note_key'])) {
            return $draft;
        }
        $metadata['references'][] = $reference;
        $draft->update(['metadata_json' => $metadata, 'version' => $draft->version + 1]);

        return $draft;
    }

    public function duplicateNote(Request $r, $id): JsonResponse
    {
        User::whereKey($r->user()->id)->lockForUpdate()->firstOrFail();
        $note = Note::where('user_id', $r->user()->id)->lockForUpdate()->findOrFail($id);
        $this->version($r, $note);
        abort_if(($note->metadata_json['kind'] ?? null) === 'draft', 422, 'Choose a note.');
        $data = $r->validate(['draft_id' => 'required_with:draft_version,reference_index|integer', 'draft_version' => 'required_with:draft_id,reference_index|integer|min:1', 'reference_index' => 'required_with:draft_id,draft_version|integer|min:0']);
        if (! isset($note->metadata_json['note_key'])) {
            $note->save();
        }
        $draft = null;
        if (isset($data['draft_id'])) {
            $draft = Note::where('user_id', $r->user()->id)->lockForUpdate()->findOrFail($data['draft_id']);
            abort_unless(($draft->metadata_json['kind'] ?? null) === 'draft', 422, 'Choose a document.');
            abort_if($draft->version !== $data['draft_version'], 409, 'Document changed; reopen it.');
            $reference = $draft->metadata_json['references'][$data['reference_index']] ?? null;
            $matches = $reference && ($reference['note_key'] ?? null) === $note->metadata_json['note_key'];
            if ($reference && ! ($reference['historical_only'] ?? false) && ! isset($reference['note_key']) && SharedNotes::matches($reference, $note)) {
                $matches = Note::where('user_id', $r->user()->id)->whereNotNull('document_id')->get()->filter(fn ($candidate) => SharedNotes::matches($reference, $candidate))->count() === 1;
            }
            abort_unless($matches, 422, 'Attachment does not match the note.');
        }
        SharedNotes::adoptLegacy($note);
        $metadata = ['note_key' => (string) Str::uuid()];
        if (isset($note->metadata_json['source_reference'])) {
            $metadata['source_reference'] = $note->metadata_json['source_reference'];
        }
        $copy = Note::create(['user_id' => $r->user()->id, 'document_id' => $note->document_id, 'highlight_id' => $note->highlight_id, 'body' => $note->body, 'metadata_json' => $metadata]);
        if ($draft) {
            $draft->refresh();
            $metadata = $draft->metadata_json;
            $metadata['references'][$data['reference_index']]['note_key'] = $copy->metadata_json['note_key'];
            $draft->update(['metadata_json' => $metadata, 'version' => $draft->version + 1]);
        }

        return response()->json(['note' => $copy, 'draft' => $draft], 201);
    }

    public function deleteNote(Request $r, $id)
    {
        User::whereKey($r->user()->id)->lockForUpdate()->firstOrFail();
        $note = $this->own($r, Note::class, $id);
        if (($note->metadata_json['kind'] ?? null) !== 'draft') {
            if (! isset($note->metadata_json['note_key'])) {
                $note->save();
            }
            SharedNotes::adoptLegacy($note);
        }
        $note->delete();

        return response()->noContent();
    }

    public function highlights(Request $r, $id = null)
    {
        if ($id) {
            $this->own($r, Document::class, $id);
        }

        return Highlight::where('user_id', $r->user()->id)->where(fn ($q) => $q->whereNull('metadata_json->removed')->orWhere('metadata_json->removed', false))->when($id, fn ($q) => $q->where('document_id', $id))->latest()->get();
    }

    public function createHighlight(Request $r, $id)
    {
        $d = $this->own($r, Document::class, $id);
        $data = $r->validate(['selected_text' => 'required|string|max:20000', 'locator_json' => 'required|array', 'locator_json.passage_id' => 'required|string|max:100', 'locator_json.start' => 'required|integer|min:0', 'locator_json.end' => 'required|integer|gt:locator_json.start', 'color' => 'sometimes|in:yellow,green,blue,pink', 'note_text' => 'nullable|string|max:100000']);
        $passage = collect($d->passages)->firstWhere('id', $data['locator_json']['passage_id']);
        abort_unless($passage, 422, 'Passage not found.');
        $loc = $data['locator_json'];
        abort_unless(mb_substr($passage['text'], $loc['start'], $loc['end'] - $loc['start']) === $data['selected_text'], 422, 'Selection does not match the source.');
        $data['locator_json']['content_hash'] = $d->content_hash;
        Metrics::increment($r->user()->id, 'highlight_created');

        return response()->json(Highlight::create($data + ['document_id' => $id, 'user_id' => $r->user()->id]), 201);
    }

    public function updateHighlight(Request $r, $id)
    {
        $h = $this->own($r, Highlight::class, $id);
        $this->version($r, $h);
        $data = $r->validate(['color' => 'sometimes|in:yellow,green,blue,pink', 'note_text' => 'nullable|string|max:100000']);
        $h->update($data + ['version' => $h->version + 1]);

        return $h;
    }

    public function deleteHighlight(Request $r, $id)
    {
        $this->own($r, Highlight::class, $id)->delete();

        return response()->noContent();
    }

    public function collections(Request $r)
    {
        return Collection::where('user_id', $r->user()->id)->orderBy('name')->get();
    }

    public function createCollection(Request $r)
    {
        $data = $r->validate(['name' => ['required', 'string', 'max:100', Rule::unique('collections')->where('user_id', $r->user()->id)], 'description' => 'nullable|string|max:2000']);

        return response()->json(Collection::create($data + ['user_id' => $r->user()->id]), 201);
    }

    public function updateCollection(Request $r, $id)
    {
        $c = $this->own($r, Collection::class, $id);
        $data = $r->validate(['name' => ['required', 'string', 'max:100', Rule::unique('collections')->where('user_id', $r->user()->id)->ignore($id)], 'description' => 'nullable|string|max:2000']);
        $c->update($data);

        return $c;
    }

    public function deleteCollection(Request $r, $id)
    {
        $this->own($r, Collection::class, $id)->delete();

        return response()->noContent();
    }

    public function tags(Request $r)
    {
        return Tag::where('user_id', $r->user()->id)->orderBy('name')->get();
    }

    public function createTag(Request $r)
    {
        $data = $r->validate(['name' => 'required|string|min:1|max:100']);

        return Tag::firstOrCreate($data + ['user_id' => $r->user()->id]);
    }

    public function search(Request $r)
    {
        $r->validate(['q' => 'required|string|min:1|max:200']);
        $term = $r->input('q');
        Metrics::increment($r->user()->id, 'search_performed');
        $q = Document::where('user_id', $r->user()->id)->with(['tags', 'collections']);
        if (DB::getDriverName() === 'pgsql') {
            $q->whereRaw("search_vector @@ plainto_tsquery('simple', ?)", [$term]);
        } else {
            $q->where(fn ($q) => $q->where('title', 'like', '%'.$term.'%')->orWhere('extracted_text', 'like', '%'.$term.'%'));
        }

        return ['documents' => $q->limit(50)->get()->makeHidden(['passages', 'extracted_text']), 'notes' => Note::where('user_id', $r->user()->id)->where('body', 'like', '%'.$term.'%')->limit(50)->get(), 'highlights' => Highlight::where('user_id', $r->user()->id)->where(fn ($q) => $q->whereNull('metadata_json->removed')->orWhere('metadata_json->removed', false))->where('selected_text', 'like', '%'.$term.'%')->limit(50)->get(), 'collections' => Collection::where('user_id', $r->user()->id)->where('name', 'like', '%'.$term.'%')->limit(50)->get(), 'tags' => Tag::where('user_id', $r->user()->id)->where('name', 'like', '%'.$term.'%')->limit(50)->get()];
    }

    public function syncPull(Request $r)
    {
        $r->validate(['since' => 'nullable|date', 'until' => 'nullable|date', 'page' => 'nullable|integer|min:1']);
        $cutoff = $r->filled('until') ? $r->date('until') : now();
        $result = ['cursor' => $cutoff->toISOString(), 'page' => (int) $r->input('page', 1), 'last_page' => 1];
        foreach (['documents' => Document::class, 'notes' => Note::class, 'highlights' => Highlight::class, 'reading_progress' => ReadingProgress::class, 'collections' => Collection::class, 'tags' => Tag::class] as $name => $model) {
            $q = $model::where('user_id', $r->user()->id)->where('updated_at', '<=', $cutoff);
            if ($name !== 'reading_progress') {
                $q->withTrashed();
            }if ($name === 'documents') {
                $q->with(['tags', 'collections']);
            }if ($r->filled('since')) {
                $q->where('updated_at', '>=', $r->date('since')->startOfSecond());
            }
            $page = $q->orderBy('id')->paginate($name === 'documents' ? 10 : 50);
            $result[$name] = $page->items();
            $result['last_page'] = max($result['last_page'], $page->lastPage());
        }

        return $result;
    }

    public function syncPush(Request $r)
    {
        User::whereKey($r->user()->id)->lockForUpdate()->firstOrFail();
        $r->validate(['operations' => 'required|array|max:50', 'operations.*.id' => 'required|uuid', 'operations.*.type' => 'required|string', 'operations.*.payload' => 'required|array']);
        $results = [];
        foreach ($r->input('operations') as $op) {
            $cached = SyncOperation::where('user_id', $r->user()->id)->where('client_operation_id', $op['id'])->first();
            if ($cached) {
                $results[] = ['id' => $op['id'], 'result' => $cached->result];

                continue;
            }$request = Request::create('/', 'POST', $op['payload']);
            $request->setUserResolver(fn () => $r->user());
            $id = $op['payload']['entity_id'] ?? null;
            $result = match ($op['type']) {
                'capture' => $this->capture($request),'create_note' => $this->createNote($request),'update_note' => $this->updateNote($request, $id),'create_highlight' => $this->createHighlight($request, $op['payload']['document_id'] ?? null),'progress' => $this->saveProgress($request, $op['payload']['document_id'] ?? null),'archive' => $this->archive($request, $id),'update_document' => $this->updateDocument($request, $id),'update_highlight' => $this->updateHighlight($request, $id),'create_collection' => $this->createCollection($request),'create_tag' => $this->createTag($request),'update_collection' => $this->updateCollection($request, $id),default => abort(422, 'Unsupported operation.')
            };
            $result = $result instanceof JsonResponse ? $result->getData(true) : json_decode(json_encode($result), true);
            SyncOperation::create(['user_id' => $r->user()->id, 'client_operation_id' => $op['id'], 'result' => $result]);
            $results[] = ['id' => $op['id'], 'result' => $result];
        }

        return ['results' => $results];
    }

    public function export(Request $r)
    {
        $out = ['exported_at' => now()->toISOString(), 'user' => $r->user()->only(['name', 'email', 'locale'])];
        foreach (['documents' => Document::class, 'notes' => Note::class, 'highlights' => Highlight::class, 'collections' => Collection::class, 'tags' => Tag::class, 'reading_progress' => ReadingProgress::class, 'ai_conversations' => AiConversation::class, 'ai_messages' => AiMessage::class] as $name => $model) {
            $q = $model::where('user_id', $r->user()->id);
            if ($name === 'documents') {
                $q->with(['tags', 'collections']);
            }$out[$name] = $q->get();
        }

        return response()->json($out)->header('Content-Disposition', 'attachment; filename="reading-workspace-export.json"')->header('Cache-Control', 'no-store');
    }

    public function deleteAccount(Request $r)
    {
        $r->validate(['password' => 'required|string']);
        abort_unless(Hash::check($r->input('password'), $r->user()->password), 422, 'Incorrect password.');
        $renewing = Subscription::where('user_id', $r->user()->id)->whereIn('provider', ['stripe', 'revenuecat'])->whereIn('status', ['active', 'trialing', 'past_due'])->where('cancel_at_period_end', false)->exists();
        abort_if($renewing, 409, 'Cancel the subscription through its provider before deleting the account.');
        $keys = Document::withTrashed()->where('user_id', $r->user()->id)->whereNotNull('file_storage_key')->pluck('file_storage_key');
        foreach ($keys as $key) {
            Storage::disk(config('workspace.storage_disk'))->delete($key);
        }
        Storage::disk(config('workspace.storage_disk'))->deleteDirectory('migrations/'.$r->user()->id);
        DB::table('usage_metrics')->where('pseudonym', hash_hmac('sha256', now()->format('Y-m').':'.$r->user()->id, config('app.key')))->delete();
        $r->user()->tokens()->delete();
        $uid = $r->user()->id;
        $r->user()->delete();
        DB::table('sessions')->where('user_id', $uid)->delete();

        return response()->noContent();
    }
}
