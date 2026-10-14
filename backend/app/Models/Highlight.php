<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\SoftDeletes;

class Highlight extends Model
{
    use SoftDeletes;

    protected $table = 'highlights';

    protected $guarded = ['id'];

    protected $hidden = ['file_storage_key', 'url_hash', 'search_vector'];

    protected function casts(): array
    {
        return ['metadata_json' => 'array', 'locator_json' => 'array'];
    }
}
