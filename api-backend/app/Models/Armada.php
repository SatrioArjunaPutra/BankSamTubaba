<?php

namespace App\Models;

use App\Enums\StatusArmada;
use App\Enums\StatusPenjemputan;
use App\Models\Concerns\BelongsToBankSampah;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Armada extends Model
{
    use BelongsToBankSampah;

    protected $table = 'armada';

    /** Posisi lebih tua dari ini ditandai basi (sinyal hilang atau aplikasi bentor ditutup). */
    public const BATAS_BASI_MENIT = 5;

    protected $fillable = ['bank_sampah_id', 'driver_id', 'plat_nomor', 'kapasitas_kg', 'status'];

    protected function casts(): array
    {
        return [
            'kapasitas_kg' => 'decimal:2',
            'status' => StatusArmada::class,
            'lat_terakhir' => 'float',
            'lng_terakhir' => 'float',
            'lokasi_at' => 'datetime',
        ];
    }

    /** Hentikan berbagi lokasi: posisi terakhir dihapus, tidak ada riwayat yang disimpan. */
    public function hapusLokasi(): void
    {
        $this->forceFill(['lat_terakhir' => null, 'lng_terakhir' => null, 'lokasi_at' => null])->save();
    }

    public function lokasiBasi(): bool
    {
        return $this->lokasi_at !== null && $this->lokasi_at->lt(now()->subMinutes(self::BATAS_BASI_MENIT));
    }

    public function driver(): BelongsTo
    {
        return $this->belongsTo(User::class, 'driver_id');
    }

    // Penjemputan yang sudah ditugaskan dan belum selesai
    public function tugasAktif(): HasMany
    {
        return $this->hasMany(Penjemputan::class)->whereIn('status', [
            StatusPenjemputan::Dijadwalkan->value,
            StatusPenjemputan::Menuju->value,
            StatusPenjemputan::Diambil->value,
        ]);
    }
}
