<?php

namespace App\Services;

use App\Enums\StatusPenarikan;
use App\Enums\TipeSetoran;
use App\Models\JenisSampah;
use App\Models\Nasabah;
use App\Models\Penarikan;
use App\Models\PenjualanPengepul;
use App\Models\Setoran;
use App\Support\Uang;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

/**
 * Stok gudang dan buku kas satu bank sampah. Berat dan uang dihitung dalam
 * sen (×100) agar tidak ada selisih pembulatan desimal.
 */
class GudangService
{
    /**
     * Stok per jenis sampah: masuk dari setoran yang berlaku (jual maupun donasi),
     * keluar dari penjualan ke pengepul.
     *
     * @return array<int, array{jenis_sampah_id: int, nama: string, masuk_kg: float, keluar_kg: float, stok_kg: float}>
     */
    public function stok(int $bankId): array
    {
        $masuk = DB::table('setoran_items')
            ->join('setoran', 'setoran.id', '=', 'setoran_items.setoran_id')
            ->where('setoran.bank_sampah_id', $bankId)
            ->whereNull('setoran.dibatalkan_at')
            ->groupBy('setoran_items.jenis_sampah_id')
            ->selectRaw('setoran_items.jenis_sampah_id as id, sum(setoran_items.berat_kg) as kg')
            ->pluck('kg', 'id');

        $keluar = PenjualanPengepul::where('bank_sampah_id', $bankId)
            ->groupBy('jenis_sampah_id')
            ->selectRaw('jenis_sampah_id as id, sum(berat_kg) as kg')
            ->pluck('kg', 'id');

        $ids = $masuk->keys()->merge($keluar->keys())->unique();
        $nama = JenisSampah::whereIn('id', $ids)->pluck('nama', 'id');

        return $ids->map(function ($id) use ($masuk, $keluar, $nama) {
            $masukSen = Uang::keSen($masuk[$id] ?? 0);
            $keluarSen = Uang::keSen($keluar[$id] ?? 0);

            return [
                'jenis_sampah_id' => (int) $id,
                'nama' => (string) ($nama[$id] ?? 'Jenis sampah'),
                'masuk_kg' => $masukSen / 100,
                'keluar_kg' => $keluarSen / 100,
                'stok_kg' => ($masukSen - $keluarSen) / 100,
            ];
        })->sortBy('nama')->values()->all();
    }

    /** Stok satu jenis dalam sen kg, untuk memeriksa penjualan ke pengepul. */
    public function stokSen(int $bankId, int $jenisSampahId): int
    {
        foreach ($this->stok($bankId) as $baris) {
            if ($baris['jenis_sampah_id'] === $jenisSampahId) {
                return Uang::keSen($baris['stok_kg']);
            }
        }

        return 0;
    }

    /**
     * Buku kas satu bulan (WIB): uang masuk dari pengepul, uang keluar ke warga
     * lewat penarikan yang disetujui, serta kewajiban saldo nasabah saat ini.
     *
     * @return array<string, mixed>
     */
    public function kas(int $bankId, string $bulan): array
    {
        $awal = CarbonImmutable::createFromFormat('Y-m-d H:i:s', "{$bulan}-01 00:00:00", 'Asia/Jakarta');
        $akhir = $awal->endOfMonth();
        [$awalUtc, $akhirUtc] = [$awal->utc(), $akhir->utc()];

        $penjualan = PenjualanPengepul::with('jenisSampah:id,nama')
            ->where('bank_sampah_id', $bankId)
            ->whereBetween('tanggal', [$awal->toDateString(), $akhir->toDateString()])
            ->get();
        // Status penarikan hanya berubah sekali, jadi updated_at adalah waktu disetujui
        $penarikan = Penarikan::with('warga:id,name')
            ->where('bank_sampah_id', $bankId)
            ->where('status', StatusPenarikan::Disetujui->value)
            ->whereBetween('updated_at', [$awalUtc, $akhirUtc])
            ->get();
        $setoran = Setoran::where('bank_sampah_id', $bankId)->whereBetween('created_at', [$awalUtc, $akhirUtc]);

        $masukSen = $penjualan->sum(fn ($p) => Uang::keSen($p->total));
        $keluarSen = $penarikan->sum(fn ($p) => Uang::keSen($p->jumlah));

        $transaksi = $penjualan->map(fn ($p) => [
            'jenis' => 'pemasukan',
            'tanggal' => $p->tanggal->toDateString(),
            'keterangan' => "Jual {$this->kg($p->berat_kg)} {$p->jenisSampah?->nama} ke {$p->nama_pengepul}",
            'jumlah' => (float) $p->total,
        ])->merge($penarikan->map(fn ($p) => [
            'jenis' => 'pengeluaran',
            'tanggal' => $p->updated_at->timezone('Asia/Jakarta')->toDateString(),
            'keterangan' => 'Penarikan saldo '.($p->warga?->name ?? 'warga'),
            'jumlah' => (float) $p->jumlah,
        ]))->sortByDesc('tanggal')->values()->take(100);

        return [
            'bulan' => $awal->format('Y-m'),
            'pemasukan' => $masukSen / 100,
            'pengeluaran' => $keluarSen / 100,
            'selisih' => ($masukSen - $keluarSen) / 100,
            'nilai_setoran' => Uang::keSen((clone $setoran)->where('tipe', TipeSetoran::Jual->value)->sum('total_nilai')) / 100,
            'kg_masuk' => Uang::keSen((clone $setoran)->sum('total_kg')) / 100,
            'kg_terjual' => Uang::keSen($penjualan->sum('berat_kg')) / 100,
            'saldo_nasabah' => Uang::keSen(Nasabah::where('bank_sampah_id', $bankId)->sum('saldo')) / 100,
            'transaksi' => $transaksi,
        ];
    }

    /** "4 kg", "2,5 kg" */
    private function kg(string|float $berat): string
    {
        return rtrim(rtrim(number_format((float) $berat, 2, ',', '.'), '0'), ',').' kg';
    }
}
