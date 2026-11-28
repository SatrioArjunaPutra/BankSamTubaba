<?php

namespace App\Services;

use App\Enums\StatusPenjemputan;
use App\Models\Penjemputan;
use App\Models\Setoran;
use Carbon\CarbonInterface;

/**
 * Angka kinerja bentor per armada dalam satu rentang waktu, seperti skor
 * performa di aplikasi driver: jemput selesai, berat, nilai warga, ketepatan
 * tiba, dan kecepatan menerima tugas. Pengelompokan dilakukan di PHP agar
 * hasilnya sama di SQLite dan PostgreSQL.
 */
class KinerjaBentorService
{
    /** Tiba paling lambat sekian menit setelah jadwal masih dihitung tepat waktu. */
    public const TOLERANSI_TEPAT_WAKTU_MENIT = 15;

    /**
     * @param  list<int>  $armadaIds
     * @return array<int, array{jemput_selesai: int, total_kg: float, rata2_rating: float|null, jumlah_rating: int, tepat_waktu_persen: int|null, respons_menit: int|null}>
     */
    public function untukArmada(array $armadaIds, CarbonInterface $awal, CarbonInterface $akhir): array
    {
        $kosong = [
            'jemput_selesai' => 0,
            'total_kg' => 0.0,
            'rata2_rating' => null,
            'jumlah_rating' => 0,
            'tepat_waktu_persen' => null,
            'respons_menit' => null,
        ];
        $hasil = array_fill_keys($armadaIds, $kosong);
        if ($armadaIds === []) {
            return $hasil;
        }

        $selesai = Penjemputan::whereIn('armada_id', $armadaIds)
            ->where('status', StatusPenjemputan::Selesai->value)
            ->whereBetween('selesai_at', [$awal->copy()->utc(), $akhir->copy()->utc()])
            ->get(['id', 'armada_id', 'rating', 'jadwal_at', 'sampai_at', 'dijadwalkan_at', 'diterima_at']);
        // Scope global Setoran sudah membuang setoran batal
        $kg = Setoran::whereIn('penjemputan_id', $selesai->pluck('id'))->pluck('total_kg', 'penjemputan_id');

        foreach ($selesai->groupBy('armada_id') as $armadaId => $daftar) {
            $dinilai = $daftar->whereNotNull('rating');
            // Hanya tugas yang punya jadwal dan waktu tiba yang bisa dinilai ketepatannya
            $terukur = $daftar->filter(fn (Penjemputan $p) => $p->jadwal_at !== null && $p->sampai_at !== null);
            $tepat = $terukur->filter(
                fn (Penjemputan $p) => $p->sampai_at->lte($p->jadwal_at->copy()->addMinutes(self::TOLERANSI_TEPAT_WAKTU_MENIT)),
            );
            $respons = $daftar
                ->filter(fn (Penjemputan $p) => $p->dijadwalkan_at !== null && $p->diterima_at !== null)
                ->map(fn (Penjemputan $p) => max(0, $p->dijadwalkan_at->diffInSeconds($p->diterima_at, false)) / 60);

            $hasil[(int) $armadaId] = [
                'jemput_selesai' => $daftar->count(),
                'total_kg' => round((float) $daftar->sum(fn (Penjemputan $p) => (float) ($kg[$p->id] ?? 0)), 2),
                'rata2_rating' => $dinilai->isEmpty() ? null : round((float) $dinilai->avg('rating'), 1),
                'jumlah_rating' => $dinilai->count(),
                'tepat_waktu_persen' => $terukur->isEmpty() ? null : (int) round($tepat->count() / $terukur->count() * 100),
                'respons_menit' => $respons->isEmpty() ? null : (int) round($respons->avg()),
            ];
        }

        return $hasil;
    }
}
