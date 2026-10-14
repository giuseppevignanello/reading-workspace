<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class SyncOperation extends Model
{
    protected $table = 'sync_operations';

    protected $guarded = ['id'];

    protected $hidden = ['file_storage_key', 'url_hash', 'search_vector'];

    protected function casts(): array
    {
        return ['result' => 'array'];
    }
}
