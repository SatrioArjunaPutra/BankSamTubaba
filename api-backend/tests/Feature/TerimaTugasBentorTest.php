<?php

namespace Tests\Feature;

use App\Enums\StatusPenjemputan;
use App\Models\Armada;
use App\Models\BankSampah;
use App\Models\Pemberitahuan;
use App\Models\Penjemputan;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

/**
 * Bentor menerima tugas seperti driver menerima order, serta rekap mingguan,
 * ulasan terbaru, dan hasil timbang di riwayat bentor.
 */
class TerimaTugasBentorTest extends TestCase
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

    private function tugas(StatusPenjemputan $status = StatusPenjemputan::Dijadwalkan, ?Armada $armada = null): Penjemputan
    {
        $jemput = new Penjemputan(['bank_sampah_id' => $this->bank->id, 'warga_id' => $this->warga->id,
            'alamat' => 'Jl. Melati 1', 'lat' => -4.58, 'lng' => 105.13]);
        $jemput->forceFill(['armada_id' => ($armada ?? $this->armada)->id, 'status' => $status])->save();

        return $jemput;
    }

    public function test_bentor_menerima_tugas_sekali_dan_warga_dikabari(): void
    {
        $tugas = $this->tugas();
        Sanctum::actingAs($this->armada->driver);

        $this->getJson('/api/v1/bentor/tugas')->assertJsonPath('data.0.diterima_at', null);
        $pertama = $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/terima")->assertOk()
            ->assertJsonPath('data.status', 'dijadwalkan')
            ->json('data.diterima_at');
        $this->assertNotNull($pertama);

        // Mengulang tidak mengubah waktu terima dan tidak mengirim kabar dua kali
        $this->travel(5)->minutes();
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/terima")->assertOk()->assertJsonPath('data.diterima_at', $pertama);
        $this->assertSame(1, Pemberitahuan::where('user_id', $this->warga->id)->where('jenis', 'jemput_diterima')->count());

        // Pengelola melihat waktu terima di daftar penjemputan
        Sanctum::actingAs($this->operator($this->bank));
        $this->getJson('/api/v1/bs/penjemputan?status=dijadwalkan')->assertJsonPath('data.0.diterima_at', $pertama);
    }

    public function test_bentor_lain_dan_peran_lain_tidak_bisa_menerima(): void
    {
        $tugas = $this->tugas();

        Sanctum::actingAs($this->armada($this->bank)->driver);
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/terima")->assertForbidden();

        Sanctum::actingAs($this->warga);
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/terima")->assertForbidden();

        $this->assertNull($tugas->refresh()->diterima_at);
    }

    public function test_tugas_yang_sudah_diambil_tidak_bisa_diterima_lagi(): void
    {
        $tugas = $this->tugas(StatusPenjemputan::Diambil);
        Sanctum::actingAs($this->armada->driver);

        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/terima")->assertUnprocessable()->assertJsonValidationErrors('status');
    }

    public function test_berangkat_menuju_tanpa_menerima_otomatis_tercatat_diterima(): void
    {
        $tugas = $this->tugas();
        Sanctum::actingAs($this->armada->driver);

        $this->patchJson("/api/v1/bentor/tugas/{$tugas->id}/status", ['status' => 'menuju'])->assertOk();
        $this->assertNotNull($tugas->refresh()->diterima_at);
    }

    public function test_dialihkan_ke_bentor_lain_harus_diterima_ulang_dan_kendala_mengosongkan(): void
    {
        $tugas = $this->tugas();
        Sanctum::actingAs($this->armada->driver);
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/terima")->assertOk();

        // Ganti jam dengan bentor yang sama: tetap diterima
        Sanctum::actingAs($this->operator($this->bank));
        $besok = now()->addDay()->toIso8601String();
        $this->patchJson("/api/v1/bs/penjemputan/{$tugas->id}", ['aksi' => 'jadwal_ulang', 'armada_id' => $this->armada->id, 'jadwal_at' => $besok])->assertOk();
        $this->assertNotNull($tugas->refresh()->diterima_at);

        // Dialihkan ke bentor lain: harus diterima ulang
        $lain = $this->armada($this->bank);
        $this->patchJson("/api/v1/bs/penjemputan/{$tugas->id}", ['aksi' => 'jadwal_ulang', 'armada_id' => $lain->id, 'jadwal_at' => $besok])->assertOk()
            ->assertJsonPath('data.diterima_at', null);

        // Bentor baru menerima lalu melapor kendala: kembali diajukan tanpa waktu terima
        Sanctum::actingAs($lain->driver);
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/terima")->assertOk();
        $this->postJson("/api/v1/bentor/tugas/{$tugas->id}/kendala", ['alasan' => 'warga_tidak_ada'])->assertOk();
        $this->assertNull($tugas->refresh()->diterima_at);
    }

    public function test_rekap_tujuh_hari_ulasan_terbaru_dan_berat_di_riwayat(): void
    {
        Sanctum::actingAs($this->armada->driver);
        $plastik = $this->jenis('Plastik')->id;
        $timbang = fn (Penjemputan $t, float $kg) => $this->postJson("/api/v1/bentor/tugas/{$t->id}/setoran", [
            'tipe' => 'jual', 'items' => [['jenis_sampah_id' => $plastik, 'berat_kg' => $kg]],
        ])->assertCreated();

        // Delapan hari lalu: di luar jendela tujuh hari
        $this->travelTo(CarbonImmutable::parse('2026-11-10 09:00', 'Asia/Jakarta'));
        $timbang($this->tugas(StatusPenjemputan::Diambil), 9);
        // Selesai pukul 23.30 WIB: tetap dihitung di tanggal WIB, bukan UTC
        $this->travelTo(CarbonImmutable::parse('2026-11-16 23:30', 'Asia/Jakarta'));
        $tengahMalam = $this->tugas(StatusPenjemputan::Diambil);
        $timbang($tengahMalam, 2.5);
        $this->travelTo(CarbonImmutable::parse('2026-11-18 10:00', 'Asia/Jakarta'));
        $timbang($this->tugas(StatusPenjemputan::Diambil), 1);
        $timbang($this->tugas(StatusPenjemputan::Diambil), 3);

        // Warga menilai salah satu jemputan
        Sanctum::actingAs($this->warga);
        $this->postJson("/api/v1/warga/penjemputan/{$tengahMalam->id}/nilai", ['rating' => 5, 'ulasan' => 'Ramah dan cepat'])->assertOk();

        Sanctum::actingAs($this->armada->driver);
        $rekap = $this->getJson('/api/v1/bentor/rekap')->assertOk()->json('data');
        $this->assertCount(7, $rekap['tujuh_hari']);
        $this->assertSame('2026-11-12', $rekap['tujuh_hari'][0]['tanggal']);
        $perTanggal = collect($rekap['tujuh_hari'])->keyBy('tanggal');
        $this->assertSame(1, $perTanggal['2026-11-16']['jemput_selesai']);
        $this->assertEquals(2.5, $perTanggal['2026-11-16']['total_kg']);
        $this->assertSame(2, $perTanggal['2026-11-18']['jemput_selesai']);
        $this->assertEquals(4, $perTanggal['2026-11-18']['total_kg']);
        $this->assertSame(3, collect($rekap['tujuh_hari'])->sum('jemput_selesai'));

        $this->assertSame([['rating' => 5, 'ulasan' => 'Ramah dan cepat', 'warga' => 'Siti']], array_map(
            fn ($u) => array_intersect_key($u, array_flip(['rating', 'ulasan', 'warga'])),
            $rekap['ulasan_terbaru'],
        ));

        // Riwayat selesai membawa hasil timbang
        $this->getJson('/api/v1/bentor/tugas?status=selesai')->assertOk()
            ->assertJsonPath('data.0.setoran.tipe', 'jual')
            ->assertJsonStructure(['data' => [['setoran' => ['total_kg', 'total_nilai']]]]);
    }
}
