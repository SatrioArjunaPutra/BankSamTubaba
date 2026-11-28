<?php

namespace App\Http\Resources;

use App\Models\Armada;
use Illuminate\Http\Request;

/**
 * Armada untuk pengelola bank sampahnya sendiri: data armada ditambah posisi
 * terakhir selama bentor online, angka hari ini, dan nilai warga bulan ini.
 * Dipakai peta armada dan penugasan pintar.
 *
 * @mixin Armada
 */
class ArmadaPengelolaResource extends ArmadaResource
{
    /**
     * @param  array{jemput_selesai: int, total_kg: float}  $hariIni
     * @param  array{rata2_rating: float|null, jumlah_rating: int}  $bulanIni
     */
    public function __construct(Armada $resource, private array $hariIni, private array $bulanIni)
    {
        parent::__construct($resource);
    }

    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return parent::toArray($request) + [
            'lokasi' => $this->lokasi_at === null ? null : [
                'lat' => $this->lat_terakhir,
                'lng' => $this->lng_terakhir,
                'diperbarui_at' => $this->lokasi_at->toIso8601String(),
                'basi' => $this->resource->lokasiBasi(),
            ],
            'hari_ini' => [
                'jemput_selesai' => $this->hariIni['jemput_selesai'],
                'total_kg' => $this->hariIni['total_kg'],
            ],
            'rata2_rating' => $this->bulanIni['rata2_rating'],
            'jumlah_rating' => $this->bulanIni['jumlah_rating'],
        ];
    }
}
