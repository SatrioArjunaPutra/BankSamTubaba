<?php

namespace Tests\Feature;

use App\Enums\StatusPenjemputan;
use App\Models\Armada;
use App\Models\BankSampah;
use App\Models\Pemberitahuan;
use App\Models\Penjemputan;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

/**
 * Bentor menandai sudah sampai di lokasi warga, seperti "driver sudah tiba":
 * warga dikabari, waktunya terlihat di pelacak, dan kosong lagi saat kendala.
 */
class SampaiLokasiBentorTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    private BankSampah $bank;

    private Armada $armada;

    private User $warga;

    protected function setUp(): void
    {
        parent::setUp();
        $this->bank = $this->bank(['Plastik' => 3000]);
        $this->armada = $this->armada($this->bank);
        $this->warga = User::factory()->warga()->create(['name' => 'Siti Aminah']);
    }

    private function tugas(StatusPenjemputan $status = StatusPenjemputan::Menuju): Penjemputan
    {
        $jemput = new Penjemputan(['bank_sampah_id' => $this->bank->id, 'warga_id' => $this->warga->id,
            'alamat' => 'Jl. Melati 1', 'lat' => -4.58, 'lng' => 105.13]);
        $jemput->forceFill(['armada_id' => $this->armada->id, 'status' => $status])->save();

        return $jemput;
    }

    public function test_bentor_menandai_sampai_sekali_lalu_warga_dan_pengelola_melihatnya(): void
    {
        $tugas = $this->tugas();
        Sanctum::actingAs($this->armada->driver);

        $pertama = $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/sampai")->assertOk()
            ->assertJsonPath('data.status', 'menuju')
            ->json('data.sampai_at');
        $this->assertNotNull($pertama);

        // Mengulang tidak mengubah waktu sampai dan tidak mengirim kabar dua kali
        $this->travel(3)->minutes();
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/sampai")->assertOk()->assertJsonPath('data.sampai_at', $pertama);
        $this->assertSame(1, Pemberitahuan::where('user_id', $this->warga->id)->where('jenis', 'jemput_sampai')->count());

        Sanctum::actingAs($this->warga);
        $this->getJson('/api/v1/warga/penjemputan')->assertJsonPath('data.0.sampai_at', $pertama);
        $this->getJson("/api/v1/penjemputan/{$tugas->id}/lokasi-bentor")->assertOk()->assertJsonPath('data.sampai_at', $pertama);

        Sanctum::actingAs($this->operator($this->bank));
        $this->getJson('/api/v1/bs/penjemputan?status=menuju')->assertJsonPath('data.0.sampai_at', $pertama);
    }

    public function test_sampai_hanya_bisa_saat_menuju(): void
    {
        Sanctum::actingAs($this->armada->driver);

        foreach ([StatusPenjemputan::Dijadwalkan, StatusPenjemputan::Diambil] as $status) {
            $tugas = $this->tugas($status);
            $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/sampai")->assertUnprocessable()->assertJsonValidationErrors('status');
            $this->assertNull($tugas->refresh()->sampai_at);
        }
    }

    public function test_bentor_lain_bank_lain_dan_warga_tidak_bisa_menandai_sampai(): void
    {
        $tugas = $this->tugas();

        Sanctum::actingAs($this->armada($this->bank)->driver);
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/sampai")->assertForbidden();

        Sanctum::actingAs($this->armada($this->bank())->driver);
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/sampai")->assertForbidden();

        Sanctum::actingAs($this->warga);
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/sampai")->assertForbidden();

        $this->assertNull($tugas->refresh()->sampai_at);
        $this->assertSame(0, Pemberitahuan::where('jenis', 'jemput_sampai')->count());
    }

    public function test_kendala_setelah_sampai_mengosongkan_waktu_sampai(): void
    {
        $tugas = $this->tugas();
        Sanctum::actingAs($this->armada->driver);

        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/sampai")->assertOk();
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/kendala", ['alasan' => 'warga_tidak_ada'])->assertOk()
            ->assertJsonPath('data.sampai_at', null);
        $this->assertNull($tugas->refresh()->sampai_at);
    }
}
