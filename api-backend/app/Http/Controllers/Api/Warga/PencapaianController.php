<?php

namespace App\Http\Controllers\Api\Warga;

use App\Enums\StatusPenjemputan;
use App\Enums\TipeSetoran;
use App\Http\Controllers\Controller;
use App\Models\Penjemputan;
use App\Models\Setoran;
use App\Support\Uang;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Pencapaian warga dari seluruh bank sampah: angka setoran dan lencana.
 * Setoran yang dibatalkan tidak dihitung (scope global Setoran).
 */
class PencapaianController extends Controller
{
    public function __invoke(Request $request): JsonResponse
    {
        $wargaId = $request->user()->id;
        $setoran = Setoran::where('warga_id', $wargaId)->get(['tipe', 'total_kg', 'created_at']);
        $awalBulan = CarbonImmutable::now('Asia/Jakarta')->startOfMonth()->utc();

        $kgSen = fn ($daftar) => $daftar->sum(fn (Setoran $s) => Uang::keSen($s->total_kg));
        $donasi = $setoran->where('tipe', TipeSetoran::Donasi);

        $angka = [
            'jumlah_setor' => $setoran->count(),
            'total_kg' => $kgSen($setoran) / 100,
            'kg_bulan_ini' => $kgSen($setoran->filter(fn (Setoran $s) => $s->created_at >= $awalBulan)) / 100,
            'jumlah_donasi' => $donasi->count(),
            'kg_donasi' => $kgSen($donasi) / 100,
            'jemput_selesai' => Penjemputan::where('warga_id', $wargaId)->where('status', StatusPenjemputan::Selesai->value)->count(),
        ];

        return $this->sukses('Pencapaian berhasil dimuat.', [
            ...$angka,
            'lencana' => $this->lencana($angka),
        ]);
    }

    /**
     * @param  array<string, int|float>  $a
     * @return list<array{kode: string, judul: string, keterangan: string, tercapai: bool, progres: float}>
     */
    private function lencana(array $a): array
    {
        $daftar = [
            ['setor_pertama', 'Langkah pertama', 'Menyetor sampah pertama kali', $a['jumlah_setor'], 1],
            ['setor_10', 'Penabung rajin', 'Menyetor 10 kali', $a['jumlah_setor'], 10],
            ['kg_10', 'Sepuluh kilo', 'Total setoran 10 kg', $a['total_kg'], 10],
            ['kg_50', 'Lima puluh kilo', 'Total setoran 50 kg', $a['total_kg'], 50],
            ['kg_100', 'Pahlawan seratus kilo', 'Total setoran 100 kg', $a['total_kg'], 100],
            ['donasi_pertama', 'Berbagi', 'Mendonasikan sampah ke bank sampah', $a['jumlah_donasi'], 1],
            ['jemput_5', 'Pelanggan jemput', '5 penjemputan selesai', $a['jemput_selesai'], 5],
        ];

        return array_map(fn (array $l) => [
            'kode' => $l[0],
            'judul' => $l[1],
            'keterangan' => $l[2],
            'tercapai' => $l[3] >= $l[4],
            'progres' => round(min(1, $l[3] / $l[4]), 2),
        ], $daftar);
    }
}
