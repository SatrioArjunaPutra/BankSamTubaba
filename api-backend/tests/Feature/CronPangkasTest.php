<?php

namespace Tests\Feature;

use App\Models\Pemberitahuan;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\PersonalAccessToken;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

class CronPangkasTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    public function test_cron_dengan_rahasia_membersihkan_token_kedaluwarsa_dan_pemberitahuan_lama(): void
    {
        config(['banksampah.cron_secret' => 'rahasia-uji']);
        $warga = $this->warga();
        $lama = $warga->createToken('lama', ['*'], now()->subDays(3));
        $aktif = $warga->createToken('aktif', ['*'], now()->addDay());
        $kabarLama = Pemberitahuan::create(['user_id' => $warga->id, 'jenis' => 'uji', 'judul' => 'Lama', 'isi' => 'Lama']);
        $kabarLama->forceFill(['created_at' => now()->subDays(120)])->save();
        $kabarBaru = Pemberitahuan::create(['user_id' => $warga->id, 'jenis' => 'uji', 'judul' => 'Baru', 'isi' => 'Baru']);

        $this->getJson('/api/cron/pangkas', ['Authorization' => 'Bearer rahasia-uji'])
            ->assertOk()
            ->assertJsonPath('status', 'sukses');

        $this->assertNull(PersonalAccessToken::find($lama->accessToken->id));
        $this->assertNotNull(PersonalAccessToken::find($aktif->accessToken->id));
        $this->assertNull(Pemberitahuan::find($kabarLama->id));
        $this->assertNotNull(Pemberitahuan::find($kabarBaru->id));
    }

    public function test_cron_ditolak_tanpa_rahasia_yang_benar_dan_mati_bila_rahasia_kosong(): void
    {
        config(['banksampah.cron_secret' => 'rahasia-uji']);
        $this->getJson('/api/cron/pangkas')->assertUnauthorized();
        $this->getJson('/api/cron/pangkas', ['Authorization' => 'Bearer salah'])->assertUnauthorized();

        config(['banksampah.cron_secret' => null]);
        $this->getJson('/api/cron/pangkas', ['Authorization' => 'Bearer '])->assertNotFound();
    }
}
