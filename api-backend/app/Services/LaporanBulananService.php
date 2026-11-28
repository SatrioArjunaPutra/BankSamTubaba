<?php

namespace App\Services;

use App\Enums\StatusPenarikan;
use App\Enums\StatusPenjemputan;
use App\Enums\TipeSetoran;
use App\Models\BankSampah;
use App\Models\JenisSampah;
use App\Models\Nasabah;
use App\Models\Penarikan;
use App\Models\Penjemputan;
use App\Models\PenjualanPengepul;
use App\Models\Setoran;
use App\Support\Uang;
use Carbon\CarbonImmutable;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * Laporan bulanan satu bank sampah (bulan WIB) untuk dibaca di aplikasi dan
 * diunduh sebagai CSV. Setoran yang dibatalkan tidak dihitung. Berat dan uang
 * dijumlah dalam sen agar tidak ada selisih pembulatan.
 */
class LaporanBulananService
{
    /**
     * @return array{
     *     bank: array{id: int, kode: string, nama: string},
     *     bulan: string,
     *     periode: string,
     *     ringkasan: array<string, int|float>,
     *     per_jenis: list<array{nama: string, jual_kg: float, donasi_kg: float, nilai_beli: float, keluar_kg: float, nilai_jual: float}>,
     *     per_nasabah: list<array{nama: string, jumlah_setor: int, total_kg: float, total_nilai: float, foto_url: string|null}>
     * }
     */
    public function isi(BankSampah $bank, string $bulan): array
    {
        $awal = CarbonImmutable::createFromFormat('Y-m-d H:i:s', "{$bulan}-01 00:00:00", 'Asia/Jakarta');
        $akhir = $awal->endOfMonth();
        $rentangUtc = [$awal->utc(), $akhir->utc()];

        $setoran = Setoran::with('warga:id,name,foto_path')
            ->where('bank_sampah_id', $bank->id)
            ->whereBetween('created_at', $rentangUtc)
            ->get(['id', 'warga_id', 'tipe', 'total_kg', 'total_nilai']);
        [$jual, $donasi] = $setoran->partition(fn (Setoran $s) => $s->tipe === TipeSetoran::Jual);

        $penarikan = Penarikan::where('bank_sampah_id', $bank->id)
            ->where('status', StatusPenarikan::Disetujui->value)
            ->whereBetween('updated_at', $rentangUtc)
            ->get(['jumlah']);
        $pengepul = PenjualanPengepul::where('bank_sampah_id', $bank->id)
            ->whereBetween('tanggal', [$awal->toDateString(), $akhir->toDateString()])
            ->get(['jenis_sampah_id', 'berat_kg', 'total']);

        $sen = fn ($daftar, string $kolom) => $daftar->sum(fn ($baris) => Uang::keSen($baris->{$kolom}));

        $ringkasan = [
            'setoran_jual' => $jual->count(),
            'setoran_jual_kg' => $sen($jual, 'total_kg') / 100,
            'nilai_setoran_jual' => $sen($jual, 'total_nilai') / 100,
            'donasi' => $donasi->count(),
            'donasi_kg' => $sen($donasi, 'total_kg') / 100,
            'nasabah_aktif' => $setoran->pluck('warga_id')->unique()->count(),
            'jemput_selesai' => Penjemputan::where('bank_sampah_id', $bank->id)
                ->where('status', StatusPenjemputan::Selesai->value)
                ->whereBetween('selesai_at', $rentangUtc)
                ->count(),
            'penarikan' => $penarikan->count(),
            'nilai_penarikan' => $sen($penarikan, 'jumlah') / 100,
            'pengepul_kg' => $sen($pengepul, 'berat_kg') / 100,
            'nilai_pengepul' => $sen($pengepul, 'total') / 100,
            'saldo_nasabah' => Nasabah::where('bank_sampah_id', $bank->id)->get(['saldo'])->sum(fn ($n) => Uang::keSen($n->saldo)) / 100,
        ];

        return [
            'bank' => ['id' => $bank->id, 'kode' => $bank->kode, 'nama' => $bank->nama],
            'bulan' => $bulan,
            'periode' => $awal->locale('id')->translatedFormat('F Y'),
            'ringkasan' => $ringkasan,
            'per_jenis' => $this->perJenis($setoran->pluck('id')->all(), $pengepul),
            'per_nasabah' => $setoran->groupBy('warga_id')->map(fn ($milik) => [
                'nama' => (string) ($milik->first()->warga?->name ?? 'Warga'),
                'jumlah_setor' => $milik->count(),
                'total_kg' => $sen($milik, 'total_kg') / 100,
                'total_nilai' => $sen($milik, 'total_nilai') / 100,
                // Hanya untuk tampilan di aplikasi; tidak ikut ke berkas unduhan
                'foto_url' => $milik->first()->warga?->fotoUrl(),
            ])->sortByDesc('total_kg')->values()->all(),
        ];
    }

    /**
     * @param  list<int>  $setoranIds
     * @param  Collection<int, PenjualanPengepul>  $pengepul
     * @return list<array{nama: string, jual_kg: float, donasi_kg: float, nilai_beli: float, keluar_kg: float, nilai_jual: float}>
     */
    private function perJenis(array $setoranIds, $pengepul): array
    {
        $masuk = DB::table('setoran_items')
            ->join('setoran', 'setoran.id', '=', 'setoran_items.setoran_id')
            ->whereIn('setoran.id', $setoranIds)
            ->groupBy('setoran_items.jenis_sampah_id', 'setoran.tipe')
            ->selectRaw('setoran_items.jenis_sampah_id as id, setoran.tipe as tipe, sum(setoran_items.berat_kg) as kg, sum(setoran_items.subtotal) as nilai')
            ->get();
        $keluar = $pengepul->groupBy('jenis_sampah_id');

        $ids = $masuk->pluck('id')->merge($keluar->keys())->map(fn ($id) => (int) $id)->unique();
        $nama = JenisSampah::whereIn('id', $ids)->pluck('nama', 'id');

        return $ids->map(function (int $id) use ($masuk, $keluar, $nama) {
            $milik = $masuk->where('id', $id);
            $jual = $milik->firstWhere('tipe', TipeSetoran::Jual->value);
            $donasi = $milik->firstWhere('tipe', TipeSetoran::Donasi->value);
            $terjual = $keluar->get($id, collect());

            return [
                'nama' => (string) ($nama[$id] ?? 'Jenis sampah'),
                'jual_kg' => Uang::keSen($jual->kg ?? 0) / 100,
                'donasi_kg' => Uang::keSen($donasi->kg ?? 0) / 100,
                'nilai_beli' => Uang::keSen($jual->nilai ?? 0) / 100,
                'keluar_kg' => $terjual->sum(fn ($p) => Uang::keSen($p->berat_kg)) / 100,
                'nilai_jual' => $terjual->sum(fn ($p) => Uang::keSen($p->total)) / 100,
            ];
        })->sortBy('nama')->values()->all();
    }

    /**
     * CSV untuk Excel: UTF-8 dengan BOM, dipisah koma. Teks yang diawali
     * = + - @ dinetralkan agar tidak dijalankan sebagai rumus.
     *
     * @param  array<string, mixed>  $isi  hasil isi()
     */
    public function csv(array $isi): string
    {
        $r = $isi['ringkasan'];
        $baris = [
            ['LAPORAN BULANAN BANK SAMPAH'],
            ['Bank sampah', "{$isi['bank']['nama']} ({$isi['bank']['kode']})"],
            ['Periode', $isi['periode']],
            ['Dibuat', now('Asia/Jakarta')->format('d-m-Y H:i').' WIB'],
            [],
            ['RINGKASAN'],
            ['Uraian', 'Nilai'],
            ['Setoran jual (transaksi)', $r['setoran_jual']],
            ['Setoran jual (kg)', $r['setoran_jual_kg']],
            ['Nilai setoran jual (Rp)', $r['nilai_setoran_jual']],
            ['Donasi sampah (transaksi)', $r['donasi']],
            ['Donasi sampah (kg)', $r['donasi_kg']],
            ['Nasabah aktif', $r['nasabah_aktif']],
            ['Penjemputan selesai', $r['jemput_selesai']],
            ['Penarikan disetujui (transaksi)', $r['penarikan']],
            ['Penarikan disetujui (Rp)', $r['nilai_penarikan']],
            ['Dijual ke pengepul (kg)', $r['pengepul_kg']],
            ['Dijual ke pengepul (Rp)', $r['nilai_pengepul']],
            ['Total saldo nasabah saat diunduh (Rp)', $r['saldo_nasabah']],
            [],
            ['PER JENIS SAMPAH'],
            ['Jenis sampah', 'Masuk jual (kg)', 'Masuk donasi (kg)', 'Nilai beli (Rp)', 'Dijual ke pengepul (kg)', 'Nilai jual (Rp)'],
            ...array_map(fn ($j) => array_values($j), $isi['per_jenis']),
            [],
            ['PER NASABAH'],
            ['Nama', 'Jumlah setor', 'Total (kg)', 'Nilai (Rp)'],
            ...array_map(fn ($n) => [$n['nama'], $n['jumlah_setor'], $n['total_kg'], $n['total_nilai']], $isi['per_nasabah']),
        ];

        $sel = function (mixed $nilai): string {
            if (is_int($nilai) || is_float($nilai)) {
                return (string) $nilai;
            }
            $teks = (string) $nilai;
            if (preg_match('/^[=+\-@\t\r]/', $teks)) {
                $teks = "'".$teks;
            }

            return '"'.str_replace('"', '""', $teks).'"';
        };

        return "\u{FEFF}".implode("\r\n", array_map(fn ($b) => implode(',', array_map($sel, $b)), $baris))."\r\n";
    }
}
