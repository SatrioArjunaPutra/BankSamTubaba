<?php

namespace Tests\Feature;

use App\Enums\StatusPenarikan;
use App\Models\BankSampah;
use App\Models\Penarikan;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

class LaporanBulananTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    private BankSampah $bank;

    private User $operator;

    private User $siti;

    private User $licik;

    protected function setUp(): void
    {
        parent::setUp();
        $this->bank = $this->bank(['Plastik' => 3000, 'Kardus' => 2000]);
        $this->operator = $this->operator($this->bank);
        $this->siti = $this->warga();
        $this->siti->forceFill(['name' => 'Siti'])->save();
        // Nama berisi rumus harus dinetralkan di CSV
        $this->licik = $this->warga();
        $this->licik->forceFill(['name' => '=HYPERLINK("http://contoh.test")'])->save();
    }

    private function setor(User $warga, string $tipe, string $jenis, float $kg, string $waktuWib): int
    {
        $this->travelTo(CarbonImmutable::parse($waktuWib, 'Asia/Jakarta'));
        Sanctum::actingAs($this->operator);

        return $this->postJson('/api/v1/bs/setoran', [
            'warga_id' => $warga->id, 'tipe' => $tipe,
            'items' => [['jenis_sampah_id' => $this->jenis($jenis)->id, 'berat_kg' => $kg]],
        ])->assertCreated()->json('data.setoran.id');
    }

    private function isiBulanNovember(): void
    {
        // 23.30 WIB 31 Oktober masuk Oktober; 05.00 WIB 1 November (masih 31 Oktober UTC) masuk November
        $this->setor($this->siti, 'jual', 'Plastik', 4, '2026-10-31 23:30');
        $this->setor($this->siti, 'jual', 'Plastik', 2, '2026-11-01 05:00');
        $this->setor($this->licik, 'donasi', 'Kardus', 3, '2026-11-10 10:00');
        $this->setor($this->licik, 'jual', 'Plastik', 1, '2026-11-12 10:00');
        $batal = $this->setor($this->siti, 'jual', 'Kardus', 5, '2026-11-15 10:00');
        $this->postJson("/api/v1/bs/setoran/{$batal}/batal", ['alasan' => 'Salah catat'])->assertOk();

        $this->travelTo(CarbonImmutable::parse('2026-11-20 10:00', 'Asia/Jakarta'));
        $this->postJson('/api/v1/bs/penjualan-pengepul', [
            'nama_pengepul' => 'CV Pengepul', 'jenis_sampah_id' => $this->jenis('Plastik')->id,
            'berat_kg' => 1.5, 'harga_per_kg' => 5000, 'tanggal' => '2026-11-20',
        ])->assertCreated();

        $penarikan = new Penarikan(['warga_id' => $this->siti->id, 'bank_sampah_id' => $this->bank->id, 'jumlah' => 1000]);
        $penarikan->forceFill(['status' => StatusPenarikan::Disetujui])->save();

        $this->travelTo(CarbonImmutable::parse('2026-11-24 20:00', 'Asia/Jakarta'));
        Sanctum::actingAs($this->operator);
    }

    public function test_laporan_bulanan_menghitung_bulan_wib_tanpa_setoran_batal(): void
    {
        $this->isiBulanNovember();

        $respon = $this->getJson('/api/v1/bs/laporan?bulan=2026-11')
            ->assertOk()
            ->assertJsonPath('data.periode', 'November 2026')
            ->assertJsonPath('data.ringkasan.setoran_jual', 2)
            ->assertJsonPath('data.ringkasan.setoran_jual_kg', 3)
            ->assertJsonPath('data.ringkasan.nilai_setoran_jual', 9000)
            ->assertJsonPath('data.ringkasan.donasi', 1)
            ->assertJsonPath('data.ringkasan.donasi_kg', 3)
            ->assertJsonPath('data.ringkasan.nasabah_aktif', 2)
            ->assertJsonPath('data.ringkasan.penarikan', 1)
            ->assertJsonPath('data.ringkasan.nilai_penarikan', 1000)
            ->assertJsonPath('data.ringkasan.pengepul_kg', 1.5)
            ->assertJsonPath('data.ringkasan.nilai_pengepul', 7500)
            // Saldo saat ini: Oktober 12.000 + November 6.000 + 3.000; penarikan uji dibuat langsung tanpa memotong saldo
            ->assertJsonPath('data.ringkasan.saldo_nasabah', 21000);

        $plastik = collect($respon->json('data.per_jenis'))->firstWhere('nama', 'Plastik');
        $this->assertEquals(['nama' => 'Plastik', 'jual_kg' => 3, 'donasi_kg' => 0, 'nilai_beli' => 9000, 'keluar_kg' => 1.5, 'nilai_jual' => 7500], $plastik);
        $this->assertEqualsCanonicalizing(['Siti', $this->licik->name], array_column($respon->json('data.per_nasabah'), 'nama'));
        // Foto nasabah untuk tampilan aplikasi (null bila belum diunggah)
        $this->assertArrayHasKey('foto_url', $respon->json('data.per_nasabah.0'));
    }

    public function test_tautan_unduh_menghasilkan_csv_aman_dan_tidak_bisa_diubah(): void
    {
        $this->isiBulanNovember();
        $tautan = $this->getJson('/api/v1/bs/laporan?bulan=2026-11')->assertOk()->json('data.tautan_unduh');
        $this->assertStringStartsWith('/api/v1/bs/laporan/unduh?', $tautan);

        // Dibuka browser tanpa token
        $this->app['auth']->forgetGuards();
        $respon = $this->get($tautan)->assertOk()
            ->assertHeader('Content-Type', 'text/csv; charset=UTF-8')
            ->assertHeader('Content-Disposition', "attachment; filename=\"laporan-{$this->bank->kode}-2026-11.csv\"");
        $csv = $respon->getContent();
        $this->assertStringStartsWith("\u{FEFF}\"LAPORAN BULANAN BANK SAMPAH\"", $csv);
        $this->assertStringContainsString('"PER JENIS SAMPAH"', $csv);
        $this->assertStringContainsString("\"'=HYPERLINK(\"\"http://contoh.test\"\")\"", $csv);
        $this->assertStringNotContainsString("\n\"=HYPERLINK", $csv);

        // Bulan atau bank diubah → tanda tangan tidak sah
        $this->get(str_replace('bulan=2026-11', 'bulan=2026-10', $tautan))->assertForbidden();
        $lain = $this->bank();
        $this->get(str_replace("bank={$this->bank->id}", "bank={$lain->id}", $tautan))->assertForbidden();

        // Kedaluwarsa setelah 10 menit
        $this->travel(11)->minutes();
        $this->get($tautan)->assertForbidden();
    }

    public function test_tautan_gugur_bila_pengelola_dinonaktifkan(): void
    {
        Sanctum::actingAs($this->operator);
        $tautan = $this->getJson('/api/v1/bs/laporan')->assertOk()->json('data.tautan_unduh');

        $this->operator->forceFill(['is_aktif' => false])->save();
        $this->app['auth']->forgetGuards();
        $this->get($tautan)->assertForbidden();
    }

    public function test_laporan_hanya_bank_sendiri_dan_ditolak_untuk_peran_lain(): void
    {
        $this->isiBulanNovember();

        Sanctum::actingAs($this->operator($this->bank()));
        $this->getJson('/api/v1/bs/laporan?bulan=2026-11')
            ->assertOk()
            ->assertJsonPath('data.ringkasan.setoran_jual', 0)
            ->assertJsonPath('data.per_nasabah', []);

        $this->getJson('/api/v1/bs/laporan?bulan=2027-01')->assertUnprocessable()->assertJsonValidationErrors('bulan');

        Sanctum::actingAs($this->siti);
        $this->getJson('/api/v1/bs/laporan')->assertForbidden();
    }
}
