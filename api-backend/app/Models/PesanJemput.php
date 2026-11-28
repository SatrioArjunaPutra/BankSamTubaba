<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Pesan antara warga dan bentor yang ditugaskan dalam satu penjemputan.
 */
class PesanJemput extends Model
{
    protected $table = 'pesan_jemput';

    protected $fillable = ['penjemputan_id', 'pengirim_id', 'isi'];

    protected function casts(): array
    {
        return ['dibaca_at' => 'datetime'];
    }

    public function penjemputan(): BelongsTo
    {
        return $this->belongsTo(Penjemputan::class);
    }

    public function pengirim(): BelongsTo
    {
        return $this->belongsTo(User::class, 'pengirim_id');
    }
}
