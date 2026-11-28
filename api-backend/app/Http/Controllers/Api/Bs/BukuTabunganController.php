<?php

namespace App\Http\Controllers\Api\Bs;

use App\Enums\StatusPenarikan;
use App\Enums\TipeSetoran;
use App\Enums\UserRole;
use App\Http\Controllers\Controller;
use App\Models\Nasabah;
use App\Models\Penarikan;
use App\Models\Setoran;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Buku tabungan satu nasabah di bank sampah pengelola: saldo dan mutasi
 * terakhir (setoran, donasi, setoran batal, penarikan). Warga yang bukan
 * nasabah bank ini dijawab 404.
 */
class BukuTabunganController extends Controller
{
    private const BATAS_MUTASI = 100;

    public function __invoke(Request $request, User $warga): JsonResponse
    {
        $nasabah = $warga->hasRole(UserRole::Warga)
            ? Nasabah::milik($request->user())->where('warga_id', $warga->id)->first()
            : null;
        abort_unless($nasabah, 404);

        $bankId = $nasabah->bank_sampah_id;

        $setoran = Setoran::denganBatal()
            ->where('bank_sampah_id', $bankId)
            ->where('warga_id', $warga->id)
            ->latest('id')
            ->limit(self::BATAS_MUTASI)
            ->get()
            ->map(fn (Setoran $s) => [
                'jenis' => $s->tipe === TipeSetoran::Donasi ? 'donasi' : 'setoran',
                'tanggal' => $s->created_at?->toIso8601String(),
                'keterangan' => ($s->tipe === TipeSetoran::Donasi ? 'Donasi ' : 'Setoran ').$this->kg($s->total_kg)
                    .($s->dibatalkan_at ? ' (dibatalkan: '.$s->alasan_batal.')' : ''),
                'jumlah' => $s->tipe === TipeSetoran::Donasi ? 0 : (float) $s->total_nilai,
                'status' => $s->dibatalkan_at ? 'batal' : 'berlaku',
            ]);

        $penarikan = Penarikan::where('bank_sampah_id', $bankId)
            ->where('warga_id', $warga->id)
            ->latest('id')
            ->limit(self::BATAS_MUTASI)
            ->get()
            ->map(fn (Penarikan $p) => [
                'jenis' => 'penarikan',
                'tanggal' => $p->created_at?->toIso8601String(),
                'keterangan' => 'Penarikan saldo',
                'jumlah' => -(float) $p->jumlah,
                'status' => $p->status->value,
            ]);

        return $this->sukses('Buku tabungan berhasil dimuat.', [
            'warga' => ['id' => $warga->id, 'name' => $warga->name, 'phone' => $warga->phone],
            'saldo' => (float) $nasabah->saldo,
            'penarikan_menunggu' => Penarikan::where('bank_sampah_id', $bankId)->where('warga_id', $warga->id)
                ->where('status', StatusPenarikan::Diajukan->value)->exists(),
            'mutasi' => $setoran->merge($penarikan)->sortByDesc('tanggal')->values()->take(self::BATAS_MUTASI),
        ]);
    }

    /** "4 kg", "2,5 kg" */
    private function kg(string|float $berat): string
    {
        return rtrim(rtrim(number_format((float) $berat, 2, ',', '.'), '0'), ',').' kg';
    }
}
