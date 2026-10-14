<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\SoftDeletes;

class Collection extends Model
{
    use SoftDeletes;

    protected $table = 'collections';

    protected $guarded = ['id'];

    protected $hidden = ['file_storage_key', 'url_hash', 'search_vector'];

    protected function casts(): array
    {
        return ['metadata_json' => 'array'];
    }
}
