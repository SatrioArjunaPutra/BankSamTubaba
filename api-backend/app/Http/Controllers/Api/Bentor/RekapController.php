<?php

namespace App\Http\Controllers\Api\Bentor;

use App\Enums\StatusPenjemputan;
use App\Http\Controllers\Controller;
use App\Models\Penjemputan;
use App\Models\Setoran;
use App\Services\KinerjaBentorService;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Rekap kerja bentor: jemputan selesai dan berat sampah yang dibawa,
 * hari ini, bulan ini, tujuh hari terakhir (WIB), dan ulasan terbaru warga.
 * Hanya tugas armada miliknya sendiri.
 */
class RekapController extends Controller
{
    public function __invoke(Request $request, KinerjaBentorService $kinerja): JsonResponse
    {
        $armadaId = $request->user()->armada?->id ?? 0;
        $sekarang = CarbonImmutable::now('Asia/Jakarta');
        $performa = $kinerja->untukArmada([$armadaId], $sekarang->startOfMonth(), $sekarang->endOfMonth())[$armadaId];

        return $this->sukses('Rekap kerja berhasil dimuat.', [
            'hari_ini' => $this->hitung($armadaId, $sekarang->startOfDay(), $sekarang->endOfDay()),
            'bulan_ini' => $this->hitung($armadaId, $sekarang->startOfMonth(), $sekarang->endOfMonth()),
            'tujuh_hari' => $this->tujuhHari($armadaId, $sekarang),
            'ulasan_terbaru' => $this->ulasanTerbaru($armadaId),
            // Skor performa bulan ini seperti di aplikasi driver
            'performa_bulan_ini' => [
                'tepat_waktu_persen' => $performa['tepat_waktu_persen'],
                'respons_menit' => $performa['respons_menit'],
                'toleransi_tepat_waktu_menit' => KinerjaBentorService::TOLERANSI_TEPAT_WAKTU_MENIT,
            ],
        ]);
    }

    /**
     * @return array{jemput_selesai: int, total_kg: float, rata2_rating: float|null, jumlah_rating: int}
     */
    private function hitung(int $armadaId, CarbonImmutable $awal, CarbonImmutable $akhir): array
    {
        $selesai = Penjemputan::where('armada_id', $armadaId)
            ->where('status', StatusPenjemputan::Selesai->value)
            ->whereBetween('selesai_at', [$awal->utc(), $akhir->utc()]);

        // Scope global Setoran sudah membuang setoran batal, sama seperti di dashboard
        $kg = Setoran::whereIn('penjemputan_id', (clone $selesai)->select('id'))->sum('total_kg');

        $rating = (clone $selesai)->whereNotNull('rating')->selectRaw('avg(rating) as rata2, count(*) as jumlah')->first();

        return [
            'jemput_selesai' => $selesai->count(),
            'total_kg' => round((float) $kg, 2),
            'rata2_rating' => $rating && $rating->jumlah > 0 ? round((float) $rating->rata2, 1) : null,
            'jumlah_rating' => (int) ($rating->jumlah ?? 0),
        ];
    }

    /**
     * Jemputan selesai dan berat per hari (WIB), enam hari lalu sampai hari ini,
     * untuk grafik mingguan. Dua query; pengelompokan hari dilakukan di PHP agar
     * sama di SQLite dan PostgreSQL.
     *
     * @return list<array{tanggal: string, jemput_selesai: int, total_kg: float}>
     */
    private function tujuhHari(int $armadaId, CarbonImmutable $sekarang): array
    {
        $awal = $sekarang->subDays(6)->startOfDay();
        $selesai = Penjemputan::where('armada_id', $armadaId)
            ->where('status', StatusPenjemputan::Selesai->value)
            ->whereBetween('selesai_at', [$awal->utc(), $sekarang->endOfDay()->utc()])
            ->get(['id', 'selesai_at']);
        $kg = Setoran::whereIn('penjemputan_id', $selesai->pluck('id'))->pluck('total_kg', 'penjemputan_id');

        $hari = [];
        for ($i = 0; $i < 7; $i++) {
            $hari[$awal->addDays($i)->toDateString()] = ['jemput_selesai' => 0, 'total_kg' => 0.0];
        }
        foreach ($selesai as $p) {
            $tanggal = $p->selesai_at->setTimezone('Asia/Jakarta')->toDateString();
            if (isset($hari[$tanggal])) {
                $hari[$tanggal]['jemput_selesai']++;
                $hari[$tanggal]['total_kg'] += (float) ($kg[$p->id] ?? 0);
            }
        }

        return array_map(
            fn (string $tanggal) => [
                'tanggal' => $tanggal,
                'jemput_selesai' => $hari[$tanggal]['jemput_selesai'],
                'total_kg' => round($hari[$tanggal]['total_kg'], 2),
            ],
            array_keys($hari),
        );
    }

    /**
     * Lima penilaian terbaru dari warga. Nama warga disingkat ke nama depan
     * agar bentor tahu konteksnya tanpa membuka data pribadi lebih jauh.
     *
     * @return list<array{rating: int, ulasan: string|null, warga: string, at: string|null}>
     */
    private function ulasanTerbaru(int $armadaId): array
    {
        return Penjemputan::with('warga:id,name,foto_path')
            ->where('armada_id', $armadaId)
            ->whereNotNull('dinilai_at')
            ->latest('dinilai_at')
            ->limit(5)
            ->get()
            ->map(fn (Penjemputan $p) => [
                'rating' => (int) $p->rating,
                'ulasan' => $p->ulasan,
                'warga' => strtok((string) ($p->warga?->name ?? 'Warga'), ' ') ?: 'Warga',
                'at' => $p->dinilai_at?->toIso8601String(),
            ])
            ->values()
            ->all();
    }
}
