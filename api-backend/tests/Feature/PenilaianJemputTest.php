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

class PenilaianJemputTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    private BankSampah $bank;

    private Armada $armada;

    private User $warga;

    private User $pengelola;

    protected function setUp(): void
    {
        parent::setUp();
        $this->bank = $this->bank();
        $this->armada = $this->armada($this->bank);
        $this->warga = $this->warga();
        $this->pengelola = $this->operator($this->bank);
    }

    private function jemput(StatusPenjemputan $status = StatusPenjemputan::Selesai): Penjemputan
    {
        $jemput = new Penjemputan([
            'warga_id' => $this->warga->id, 'bank_sampah_id' => $this->bank->id,
            'alamat' => 'Jl. Melati 1', 'lat' => -4.5, 'lng' => 105.1,
        ]);
        $jemput->forceFill([
            'status' => $status, 'armada_id' => $this->armada->id,
            'selesai_at' => $status === StatusPenjemputan::Selesai ? now() : null,
        ])->save();

        return $jemput;
    }

    /**
     * @return list<string>
     */
    private function kabar(User $user): array
    {
        return Pemberitahuan::where('user_id', $user->id)->pluck('jenis')->all();
    }

    public function test_warga_menilai_jemputan_selesai_sekali_dan_bentor_dikabari(): void
    {
        $jemput = $this->jemput();
        Sanctum::actingAs($this->warga);

        $this->postJson("/api/v1/warga/penjemputan/{$jemput->id}/nilai", ['rating' => 5, 'ulasan' => 'Ramah dan cepat'])
            ->assertOk()
            ->assertJsonPath('data.penilaian.rating', 5)
            ->assertJsonPath('data.penilaian.ulasan', 'Ramah dan cepat');

        $this->assertSame(['jemput_dinilai'], $this->kabar($this->armada->driver));
        $this->assertSame([], $this->kabar($this->pengelola));

        $this->postJson("/api/v1/warga/penjemputan/{$jemput->id}/nilai", ['rating' => 1])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('rating');
        $this->assertSame(5, $jemput->refresh()->rating);
    }

    public function test_nilai_rendah_juga_dikabarkan_ke_pengelola(): void
    {
        $jemput = $this->jemput();
        Sanctum::actingAs($this->warga);

        $this->postJson("/api/v1/warga/penjemputan/{$jemput->id}/nilai", ['rating' => 2])->assertOk();

        $this->assertSame(['jemput_dinilai'], $this->kabar($this->pengelola));
    }

    public function test_penilaian_ditolak_untuk_jemputan_belum_selesai_milik_orang_lain_atau_peran_lain(): void
    {
        $berjalan = $this->jemput(StatusPenjemputan::Menuju);
        $selesai = $this->jemput();

        Sanctum::actingAs($this->warga);
        $this->postJson("/api/v1/warga/penjemputan/{$berjalan->id}/nilai", ['rating' => 4])->assertUnprocessable();
        $this->postJson("/api/v1/warga/penjemputan/{$selesai->id}/nilai", ['rating' => 6])->assertJsonValidationErrors('rating');

        Sanctum::actingAs($this->warga());
        $this->postJson("/api/v1/warga/penjemputan/{$selesai->id}/nilai", ['rating' => 4])->assertForbidden();

        Sanctum::actingAs($this->armada->driver);
        $this->postJson("/api/v1/warga/penjemputan/{$selesai->id}/nilai", ['rating' => 5])->assertForbidden();

        $this->assertNull($selesai->refresh()->dinilai_at);
    }

    public function test_rata_rata_nilai_masuk_kinerja_dlh_dan_rekap_bentor(): void
    {
        Sanctum::actingAs($this->warga);
        foreach ([5, 4, 2] as $nilai) {
            $this->postJson("/api/v1/warga/penjemputan/{$this->jemput()->id}/nilai", ['rating' => $nilai])->assertOk();
        }
        $this->jemput(); // selesai tanpa nilai tidak ikut dirata-rata

        Sanctum::actingAs(User::factory()->dlh()->create());
        $baris = collect($this->getJson('/api/v1/dlh/kinerja')->assertOk()->json('data.daftar'))
            ->firstWhere('bank_sampah.id', $this->bank->id);
        $this->assertSame(3.7, $baris['rata2_rating']);
        $this->assertSame(3, $baris['jumlah_rating']);

        Sanctum::actingAs($this->armada->driver);
        $this->getJson('/api/v1/bentor/rekap')
            ->assertOk()
            ->assertJsonPath('data.bulan_ini.rata2_rating', 3.7)
            ->assertJsonPath('data.bulan_ini.jumlah_rating', 3);
    }
}
