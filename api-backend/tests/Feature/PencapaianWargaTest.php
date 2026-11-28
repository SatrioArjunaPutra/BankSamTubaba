<?php

namespace Tests\Feature;

use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

class PencapaianWargaTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    public function test_pencapaian_menggabungkan_semua_bank_tanpa_setoran_batal(): void
    {
        $warga = $this->warga();
        $bankA = $this->bank(['Plastik' => 2000]);
        $bankB = $this->bank(['Plastik' => 2000]);
        $operatorA = $this->operator($bankA);
        $setor = function ($operator, string $tipe, float $kg, string $waktu) use ($warga) {
            $this->travelTo(CarbonImmutable::parse($waktu, 'Asia/Jakarta'));
            Sanctum::actingAs($operator);

            return $this->postJson('/api/v1/bs/setoran', [
                'warga_id' => $warga->id, 'tipe' => $tipe,
                'items' => [['jenis_sampah_id' => $this->jenis('Plastik')->id, 'berat_kg' => $kg]],
            ])->assertCreated()->json('data.setoran.id');
        };

        $setor($operatorA, 'jual', 6, '2026-10-20 10:00');
        $setor($this->operator($bankB), 'donasi', 3, '2026-11-05 10:00');
        $setor($operatorA, 'jual', 2.5, '2026-11-20 10:00');
        $batal = $setor($operatorA, 'jual', 40, '2026-11-21 10:00');
        $this->postJson("/api/v1/bs/setoran/{$batal}/batal", ['alasan' => 'Salah timbang'])->assertOk();
        $this->setoranWargaLain();

        $this->travelTo(CarbonImmutable::parse('2026-11-24 10:00', 'Asia/Jakarta'));
        Sanctum::actingAs($warga);
        $respon = $this->getJson('/api/v1/warga/pencapaian')
            ->assertOk()
            ->assertJsonPath('data.jumlah_setor', 3)
            ->assertJsonPath('data.total_kg', 11.5)
            ->assertJsonPath('data.kg_bulan_ini', 5.5)
            ->assertJsonPath('data.jumlah_donasi', 1)
            ->assertJsonPath('data.kg_donasi', 3);

        $lencana = collect($respon->json('data.lencana'))->keyBy('kode');
        $this->assertTrue($lencana['setor_pertama']['tercapai']);
        $this->assertTrue($lencana['kg_10']['tercapai']);
        $this->assertTrue($lencana['donasi_pertama']['tercapai']);
        $this->assertFalse($lencana['kg_50']['tercapai']);
        $this->assertSame(0.23, $lencana['kg_50']['progres']);
        $this->assertSame(0.3, $lencana['setor_10']['progres']);
    }

    /** Setoran warga lain tidak boleh ikut masuk pencapaian. */
    private function setoranWargaLain(): void
    {
        $bank = $this->bank(['Plastik' => 2000]);
        Sanctum::actingAs($this->operator($bank));
        $this->postJson('/api/v1/bs/setoran', [
            'warga_id' => $this->warga()->id, 'tipe' => 'jual',
            'items' => [['jenis_sampah_id' => $this->jenis('Plastik')->id, 'berat_kg' => 99]],
        ])->assertCreated();
    }

    public function test_pencapaian_hanya_untuk_warga(): void
    {
        Sanctum::actingAs($this->operator($this->bank()));
        $this->getJson('/api/v1/warga/pencapaian')->assertForbidden();

        Sanctum::actingAs($this->warga());
        $this->getJson('/api/v1/warga/pencapaian')
            ->assertOk()
            ->assertJsonPath('data.jumlah_setor', 0)
            ->assertJsonPath('data.lencana.0.tercapai', false);
    }
}
