<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class MigrationRecord extends Model
{
    use HasFactory;

    protected $guarded = ['id'];

    protected $hidden = ['payload_json', 'file_storage_key'];

    protected function casts(): array
    {
        return [];
    }
}
