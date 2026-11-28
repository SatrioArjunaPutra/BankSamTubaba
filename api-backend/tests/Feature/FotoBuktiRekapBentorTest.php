<?php

namespace Tests\Feature;

use App\Enums\StatusArmada;
use App\Enums\StatusPenjemputan;
use App\Models\Armada;
use App\Models\BankSampah;
use App\Models\Penjemputan;
use App\Models\Setoran;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Testing\TestResponse;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

class FotoBuktiRekapBentorTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Storage::fake('public');
    }

    private function tugas(BankSampah $bank, User $warga, Armada $armada, StatusPenjemputan $status): Penjemputan
    {
        $jemput = new Penjemputan(['bank_sampah_id' => $bank->id, 'warga_id' => $warga->id,
            'alamat' => 'Alamat uji', 'lat' => -4.58, 'lng' => 105.13]);
        $jemput->forceFill(['armada_id' => $armada->id, 'status' => $status])->save();

        return $jemput;
    }

    /**
     * @param  array<string, mixed>  $isian
     */
    private function kirimStatus(Penjemputan $tugas, array $isian): TestResponse
    {
        return $this->post("/api/v1/bentor/tugas/{$tugas->id}/status", ['_method' => 'PATCH', ...$isian], ['Accept' => 'application/json']);
    }

    /** Bentor menimbang tugasnya sehingga selesai, lalu mengembalikan id setorannya. */
    private function selesaikan(Penjemputan $tugas, float $kg): int
    {
        return $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/setoran", [
            'tipe' => 'jual', 'items' => [['jenis_sampah_id' => $this->jenis('Plastik')->id, 'berat_kg' => $kg]],
        ])->assertCreated()->json('data.setoran.id');
    }

    public function test_bentor_mengunggah_foto_bukti_saat_sampah_diambil_dan_pengelola_melihatnya(): void
    {
        $bank = $this->bank();
        $armada = $this->armada($bank, StatusArmada::Bertugas);
        $tugas = $this->tugas($bank, $this->warga(), $armada, StatusPenjemputan::Menuju);
        Sanctum::actingAs($armada->driver);

        $this->kirimStatus($tugas, ['status' => 'diambil', 'foto_bukti' => UploadedFile::fake()->image('bukti.jpg', 60, 40)])
            ->assertOk()
            ->assertJsonPath('data.status', 'diambil');

        $path = $tugas->refresh()->foto_bukti_path;
        $this->assertStringStartsWith('bukti-jemput/', $path);
        Storage::disk('public')->assertExists($path);

        Sanctum::actingAs($this->operator($bank));
        $this->getJson('/api/v1/bs/penjemputan?status=diambil')
            ->assertOk()
            ->assertJsonPath('data.0.foto_bukti_url', Storage::disk('public')->url($path));
    }

    public function test_foto_bukti_ditolak_untuk_status_menuju_dan_tugas_bank_lain(): void
    {
        $bank = $this->bank();
        $armada = $this->armada($bank);
        $tugas = $this->tugas($bank, $this->warga(), $armada, StatusPenjemputan::Dijadwalkan);

        Sanctum::actingAs($armada->driver);
        $this->kirimStatus($tugas, ['status' => 'menuju', 'foto_bukti' => UploadedFile::fake()->image('bukti.jpg', 60, 40)])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('foto_bukti');

        // Bentor bank lain tidak bisa menandai atau menempelkan foto ke tugas ini
        $tugas->forceFill(['status' => StatusPenjemputan::Menuju])->save();
        Sanctum::actingAs($this->armada($this->bank())->driver);
        $status = $this->kirimStatus($tugas, ['status' => 'diambil', 'foto_bukti' => UploadedFile::fake()->image('bukti.jpg', 60, 40)])->status();

        $this->assertContains($status, [403, 404]);
        $this->assertNull($tugas->refresh()->foto_bukti_path);
        $this->assertSame([], Storage::disk('public')->allFiles());
    }

    public function test_rekap_bentor_hanya_menghitung_jemputan_selesai_miliknya_tanpa_setoran_batal(): void
    {
        $bank = $this->bank(['Plastik' => 2000]);
        $warga = $this->warga();
        $armada = $this->armada($bank, StatusArmada::Bertugas);
        $armadaLain = $this->armada($bank, StatusArmada::Bertugas);
        Sanctum::actingAs($armada->driver);

        $this->travelTo(CarbonImmutable::parse('2026-10-30 10:00', 'Asia/Jakarta'));
        $this->selesaikan($this->tugas($bank, $warga, $armada, StatusPenjemputan::Diambil), 3);

        $this->travelTo(CarbonImmutable::parse('2026-11-05 10:00', 'Asia/Jakarta'));
        $this->selesaikan($this->tugas($bank, $warga, $armada, StatusPenjemputan::Diambil), 2);

        $this->travelTo(CarbonImmutable::parse('2026-11-18 08:00', 'Asia/Jakarta'));
        $this->selesaikan($this->tugas($bank, $warga, $armada, StatusPenjemputan::Diambil), 1.5);
        $batal = $this->selesaikan($this->tugas($bank, $warga, $armada, StatusPenjemputan::Diambil), 4);
        Setoran::whereKey($batal)->update(['dibatalkan_at' => now(), 'alasan_batal' => 'Salah timbang']);

        Sanctum::actingAs($armadaLain->driver);
        $this->selesaikan($this->tugas($bank, $warga, $armadaLain, StatusPenjemputan::Diambil), 10);

        $this->travelTo(CarbonImmutable::parse('2026-11-18 20:00', 'Asia/Jakarta'));
        Sanctum::actingAs($armada->driver);
        $this->getJson('/api/v1/bentor/rekap')
            ->assertOk()
            ->assertJsonPath('data.hari_ini.jemput_selesai', 2)
            ->assertJsonPath('data.hari_ini.total_kg', 1.5)
            ->assertJsonPath('data.bulan_ini.jemput_selesai', 3)
            ->assertJsonPath('data.bulan_ini.total_kg', 3.5);
    }

    public function test_rekap_bentor_ditolak_untuk_peran_lain(): void
    {
        Sanctum::actingAs($this->warga());
        $this->getJson('/api/v1/bentor/rekap')->assertForbidden();

        Sanctum::actingAs($this->operator($this->bank()));
        $this->getJson('/api/v1/bentor/rekap')->assertForbidden();
    }
}
