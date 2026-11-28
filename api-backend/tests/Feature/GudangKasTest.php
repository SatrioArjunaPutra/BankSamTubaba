<?php

namespace Tests\Feature;

use App\Models\PenjualanPengepul;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

class GudangKasTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    /**
     * @param  array<int, array{0: string, 1: float}>  $items
     */
    private function setor(int $wargaId, string $tipe, array $items): int
    {
        return $this->postJson('/api/v1/bs/setoran', [
            'warga_id' => $wargaId,
            'tipe' => $tipe,
            'items' => array_map(fn ($i) => ['jenis_sampah_id' => $this->jenis($i[0])->id, 'berat_kg' => $i[1]], $items),
        ])->assertCreated()->json('data.setoran.id');
    }

    public function test_stok_dari_setoran_berlaku_dikurangi_penjualan_dan_terisolasi(): void
    {
        $bank = $this->bank(['Plastik' => 3000, 'Kardus' => 2000]);
        $warga = $this->warga();
        Sanctum::actingAs($this->operator($bank));

        $this->setor($warga->id, 'jual', [['Plastik', 5], ['Kardus', 2.5]]);
        $this->setor($warga->id, 'donasi', [['Plastik', 1.25]]);
        $batal = $this->setor($warga->id, 'jual', [['Plastik', 10]]);
        $this->postJson("/api/v1/bs/setoran/{$batal}/batal", ['alasan' => 'Salah timbang'])->assertOk();
        $this->postJson('/api/v1/bs/penjualan-pengepul', [
            'nama_pengepul' => 'CV Daya Murni', 'jenis_sampah_id' => $this->jenis('Plastik')->id, 'berat_kg' => 4, 'harga_per_kg' => 4000,
        ])->assertCreated();

        $stok = collect($this->getJson('/api/v1/bs/stok')->assertOk()->json('data.jenis'))->keyBy('nama');
        $this->assertSame(6.25, $stok['Plastik']['masuk_kg']);
        $this->assertSame(4, $stok['Plastik']['keluar_kg']);
        $this->assertSame(2.25, $stok['Plastik']['stok_kg']);
        $this->assertSame(2.5, $stok['Kardus']['stok_kg']);

        Sanctum::actingAs($this->operator($this->bank()));
        $this->getJson('/api/v1/bs/stok')->assertOk()->assertJsonCount(0, 'data.jenis');
    }

    public function test_penjualan_melebihi_stok_ditolak(): void
    {
        $bank = $this->bank(['Plastik' => 3000]);
        Sanctum::actingAs($this->operator($bank));
        $this->setor($this->warga()->id, 'jual', [['Plastik', 3]]);

        $this->postJson('/api/v1/bs/penjualan-pengepul', [
            'nama_pengepul' => 'CV Daya Murni', 'jenis_sampah_id' => $this->jenis('Plastik')->id, 'berat_kg' => 3.5, 'harga_per_kg' => 4000,
        ])->assertUnprocessable()->assertJsonPath('errors.berat_kg.0', 'Stok gudang jenis ini tinggal 3 kg.');

        $this->assertSame(0, PenjualanPengepul::count());
    }

    public function test_buku_kas_bulan_ini(): void
    {
        $bank = $this->bank(['Plastik' => 3000]);
        $warga = $this->warga();
        $pengelola = $this->operator($bank);
        Sanctum::actingAs($pengelola);
        $this->setor($warga->id, 'jual', [['Plastik', 10]]);
        $this->postJson('/api/v1/bs/penjualan-pengepul', [
            'nama_pengepul' => 'CV Daya Murni', 'jenis_sampah_id' => $this->jenis('Plastik')->id, 'berat_kg' => 8, 'harga_per_kg' => 4500,
        ])->assertCreated();

        Sanctum::actingAs($warga);
        $tarik = $this->postJson('/api/v1/warga/penarikan', ['password' => 'password', 'bank_sampah_id' => $bank->id, 'jumlah' => 20000])->json('data.id');
        $this->postJson('/api/v1/warga/penarikan', ['password' => 'password', 'bank_sampah_id' => $bank->id, 'jumlah' => 1000]);
        Sanctum::actingAs($pengelola);
        $this->patchJson("/api/v1/bs/penarikan/{$tarik}", ['aksi' => 'setujui'])->assertOk();

        $kas = $this->getJson('/api/v1/bs/kas')->assertOk()->json('data');
        $this->assertSame(36000, $kas['pemasukan']);
        $this->assertSame(20000, $kas['pengeluaran']);
        $this->assertSame(16000, $kas['selisih']);
        $this->assertSame(30000, $kas['nilai_setoran']);
        $this->assertSame(10, $kas['kg_masuk']);
        $this->assertSame(8, $kas['kg_terjual']);
        $this->assertSame(10000, $kas['saldo_nasabah']);
        $this->assertCount(2, $kas['transaksi']);

        $lalu = $this->getJson('/api/v1/bs/kas?bulan='.now('Asia/Jakarta')->subMonthNoOverflow()->format('Y-m'))->assertOk()->json('data');
        $this->assertSame(0, $lalu['pemasukan']);
        $this->getJson('/api/v1/bs/kas?bulan=2026-13')->assertUnprocessable();
    }

    public function test_hanya_pengelola_yang_bisa_melihat_stok_dan_kas(): void
    {
        $bank = $this->bank();
        foreach ([$this->warga(), $this->armada($bank)->driver] as $orang) {
            Sanctum::actingAs($orang);
            $this->getJson('/api/v1/bs/stok')->assertForbidden();
            $this->getJson('/api/v1/bs/kas')->assertForbidden();
        }
    }
}
