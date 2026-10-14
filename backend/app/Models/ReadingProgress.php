<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ReadingProgress extends Model
{
    protected $table = 'reading_progress';

    protected $guarded = ['id'];

    protected $hidden = ['file_storage_key', 'url_hash', 'search_vector'];

    protected function casts(): array
    {
        return ['metadata_json' => 'array', 'position_data_json' => 'array'];
    }
}
