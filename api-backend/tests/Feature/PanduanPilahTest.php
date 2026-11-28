<?php

namespace Tests\Feature;

use App\Models\JenisSampah;
use App\Models\User;
use Database\Seeders\JenisSampahSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

class PanduanPilahTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    public function test_jenis_bawaan_punya_panduan_dan_warga_melihatnya(): void
    {
        $this->seed(JenisSampahSeeder::class);
        Sanctum::actingAs($this->warga());

        $plastik = collect($this->getJson('/api/v1/jenis-sampah')->assertOk()->json('data'))->firstWhere('nama', 'Plastik');
        $this->assertSame(JenisSampahSeeder::PANDUAN['Plastik'], $plastik['panduan']);
    }

    public function test_dlh_mengubah_dan_menghapus_panduan(): void
    {
        $jenis = $this->jenis('Elektronik');
        Sanctum::actingAs(User::factory()->dlh()->create());

        $this->patchJson("/api/v1/dlh/jenis-sampah/{$jenis->id}", ['panduan' => 'Diterima: kabel dan ponsel rusak.'])
            ->assertOk()
            ->assertJsonPath('data.panduan', 'Diterima: kabel dan ponsel rusak.')
            ->assertJsonPath('data.nama', 'Elektronik');

        $this->patchJson("/api/v1/dlh/jenis-sampah/{$jenis->id}", ['panduan' => null])->assertOk()->assertJsonPath('data.panduan', null);
        $this->patchJson("/api/v1/dlh/jenis-sampah/{$jenis->id}", ['panduan' => Str::repeat('a', 501)])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('panduan');
    }

    public function test_pengelola_dan_warga_tidak_bisa_mengubah_panduan(): void
    {
        $jenis = $this->jenis('Plastik');

        foreach ([$this->operator($this->bank()), $this->warga()] as $akun) {
            Sanctum::actingAs($akun);
            $this->patchJson("/api/v1/dlh/jenis-sampah/{$jenis->id}", ['panduan' => 'Ubah sendiri'])->assertForbidden();
        }

        $this->assertNull(JenisSampah::find($jenis->id)->panduan);
    }
}
