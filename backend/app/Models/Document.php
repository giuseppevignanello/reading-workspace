<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\SoftDeletes;

class Document extends Model
{
    use SoftDeletes;

    protected $table = 'documents';

    protected $appends = ['has_file'];

    public function getHasFileAttribute(): bool
    {
        return $this->file_storage_key !== null;
    }

    protected $guarded = ['id'];

    protected $hidden = ['file_storage_key', 'url_hash', 'search_vector'];

    protected function casts(): array
    {
        return ['passages' => 'array', 'metadata_json' => 'array', 'archived' => 'boolean', 'captured_at' => 'datetime'];
    }

    public function tags()
    {
        return $this->belongsToMany(Tag::class, 'document_tag');
    }

    public function collections()
    {
        return $this->belongsToMany(Collection::class, 'document_collection');
    }
}
