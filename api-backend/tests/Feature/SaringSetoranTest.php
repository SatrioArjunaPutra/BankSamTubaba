<?php

namespace Tests\Feature;

use App\Models\BankSampah;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

class SaringSetoranTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    private function catat(User $operator, User $warga, string $tipe, string $waktuWib): void
    {
        $this->travelTo(CarbonImmutable::parse($waktuWib, 'Asia/Jakarta'));
        Sanctum::actingAs($operator);
        $this->postJson('/api/v1/bs/setoran', [
            'warga_id' => $warga->id, 'tipe' => $tipe,
            'items' => [['jenis_sampah_id' => $this->jenis('Plastik')->id, 'berat_kg' => 1]],
        ])->assertCreated();
    }

    /**
     * @return array{0: User, 1: BankSampah}
     */
    private function siapkan(): array
    {
        $bank = $this->bank(['Plastik' => 2000]);
        $operator = $this->operator($bank);
        $warga = $this->warga();

        // 06.30 WIB tanggal 18 masih tanggal 17 dalam UTC
        $this->catat($operator, $warga, 'jual', '2026-11-18 06:30');
        $this->catat($operator, $warga, 'donasi', '2026-11-17 10:00');
        $this->catat($operator, $warga, 'jual', '2026-11-10 10:00');

        // Bank lain pada hari yang sama tidak ikut terhitung
        $lain = $this->bank(['Plastik' => 2000]);
        $this->catat($this->operator($lain), $warga, 'jual', '2026-11-18 09:00');

        $this->travelTo(CarbonImmutable::parse('2026-11-18 20:00', 'Asia/Jakarta'));

        return [$operator, $bank];
    }

    public function test_saringan_tanggal_mengikuti_hari_wib_dan_tipe(): void
    {
        [$operator] = $this->siapkan();
        Sanctum::actingAs($operator);

        $this->getJson('/api/v1/bs/setoran?dari=2026-11-18&sampai=2026-11-18')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.tipe', 'jual');

        $this->getJson('/api/v1/bs/setoran?dari=2026-11-17&sampai=2026-11-18')->assertOk()->assertJsonCount(2, 'data');
        $this->getJson('/api/v1/bs/setoran?tipe=donasi')->assertOk()->assertJsonCount(1, 'data');
        $this->getJson('/api/v1/bs/setoran')->assertOk()->assertJsonCount(3, 'data');
    }

    public function test_ringkasan_mengikuti_saringan_dan_tidak_menghitung_setoran_batal(): void
    {
        [$operator] = $this->siapkan();
        Sanctum::actingAs($operator);

        $this->getJson('/api/v1/bs/setoran?dari=2026-11-17&sampai=2026-11-18')
            ->assertOk()
            ->assertJsonPath('ringkasan.jumlah', 2)
            ->assertJsonPath('ringkasan.total_kg', 2)
            ->assertJsonPath('ringkasan.kg_donasi', 1)
            ->assertJsonPath('ringkasan.total_nilai', 2000);

        // Setoran yang dibatalkan tetap tampil di daftar, tetapi keluar dari ringkasan
        $batal = $this->getJson('/api/v1/bs/setoran?tipe=jual')->json('data.0.id');
        $this->postJson("/api/v1/bs/setoran/{$batal}/batal", ['alasan' => 'Salah timbang'])->assertOk();

        $this->getJson('/api/v1/bs/setoran')
            ->assertOk()
            ->assertJsonCount(3, 'data')
            ->assertJsonPath('ringkasan.jumlah', 2)
            ->assertJsonPath('ringkasan.total_kg', 2)
            ->assertJsonPath('ringkasan.total_nilai', 2000);
    }

    public function test_saringan_tidak_sah_ditolak_dan_warga_tidak_bisa_mengakses(): void
    {
        [$operator] = $this->siapkan();
        Sanctum::actingAs($operator);

        $this->getJson('/api/v1/bs/setoran?dari=18-11-2026')->assertUnprocessable()->assertJsonValidationErrors('dari');
        $this->getJson('/api/v1/bs/setoran?dari=2026-11-18&sampai=2026-11-01')->assertUnprocessable()->assertJsonValidationErrors('sampai');
        $this->getJson('/api/v1/bs/setoran?tipe=hadiah')->assertUnprocessable()->assertJsonValidationErrors('tipe');

        Sanctum::actingAs($this->warga());
        $this->getJson('/api/v1/bs/setoran?tipe=jual')->assertForbidden();
    }
}
