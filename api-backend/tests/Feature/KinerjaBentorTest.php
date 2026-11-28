<?php

namespace Tests\Feature;

use App\Enums\StatusPenjemputan;
use App\Models\Armada;
use App\Models\BankSampah;
use App\Models\Penjemputan;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

/**
 * Skor kinerja bentor seperti dasbor armada: jemput selesai, berat, nilai
 * warga, ketepatan tiba, dan kecepatan menerima tugas, hanya untuk bank sendiri.
 */
class KinerjaBentorTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    private BankSampah $bank;

    private Armada $rajin;

    private Armada $baru;

    private User $warga;

    protected function setUp(): void
    {
        parent::setUp();
        $this->travelTo(CarbonImmutable::parse('2026-11-18 16:00', 'Asia/Jakarta'));
        $this->bank = $this->bank(['Plastik' => 3000]);
        $this->rajin = $this->armada($this->bank);
        $this->baru = $this->armada($this->bank);
        $this->warga = $this->warga();
    }

    /**
     * Tugas selesai lewat timbang bentor, dengan jadwal, waktu ditugaskan, diterima, dan tiba (WIB).
     */
    private function selesai(string $jadwal, string $ditugaskan, string $diterima, string $sampai, float $kg): Penjemputan
    {
        $wib = fn (string $jam) => CarbonImmutable::parse("2026-11-18 {$jam}", 'Asia/Jakarta');
        $jemput = new Penjemputan(['bank_sampah_id' => $this->bank->id, 'warga_id' => $this->warga->id,
            'alamat' => 'Jl. Melati 1', 'lat' => -4.58, 'lng' => 105.13]);
        $jemput->forceFill([
            'armada_id' => $this->rajin->id,
            'status' => StatusPenjemputan::Diambil,
            'jadwal_at' => $wib($jadwal),
            'dijadwalkan_at' => $wib($ditugaskan),
            'diterima_at' => $wib($diterima),
            'sampai_at' => $wib($sampai),
        ])->save();

        Sanctum::actingAs($this->rajin->driver);
        $this->postJson("/api/v1/bentor/tugas/{$jemput->id}/setoran", [
            'tipe' => 'jual', 'items' => [['jenis_sampah_id' => $this->jenis('Plastik')->id, 'berat_kg' => $kg]],
        ])->assertCreated();

        return $jemput;
    }

    private function nilai(Penjemputan $jemput, int $bintang): void
    {
        Sanctum::actingAs($this->warga);
        $this->postJson("/api/v1/warga/penjemputan/{$jemput->id}/nilai", ['rating' => $bintang])->assertOk();
    }

    public function test_pengelola_melihat_skor_tiap_bentor_dan_bentor_melihat_performanya(): void
    {
        // Tepat waktu: tiba 5 menit setelah jadwal, diterima 6 menit setelah ditugaskan
        $this->nilai($this->selesai('10:00', '09:00', '09:06', '10:05', 3), 5);
        // Terlambat: tiba 40 menit setelah jadwal, diterima 10 menit setelah ditugaskan
        $this->nilai($this->selesai('13:00', '12:00', '12:10', '13:40', 2), 3);

        Sanctum::actingAs($this->operator($this->bank));
        $respon = $this->getJson('/api/v1/bs/kinerja-bentor')->assertOk()
            ->assertJsonPath('data.bulan', '2026-11')
            ->assertJsonPath('data.toleransi_tepat_waktu_menit', 15)
            ->assertJsonCount(2, 'data.bentor');

        $teratas = $respon->json('data.bentor.0');
        $this->assertSame($this->rajin->id, $teratas['armada_id']);
        $this->assertSame(2, $teratas['jemput_selesai']);
        $this->assertEquals(5, $teratas['total_kg']);
        $this->assertEquals(4, $teratas['rata2_rating']);
        $this->assertSame(2, $teratas['jumlah_rating']);
        $this->assertSame(50, $teratas['tepat_waktu_persen']);
        $this->assertSame(8, $teratas['respons_menit']);

        // Bentor yang belum menjemput: angka kosong, bukan nol palsu
        $kosong = $respon->json('data.bentor.1');
        $this->assertSame(0, $kosong['jemput_selesai']);
        $this->assertNull($kosong['tepat_waktu_persen']);
        $this->assertNull($kosong['respons_menit']);

        // Daftar armada untuk penugasan memuat angka hari ini dan nilai bulan ini
        $armada = collect($this->getJson('/api/v1/bs/armada')->assertOk()->json('data.armada'))->firstWhere('id', $this->rajin->id);
        $this->assertSame(2, $armada['hari_ini']['jemput_selesai']);
        $this->assertEquals(5, $armada['hari_ini']['total_kg']);
        $this->assertEquals(4, $armada['rata2_rating']);

        Sanctum::actingAs($this->rajin->driver);
        $this->getJson('/api/v1/bentor/rekap')->assertOk()
            ->assertJsonPath('data.performa_bulan_ini.tepat_waktu_persen', 50)
            ->assertJsonPath('data.performa_bulan_ini.respons_menit', 8);
    }

    public function test_kinerja_hanya_untuk_pengelola_bank_sendiri_dan_bulan_divalidasi(): void
    {
        $this->selesai('10:00', '09:00', '09:06', '10:05', 3);

        Sanctum::actingAs($this->operator($this->bank()));
        $this->getJson('/api/v1/bs/kinerja-bentor')->assertOk()->assertJsonCount(0, 'data.bentor');

        Sanctum::actingAs($this->operator($this->bank));
        $this->getJson('/api/v1/bs/kinerja-bentor?bulan=2026-13')->assertUnprocessable()->assertJsonValidationErrors('bulan');
        $this->getJson('/api/v1/bs/kinerja-bentor?bulan=2027-01')->assertUnprocessable()->assertJsonValidationErrors('bulan');
        // Bulan lalu belum ada jemputan selesai
        $this->getJson('/api/v1/bs/kinerja-bentor?bulan=2026-10')->assertOk()->assertJsonPath('data.bentor.0.jemput_selesai', 0);

        foreach ([$this->rajin->driver, $this->warga] as $bukanPengelola) {
            Sanctum::actingAs($bukanPengelola);
            $this->getJson('/api/v1/bs/kinerja-bentor')->assertForbidden();
        }
    }
}
