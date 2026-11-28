<?php

namespace Tests\Feature;

use App\Enums\StatusArmada;
use App\Enums\StatusPenjemputan;
use App\Models\Penjemputan;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Testing\TestResponse;
use Laravel\Sanctum\Sanctum;
use Tests\Concerns\MembuatDataBankSampah;
use Tests\TestCase;

/**
 * Foto profil semua peran dan foto bank sampah milik pengelola.
 */
class FotoProfilTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Storage::fake('public');
    }

    private function unggah(string $url, UploadedFile $foto): TestResponse
    {
        return $this->post($url, ['foto' => $foto], ['Accept' => 'application/json']);
    }

    private function fotoProfil(User $user): string
    {
        Sanctum::actingAs($user);
        $this->unggah('/api/v1/me/foto', UploadedFile::fake()->image('wajah.jpg', 300, 300))->assertOk();
        $this->app['auth']->forgetGuards();

        return $user->refresh()->foto_path;
    }

    public function test_foto_profil_diperkecil_dan_foto_lama_terhapus_saat_diganti(): void
    {
        $warga = $this->warga();
        Sanctum::actingAs($warga);

        $pertama = $this->unggah('/api/v1/me/foto', UploadedFile::fake()->image('wajah.jpg', 1200, 800))
            ->assertOk()
            ->assertJsonPath('pesan', 'Foto profil diperbarui.');

        $lama = $warga->refresh()->foto_path;
        $this->assertStringStartsWith('foto-profil/', $lama);
        $pertama->assertJsonPath('data.foto_url', Storage::disk('public')->url($lama));
        [$lebar, $tinggi] = getimagesizefromstring(Storage::disk('public')->get($lama));
        $this->assertSame([512, 341], [$lebar, $tinggi]);

        $this->unggah('/api/v1/me/foto', UploadedFile::fake()->image('baru.png', 200, 200))->assertOk();

        $baru = $warga->refresh()->foto_path;
        $this->assertNotSame($lama, $baru);
        Storage::disk('public')->assertMissing($lama);
        Storage::disk('public')->assertExists($baru);
        $this->getJson('/api/v1/me')->assertJsonPath('data.foto_url', Storage::disk('public')->url($baru));
    }

    public function test_foto_profil_bisa_dihapus(): void
    {
        $bentor = $this->armada($this->bank())->driver;
        $path = $this->fotoProfil($bentor);
        Sanctum::actingAs($bentor);

        $this->deleteJson('/api/v1/me/foto')
            ->assertOk()
            ->assertJsonPath('data.foto_url', null);

        $this->assertNull($bentor->refresh()->foto_path);
        Storage::disk('public')->assertMissing($path);
    }

    public function test_foto_selain_gambar_atau_lebih_dari_2mb_ditolak(): void
    {
        Sanctum::actingAs($this->warga());

        $this->unggah('/api/v1/me/foto', UploadedFile::fake()->create('ktp.pdf', 100, 'application/pdf'))
            ->assertUnprocessable()
            ->assertJsonValidationErrors('foto');
        $this->unggah('/api/v1/me/foto', UploadedFile::fake()->image('besar.jpg')->size(2500))
            ->assertUnprocessable()
            ->assertJsonValidationErrors('foto');
        $this->postJson('/api/v1/me/foto', [])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('foto');

        $this->assertSame([], Storage::disk('public')->allFiles());
    }

    public function test_foto_bank_hanya_diubah_pengelola_untuk_banknya_sendiri(): void
    {
        $bank = $this->bank();
        $bankLain = $this->bank();
        Sanctum::actingAs($this->operator($bank));

        $this->unggah('/api/v1/bs/profil-bank/foto', UploadedFile::fake()->image('depan.jpg', 800, 600))
            ->assertOk()
            ->assertJsonPath('data.id', $bank->id);

        $path = $bank->refresh()->foto_path;
        $this->assertStringStartsWith('foto-bank/', $path);
        $this->assertNull($bankLain->refresh()->foto_path);

        // Warga melihat foto bank di detail bank sampah
        Sanctum::actingAs($this->warga());
        $this->getJson("/api/v1/bank-sampah/{$bank->id}")
            ->assertOk()
            ->assertJsonPath('data.foto_url', Storage::disk('public')->url($path));

        // Peran lain tidak bisa mengubah foto bank
        $this->unggah('/api/v1/bs/profil-bank/foto', UploadedFile::fake()->image('x.jpg'))->assertForbidden();
        Sanctum::actingAs($this->armada($bank)->driver);
        $this->unggah('/api/v1/bs/profil-bank/foto', UploadedFile::fake()->image('x.jpg'))->assertForbidden();
        $this->deleteJson('/api/v1/bs/profil-bank/foto')->assertForbidden();
        $this->assertSame($path, $bank->refresh()->foto_path);

        Sanctum::actingAs($this->operator($bank));
        $this->deleteJson('/api/v1/bs/profil-bank/foto')->assertOk()->assertJsonPath('data.foto_url', null);
        Storage::disk('public')->assertMissing($path);
    }

    public function test_foto_warga_dan_bentor_tampil_di_data_penjemputan_dan_nasabah(): void
    {
        $bank = $this->bank();
        $warga = $this->warga();
        $armada = $this->armada($bank, StatusArmada::Bertugas);
        $fotoWarga = $this->fotoProfil($warga);
        $fotoBentor = $this->fotoProfil($armada->driver);
        $this->beriSaldo($warga, $bank, 0);
        $jemput = new Penjemputan(['bank_sampah_id' => $bank->id, 'warga_id' => $warga->id,
            'alamat' => 'Alamat uji', 'lat' => -4.58, 'lng' => 105.13]);
        $jemput->forceFill(['armada_id' => $armada->id, 'status' => StatusPenjemputan::Menuju])->save();

        Sanctum::actingAs($this->operator($bank));
        $this->getJson('/api/v1/bs/penjemputan')
            ->assertOk()
            ->assertJsonPath('data.0.warga.foto_url', Storage::disk('public')->url($fotoWarga))
            ->assertJsonPath('data.0.armada.driver.foto_url', Storage::disk('public')->url($fotoBentor));
        $this->getJson('/api/v1/bs/nasabah')
            ->assertOk()
            ->assertJsonPath('data.0.foto_url', Storage::disk('public')->url($fotoWarga));
        $this->getJson('/api/v1/bs/armada')
            ->assertOk()
            ->assertJsonPath('data.armada.0.driver.foto_url', Storage::disk('public')->url($fotoBentor));

        Sanctum::actingAs($armada->driver);
        $this->getJson('/api/v1/bentor/tugas')
            ->assertOk()
            ->assertJsonPath('data.0.warga.foto_url', Storage::disk('public')->url($fotoWarga));

        Sanctum::actingAs($warga);
        $this->getJson('/api/v1/warga/penjemputan')
            ->assertOk()
            ->assertJsonPath('data.0.armada.driver.foto_url', Storage::disk('public')->url($fotoBentor));
    }

    public function test_hapus_akun_warga_ikut_menghapus_foto_profil(): void
    {
        $warga = $this->warga();
        $path = $this->fotoProfil($warga);
        Sanctum::actingAs($warga);

        $this->deleteJson('/api/v1/me', ['password' => 'password'])->assertOk();

        $this->assertNull($warga->refresh()->foto_path);
        Storage::disk('public')->assertMissing($path);
    }
}
