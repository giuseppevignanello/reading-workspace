<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class MigrationBatch extends Model
{
    use HasFactory;

    protected $guarded = ['id'];

    public $incrementing = false;

    protected $keyType = 'string';

    protected $hidden = ['payload_json', 'file_storage_key'];

    protected function casts(): array
    {
        return ['manifest' => 'array', 'result' => 'array'];
    }
}
