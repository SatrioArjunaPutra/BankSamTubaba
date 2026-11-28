<?php

namespace App\Models;

use App\Enums\AlasanKendala;
use App\Enums\StatusPenjemputan;
use App\Models\Concerns\BelongsToBankSampah;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

class Penjemputan extends Model
{
    use BelongsToBankSampah;

    protected $table = 'penjemputan';

    protected $fillable = [
        'warga_id', 'bank_sampah_id', 'alamat', 'lat', 'lng',
        'perkiraan_kg', 'catatan', 'foto_path',
    ];

    protected function casts(): array
    {
        return [
            'status' => StatusPenjemputan::class,
            'lat' => 'float',
            'lng' => 'float',
            'perkiraan_kg' => 'decimal:2',
            'jadwal_at' => 'datetime',
            'dijadwalkan_at' => 'datetime',
            'diterima_at' => 'datetime',
            'sampai_at' => 'datetime',
            'diambil_at' => 'datetime',
            'selesai_at' => 'datetime',
            'kendala_alasan' => AlasanKendala::class,
            'kendala_at' => 'datetime',
            'rating' => 'integer',
            'dinilai_at' => 'datetime',
        ];
    }

    public function warga(): BelongsTo
    {
        return $this->belongsTo(User::class, 'warga_id');
    }

    public function armada(): BelongsTo
    {
        return $this->belongsTo(Armada::class);
    }

    public function setoran(): HasOne
    {
        return $this->hasOne(Setoran::class);
    }

    public function pesan(): HasMany
    {
        return $this->hasMany(PesanJemput::class);
    }

    /** Pesan chat paling akhir, untuk pratinjau di daftar pesan. */
    public function pesanTerakhir(): HasOne
    {
        return $this->hasOne(PesanJemput::class)->latestOfMany();
    }
}
