<?php

namespace Tests\Feature;

use App\Enums\StatusArmada;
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

class KendalaJemputTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    private BankSampah $bank;

    private Armada $armada;

    private User $warga;

    private User $pengelola;

    private Penjemputan $jemput;

    protected function setUp(): void
    {
        parent::setUp();
        $this->bank = $this->bank();
        $this->armada = $this->armada($this->bank);
        $this->warga = $this->warga();
        $this->pengelola = $this->operator($this->bank);
        $this->jemput = new Penjemputan([
            'warga_id' => $this->warga->id, 'bank_sampah_id' => $this->bank->id,
            'alamat' => 'Jl. Melati 1', 'lat' => -4.5, 'lng' => 105.1,
        ]);
        $this->jemput->forceFill([
            'status' => StatusPenjemputan::Dijadwalkan, 'armada_id' => $this->armada->id,
            'jadwal_at' => now()->addHour(), 'dijadwalkan_at' => now(),
        ])->save();
    }

    /**
     * @return array<int, string>
     */
    private function kabar(User $user): array
    {
        return Pemberitahuan::where('user_id', $user->id)->orderBy('id')->pluck('jenis')->all();
    }

    public function test_bentor_melaporkan_kendala_dan_tugas_kembali_ke_bank_sampah(): void
    {
        $bentor = $this->armada->driver;
        Sanctum::actingAs($bentor);
        $this->patchJson("/api/v1/bentor/tugas/{$this->jemput->id}/status", ['status' => 'menuju'])->assertOk();
        $this->postJson('/api/v1/bentor/lokasi', ['lat' => -4.49, 'lng' => 105.08])->assertOk();

        $this->postJson("/api/v1/bentor/tugas/{$this->jemput->id}/kendala", ['alasan' => 'warga_tidak_ada', 'catatan' => 'Rumah dikunci'])
            ->assertOk()
            ->assertJsonPath('data.status', 'diajukan')
            ->assertJsonPath('data.armada_id', null)
            ->assertJsonPath('data.kendala.label', 'Warga tidak ada di tempat')
            ->assertJsonPath('data.kendala.catatan', 'Rumah dikunci');

        // Bentor tetap online: posisinya tetap untuk peta armada, tetapi warga tidak lagi melihatnya
        $armada = $this->armada->refresh();
        $this->assertSame(StatusArmada::Siaga, $armada->status);
        $this->assertNotNull($armada->lokasi_at);
        Sanctum::actingAs($this->warga);
        $this->getJson("/api/v1/penjemputan/{$this->jemput->id}/lokasi-bentor")->assertOk()->assertJsonPath('data.dibagikan', false);
        $this->assertContains('jemput_kendala', $this->kabar($this->warga));
        $this->assertSame(['jemput_kendala'], $this->kabar($this->pengelola));

        // Bank sampah bisa langsung menjadwalkan ulang
        Sanctum::actingAs($this->pengelola);
        $this->patchJson("/api/v1/bs/penjemputan/{$this->jemput->id}", [
            'aksi' => 'jadwalkan', 'armada_id' => $this->armada->id, 'jadwal_at' => now()->addDay()->toIso8601String(),
        ])->assertOk()->assertJsonPath('data.status', 'dijadwalkan');
    }

    public function test_kendala_ditolak_setelah_diambil_bentor_lain_atau_tanpa_catatan(): void
    {
        $bentorLain = $this->armada($this->bank)->driver;
        Sanctum::actingAs($bentorLain);
        $this->postJson("/api/v1/bentor/tugas/{$this->jemput->id}/kendala", ['alasan' => 'warga_tidak_ada'])->assertForbidden();

        Sanctum::actingAs($this->armada->driver);
        $this->postJson("/api/v1/bentor/tugas/{$this->jemput->id}/kendala", ['alasan' => 'lainnya'])
            ->assertUnprocessable()->assertJsonValidationErrors('catatan');

        $this->jemput->forceFill(['status' => StatusPenjemputan::Diambil])->save();
        $this->postJson("/api/v1/bentor/tugas/{$this->jemput->id}/kendala", ['alasan' => 'warga_tidak_ada'])
            ->assertUnprocessable()
            ->assertJsonPath('errors.status.0', 'Kendala hanya bisa dilaporkan sebelum sampah diambil.');
    }

    public function test_pengelola_mengganti_bentor_sebelum_berangkat(): void
    {
        $bentorLama = $this->armada->driver;
        $armadaBaru = $this->armada($this->bank);
        Sanctum::actingAs($this->pengelola);

        $this->patchJson("/api/v1/bs/penjemputan/{$this->jemput->id}", [
            'aksi' => 'jadwal_ulang', 'armada_id' => $armadaBaru->id, 'jadwal_at' => now()->addDay()->toIso8601String(),
        ])->assertOk()
            ->assertJsonPath('data.status', 'dijadwalkan')
            ->assertJsonPath('data.armada_id', $armadaBaru->id);

        $this->assertSame(['tugas_dialihkan'], $this->kabar($bentorLama));
        $this->assertSame(['tugas_baru'], $this->kabar($armadaBaru->driver));
        $this->assertSame(['jemput_dijadwalkan'], $this->kabar($this->warga));

        // Setelah bentor berangkat jadwal tidak bisa diubah
        $this->jemput->forceFill(['status' => StatusPenjemputan::Menuju])->save();
        $this->patchJson("/api/v1/bs/penjemputan/{$this->jemput->id}", [
            'aksi' => 'jadwal_ulang', 'armada_id' => $this->armada->id, 'jadwal_at' => now()->addDay()->toIso8601String(),
        ])->assertUnprocessable();
    }

    public function test_pengelola_membatalkan_yang_sudah_dijadwalkan_dengan_alasan(): void
    {
        Sanctum::actingAs($this->operator($this->bank()));
        $this->patchJson("/api/v1/bs/penjemputan/{$this->jemput->id}", ['aksi' => 'batalkan', 'alasan' => 'x'])->assertForbidden();

        Sanctum::actingAs($this->pengelola);
        $this->patchJson("/api/v1/bs/penjemputan/{$this->jemput->id}", ['aksi' => 'batalkan'])
            ->assertUnprocessable()->assertJsonValidationErrors('alasan');
        $this->patchJson("/api/v1/bs/penjemputan/{$this->jemput->id}", ['aksi' => 'batalkan', 'alasan' => 'Armada rusak'])
            ->assertOk()
            ->assertJsonPath('data.status', 'ditolak')
            ->assertJsonPath('data.alasan_tolak', 'Armada rusak');

        $this->assertSame(['jemput_ditolak'], $this->kabar($this->warga));
        $this->assertSame(['tugas_dibatalkan'], $this->kabar($this->armada->driver));
    }
}
