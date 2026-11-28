<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

class ProfilBankTabunganTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    public function test_pengelola_mengubah_info_layanan_banknya_saja(): void
    {
        $bank = $this->bank();
        $namaAsli = $bank->nama;
        Sanctum::actingAs($this->operator($bank));

        $this->patchJson('/api/v1/bs/profil-bank', [
            'no_hp_publik' => '081234567890',
            'jam_buka' => 'Senin–Sabtu 08.00–15.00',
            'alamat' => 'Jl. Panaragan 2',
            'nama' => 'Nama Diganti',
            'lat' => 0,
        ])->assertOk()
            ->assertJsonPath('data.no_hp_publik', '081234567890')
            ->assertJsonPath('data.jam_buka', 'Senin–Sabtu 08.00–15.00');

        $bank->refresh();
        $this->assertSame($namaAsli, $bank->nama);
        $this->assertNotEquals(0, $bank->lat);

        $this->patchJson('/api/v1/bs/profil-bank', ['no_hp_publik' => '12345'])
            ->assertUnprocessable()->assertJsonValidationErrors('no_hp_publik');

        // Nomor publik terlihat warga di detail bank
        Sanctum::actingAs($this->warga());
        $this->getJson("/api/v1/bank-sampah/{$bank->id}")->assertOk()->assertJsonPath('data.jam_buka', 'Senin–Sabtu 08.00–15.00');
    }

    public function test_hanya_pengelola_yang_mengubah_profil_bank(): void
    {
        $bank = $this->bank();
        foreach ([$this->warga(), $this->armada($bank)->driver] as $orang) {
            Sanctum::actingAs($orang);
            $this->patchJson('/api/v1/bs/profil-bank', ['jam_buka' => 'x'])->assertForbidden();
        }
    }

    public function test_buku_tabungan_berisi_mutasi_nasabah_bank_ini(): void
    {
        $bank = $this->bank(['Plastik' => 3000]);
        $warga = $this->warga();
        $pengelola = $this->operator($bank);
        Sanctum::actingAs($pengelola);
        $item = fn (float $kg) => [['jenis_sampah_id' => $this->jenis('Plastik')->id, 'berat_kg' => $kg]];
        $this->postJson('/api/v1/bs/setoran', ['warga_id' => $warga->id, 'tipe' => 'jual', 'items' => $item(5)])->assertCreated();
        $this->postJson('/api/v1/bs/setoran', ['warga_id' => $warga->id, 'tipe' => 'donasi', 'items' => $item(2)])->assertCreated();
        $batal = $this->postJson('/api/v1/bs/setoran', ['warga_id' => $warga->id, 'tipe' => 'jual', 'items' => $item(1)])->json('data.setoran.id');
        $this->postJson("/api/v1/bs/setoran/{$batal}/batal", ['alasan' => 'Salah timbang'])->assertOk();
        Sanctum::actingAs($warga);
        $this->postJson('/api/v1/warga/penarikan', ['password' => 'password', 'bank_sampah_id' => $bank->id, 'jumlah' => 4000])->assertCreated();

        Sanctum::actingAs($pengelola);
        $buku = $this->getJson("/api/v1/bs/nasabah/{$warga->id}/buku-tabungan")->assertOk()->json('data');
        $this->assertSame(15000, $buku['saldo']);
        $this->assertTrue($buku['penarikan_menunggu']);
        $jenis = collect($buku['mutasi'])->groupBy('jenis');
        $this->assertCount(2, $jenis['setoran']);
        $this->assertCount(1, $jenis['donasi']);
        $this->assertSame(-4000, $jenis['penarikan'][0]['jumlah']);
        $this->assertSame('diajukan', $jenis['penarikan'][0]['status']);
        $this->assertSame('Setoran 1 kg (dibatalkan: Salah timbang)', collect($jenis['setoran'])->firstWhere('status', 'batal')['keterangan']);
    }

    public function test_buku_tabungan_bukan_nasabah_bank_ini_dijawab_404(): void
    {
        $bankLain = $this->bank(['Plastik' => 3000]);
        $warga = $this->warga();
        $this->beriSaldo($warga, $bankLain, 5000);
        Sanctum::actingAs($this->operator($this->bank()));

        $this->getJson("/api/v1/bs/nasabah/{$warga->id}/buku-tabungan")->assertNotFound();
        $this->getJson("/api/v1/bs/nasabah/{$this->warga()->id}/buku-tabungan")->assertNotFound();
    }
}
