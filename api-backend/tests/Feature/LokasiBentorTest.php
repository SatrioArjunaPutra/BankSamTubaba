<?php

namespace Tests\Feature;

use App\Enums\StatusPenjemputan;
use App\Models\Armada;
use App\Models\BankSampah;
use App\Models\Penjemputan;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Testing\TestResponse;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

class LokasiBentorTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    private BankSampah $bank;

    private Armada $armada;

    private User $warga;

    private Penjemputan $jemput;

    protected function setUp(): void
    {
        parent::setUp();
        $this->bank = $this->bank();
        $this->armada = $this->armada($this->bank);
        $this->warga = $this->warga();
        $this->jemput = new Penjemputan([
            'warga_id' => $this->warga->id, 'bank_sampah_id' => $this->bank->id,
            'alamat' => 'Jl. Melati 1', 'lat' => -4.5, 'lng' => 105.1,
        ]);
        $this->jemput->forceFill(['status' => StatusPenjemputan::Dijadwalkan, 'armada_id' => $this->armada->id])->save();
    }

    private function lihat(): TestResponse
    {
        return $this->getJson("/api/v1/penjemputan/{$this->jemput->id}/lokasi-bentor");
    }

    public function test_lokasi_dibagikan_selama_online_tetapi_warga_hanya_melihatnya_saat_menuju(): void
    {
        $bentor = $this->armada->driver;
        Sanctum::actingAs($bentor);
        // Siaga tanpa tugas berjalan: posisi diterima untuk peta armada bank sampah
        $this->postJson('/api/v1/bentor/lokasi', ['lat' => -4.48, 'lng' => 105.07])->assertOk();
        $this->assertNotNull($this->armada->refresh()->lokasi_at);

        Sanctum::actingAs($this->warga);
        $this->lihat()->assertOk()->assertJsonPath('data.dibagikan', false);

        Sanctum::actingAs($bentor);
        $this->patchJson("/api/v1/bentor/tugas/{$this->jemput->id}/status", ['status' => 'menuju'])->assertOk();
        $this->postJson('/api/v1/bentor/lokasi', ['lat' => -4.49, 'lng' => 105.08])->assertOk();

        Sanctum::actingAs($this->warga);
        $this->lihat()->assertOk()
            ->assertJsonPath('data.dibagikan', true)
            ->assertJsonPath('data.lat', -4.49)
            ->assertJsonPath('data.lng', 105.08)
            ->assertJsonPath('data.basi', false)
            ->assertJsonPath('data.tujuan.lat', -4.5)
            ->assertJsonPath('data.bentor', $bentor->name);
    }

    public function test_setelah_sampah_diambil_warga_tidak_lagi_melihat_lokasi(): void
    {
        $bentor = $this->armada->driver;
        Sanctum::actingAs($bentor);
        $this->patchJson("/api/v1/bentor/tugas/{$this->jemput->id}/status", ['status' => 'menuju'])->assertOk();
        $this->postJson('/api/v1/bentor/lokasi', ['lat' => -4.49, 'lng' => 105.08])->assertOk();
        $this->patchJson("/api/v1/bentor/tugas/{$this->jemput->id}/status", ['status' => 'diambil'])->assertOk();

        Sanctum::actingAs($this->warga);
        $this->lihat()->assertOk()->assertJsonPath('data.dibagikan', false);
    }

    public function test_istirahat_menghentikan_dan_menolak_berbagi_lokasi(): void
    {
        $bentor = $this->armada->driver;
        Sanctum::actingAs($bentor);
        $this->postJson('/api/v1/bentor/lokasi', ['lat' => -4.48, 'lng' => 105.07])->assertOk();

        $this->patchJson('/api/v1/bentor/armada/status', ['status' => 'nonaktif'])->assertOk();
        $this->assertNull($this->armada->refresh()->lokasi_at);

        $this->postJson('/api/v1/bentor/lokasi', ['lat' => -4.48, 'lng' => 105.07])
            ->assertUnprocessable()
            ->assertJsonPath('pesan', 'Lokasi tidak dibagikan saat istirahat.');
        $this->assertNull($this->armada->refresh()->lokasi_at);
    }

    public function test_pengelola_melihat_posisi_armada_banknya_sendiri_di_daftar_armada(): void
    {
        $this->armada->forceFill(['lat_terakhir' => -4.49, 'lng_terakhir' => 105.08, 'lokasi_at' => now()->subMinutes(6)])->save();

        Sanctum::actingAs($this->operator($this->bank));
        $this->getJson('/api/v1/bs/armada')->assertOk()
            ->assertJsonPath('data.armada.0.lokasi.lat', -4.49)
            ->assertJsonPath('data.armada.0.lokasi.basi', true)
            ->assertJsonPath('data.armada.0.hari_ini.jemput_selesai', 0);

        // Pengelola bank lain tidak melihat armada ini sama sekali
        Sanctum::actingAs($this->operator($this->bank()));
        $this->getJson('/api/v1/bs/armada')->assertOk()->assertJsonCount(0, 'data.armada');
    }

    public function test_hanya_warga_pemilik_dan_pengelola_bank_itu_yang_bisa_melihat(): void
    {
        $this->jemput->forceFill(['status' => StatusPenjemputan::Menuju])->save();
        $this->armada->forceFill(['lat_terakhir' => -4.49, 'lng_terakhir' => 105.08, 'lokasi_at' => now()])->save();

        foreach ([$this->warga(), $this->operator($this->bank()), $this->armada($this->bank)->driver] as $orang) {
            Sanctum::actingAs($orang);
            $this->lihat()->assertNotFound();
        }

        Sanctum::actingAs($this->operator($this->bank));
        $this->lihat()->assertOk()->assertJsonPath('data.dibagikan', true);
    }

    public function test_posisi_lama_ditandai_basi(): void
    {
        $this->jemput->forceFill(['status' => StatusPenjemputan::Menuju])->save();
        $this->armada->forceFill(['lat_terakhir' => -4.49, 'lng_terakhir' => 105.08, 'lokasi_at' => now()->subMinutes(6)])->save();
        Sanctum::actingAs($this->warga);

        $this->lihat()->assertOk()->assertJsonPath('data.basi', true);
    }

    public function test_koordinat_tidak_sah_ditolak_dan_warga_tidak_bisa_mengirim_lokasi(): void
    {
        $this->jemput->forceFill(['status' => StatusPenjemputan::Menuju])->save();
        Sanctum::actingAs($this->armada->driver);
        $this->postJson('/api/v1/bentor/lokasi', ['lat' => 95, 'lng' => 105.08])->assertUnprocessable()->assertJsonValidationErrors('lat');

        Sanctum::actingAs($this->warga);
        $this->postJson('/api/v1/bentor/lokasi', ['lat' => -4.49, 'lng' => 105.08])->assertForbidden();
    }
}
