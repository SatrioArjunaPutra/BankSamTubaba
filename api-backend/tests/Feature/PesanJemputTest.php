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

class PesanJemputTest extends TestCase
{
    use MembuatDataBankSampah, RefreshDatabase;

    private BankSampah $bank;

    private Armada $armada;

    private User $warga;

    private Penjemputan $jemput;

    protected function setUp(): void
    {
        parent::setUp();
        $this->bank = $this->bank();
        $this->armada = $this->armada($this->bank);
        $this->warga = User::factory()->warga()->create(['name' => 'Siti']);
        $this->jemput = new Penjemputan([
            'warga_id' => $this->warga->id, 'bank_sampah_id' => $this->bank->id,
            'alamat' => 'Jl. Melati 1', 'lat' => -4.5, 'lng' => 105.1,
        ]);
        $this->jemput->forceFill(['status' => StatusPenjemputan::Dijadwalkan, 'armada_id' => $this->armada->id])->save();
    }

    private function url(string $akhir = ''): string
    {
        return "/api/v1/penjemputan/{$this->jemput->id}/pesan{$akhir}";
    }

    public function test_warga_dan_bentor_bertukar_pesan_dengan_polling_after_id(): void
    {
        Sanctum::actingAs($this->warga);
        $pertama = $this->postJson($this->url(), ['isi' => '  Sampah di depan pagar  '])
            ->assertCreated()
            ->assertJsonPath('data.isi', 'Sampah di depan pagar')
            ->assertJsonPath('data.milik_saya', true)
            ->json('data.id');

        Sanctum::actingAs($this->armada->driver);
        $this->getJson($this->url())->assertOk()
            ->assertJsonPath('data.bisa_kirim', true)
            ->assertJsonPath('data.lawan.name', 'Siti')
            ->assertJsonPath('data.pesan.0.milik_saya', false);
        $this->postJson($this->url(), ['isi' => 'Saya sudah di depan'])->assertCreated();

        Sanctum::actingAs($this->warga);
        $this->getJson($this->url()."?after_id={$pertama}")->assertOk()
            ->assertJsonCount(1, 'data.pesan')
            ->assertJsonPath('data.pesan.0.isi', 'Saya sudah di depan')
            ->assertJsonPath('data.lawan.peran', 'bentor');
    }

    public function test_hanya_peserta_yang_bisa_membaca_dan_pengelola_hanya_membaca(): void
    {
        $bentorLain = $this->armada($this->bank)->driver;
        $wargaLain = $this->warga();
        $pengelolaLain = $this->operator($this->bank());

        foreach ([$bentorLain, $wargaLain, $pengelolaLain] as $orang) {
            Sanctum::actingAs($orang);
            $this->getJson($this->url())->assertNotFound();
            $this->postJson($this->url(), ['isi' => 'halo'])->assertNotFound();
        }

        Sanctum::actingAs($this->operator($this->bank));
        $this->getJson($this->url())->assertOk()->assertJsonPath('data.bisa_kirim', false);
        $this->postJson($this->url(), ['isi' => 'halo'])->assertForbidden();

        $this->assertDatabaseCount('pesan_jemput', 0);
    }

    public function test_percakapan_tertutup_sebelum_ditugaskan_dan_setelah_selesai(): void
    {
        Sanctum::actingAs($this->warga);
        $this->postJson($this->url(), ['isi' => 'Halo'])->assertCreated();

        $this->jemput->forceFill(['status' => StatusPenjemputan::Selesai])->save();
        $this->postJson($this->url(), ['isi' => 'Terima kasih'])->assertUnprocessable();
        $this->getJson($this->url())->assertOk()
            ->assertJsonPath('data.bisa_kirim', false)
            ->assertJsonCount(1, 'data.pesan');

        $baru = new Penjemputan(['warga_id' => $this->warga->id, 'bank_sampah_id' => $this->bank->id, 'alamat' => 'x', 'lat' => -4.5, 'lng' => 105.1]);
        $baru->forceFill(['status' => StatusPenjemputan::Diajukan])->save();
        $this->postJson("/api/v1/penjemputan/{$baru->id}/pesan", ['isi' => 'Halo'])->assertUnprocessable();
    }

    public function test_pesan_beruntun_menjadi_satu_pemberitahuan_dan_terbaca_saat_chat_dibuka(): void
    {
        $bentor = $this->armada->driver;
        Sanctum::actingAs($this->warga);
        $this->postJson($this->url(), ['isi' => 'Halo pak'])->assertCreated();
        $this->postJson($this->url(), ['isi' => 'Sampah di depan pagar'])->assertCreated();

        $kabar = Pemberitahuan::where('user_id', $bentor->id)->sole();
        $this->assertSame('pesan_jemput', $kabar->jenis);
        $this->assertSame('Pesan dari Siti', $kabar->judul);
        $this->assertSame('Sampah di depan pagar', $kabar->isi);
        $this->assertSame(['pesan_jemput' => $this->jemput->id], $kabar->tujuan);

        Sanctum::actingAs($bentor);
        $this->postJson($this->url('/baca'))->assertOk()->assertJsonPath('data.jumlah', 2);
        $this->assertNotNull($kabar->refresh()->dibaca_at);

        Sanctum::actingAs($this->warga);
        $this->getJson($this->url())->assertJsonPath('data.pesan.1.dibaca', true);
    }

    public function test_nomor_bentor_tidak_dikirim_ke_warga_tetapi_nomor_bank_ada(): void
    {
        $this->bank->update(['no_hp_publik' => '081200001111']);
        Sanctum::actingAs($this->warga);

        $jemput = $this->getJson('/api/v1/warga/penjemputan')->assertOk()->json('data.0');
        $this->assertSame($this->armada->driver->name, $jemput['armada']['driver']['name']);
        $this->assertArrayNotHasKey('phone', $jemput['armada']['driver']);
        $this->assertSame('081200001111', $jemput['bank_sampah']['no_hp_publik']);

        // Bentor tetap melihat nomor warga sebagai jalan cadangan
        Sanctum::actingAs($this->armada->driver);
        $this->getJson('/api/v1/bentor/tugas')->assertOk()->assertJsonPath('data.0.warga.phone', $this->warga->phone);
    }

    public function test_daftar_jemput_warga_menghitung_pesan_bentor_yang_belum_dibaca(): void
    {
        Sanctum::actingAs($this->warga);
        $this->postJson($this->url(), ['isi' => 'Pesan saya sendiri'])->assertCreated();
        Sanctum::actingAs($this->armada->driver);
        $this->postJson($this->url(), ['isi' => 'Saya sudah di depan'])->assertCreated();
        $this->postJson($this->url(), ['isi' => 'Rumah yang pagar hijau?'])->assertCreated();

        // Penjemputan warga lain dengan pesan bentor tidak ikut terhitung
        $wargaLain = $this->warga();
        $jemputLain = new Penjemputan([
            'warga_id' => $wargaLain->id, 'bank_sampah_id' => $this->bank->id,
            'alamat' => 'Jl. Mawar 2', 'lat' => -4.5, 'lng' => 105.1,
        ]);
        $jemputLain->forceFill(['status' => StatusPenjemputan::Menuju, 'armada_id' => $this->armada->id])->save();
        $this->postJson("/api/v1/penjemputan/{$jemputLain->id}/pesan", ['isi' => 'Untuk warga lain'])->assertCreated();

        Sanctum::actingAs($this->warga);
        $this->getJson('/api/v1/warga/penjemputan')->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.pesan_belum_dibaca', 2);

        $this->postJson($this->url('/baca'))->assertOk();
        $this->getJson('/api/v1/warga/penjemputan')->assertJsonPath('data.0.pesan_belum_dibaca', 0);

        // Bentor melihat pesan warga yang belum ia baca, bukan pesannya sendiri
        Sanctum::actingAs($this->armada->driver);
        $this->getJson('/api/v1/bentor/tugas')->assertOk()
            ->assertJsonPath('data.0.id', $this->jemput->id)
            ->assertJsonPath('data.0.pesan_belum_dibaca', 1)
            ->assertJsonPath('data.1.id', $jemputLain->id)
            ->assertJsonPath('data.1.pesan_belum_dibaca', 0);
        $this->postJson($this->url('/baca'))->assertOk();
        $this->getJson('/api/v1/bentor/tugas')->assertJsonPath('data.0.pesan_belum_dibaca', 0);
    }

    public function test_daftar_jemput_dan_tugas_memuat_pesan_terakhir_untuk_pratinjau(): void
    {
        Sanctum::actingAs($this->warga);
        $this->getJson('/api/v1/warga/penjemputan')->assertOk()->assertJsonPath('data.0.pesan_terakhir', null);
        $this->postJson($this->url(), ['isi' => 'Sampah di depan pagar'])->assertCreated();
        Sanctum::actingAs($this->armada->driver);
        $this->postJson($this->url(), ['isi' => 'Baik, saya ke sana'])->assertCreated();

        $this->getJson('/api/v1/bentor/tugas')->assertOk()
            ->assertJsonPath('data.0.pesan_terakhir.isi', 'Baik, saya ke sana')
            ->assertJsonPath('data.0.pesan_terakhir.milik_saya', true);

        Sanctum::actingAs($this->warga);
        $this->getJson('/api/v1/warga/penjemputan')->assertOk()
            ->assertJsonPath('data.0.pesan_terakhir.isi', 'Baik, saya ke sana')
            ->assertJsonPath('data.0.pesan_terakhir.milik_saya', false);
    }

    public function test_pesan_kosong_ditolak(): void
    {
        Sanctum::actingAs($this->warga);
        $this->postJson($this->url(), ['isi' => '   '])->assertUnprocessable()->assertJsonValidationErrors('isi');
    }
}
