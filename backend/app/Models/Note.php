<?php

namespace App\Models;

use App\Services\SharedNotes;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;

class Note extends Model
{
    use SoftDeletes;

    protected $table = 'notes';

    protected $guarded = ['id'];

    protected $hidden = ['file_storage_key', 'url_hash', 'search_vector'];

    protected static function booted(): void
    {
        static::saving(function (Note $note): void {
            if (($note->metadata_json['kind'] ?? null) !== 'draft') {
                $metadata = $note->metadata_json ?? [];
                $originalKey = $note->getOriginal('metadata_json')['note_key'] ?? null;
                $metadata['note_key'] ??= $originalKey ?? (string) Str::uuid();
                abort_if($originalKey && $originalKey !== $metadata['note_key'], 422, 'Shared note identity cannot change.');
                abort_if(Note::withTrashed()->where('user_id', $note->user_id)->where('metadata_json->note_key', $metadata['note_key'])->when($note->exists, fn ($query) => $query->where('id', '!=', $note->id))->exists(), 422, 'Shared note identity is already in use.');
                $note->metadata_json = $metadata;
                if ($note->exists && $note->isDirty('body')) {
                    $original = clone $note;
                    $original->body = $note->getOriginal('body');
                    SharedNotes::adoptLegacy($original);
                }
            }
        });
    }

    protected function casts(): array
    {
        return ['metadata_json' => 'array'];
    }
}
