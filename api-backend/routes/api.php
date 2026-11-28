<?php

use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\BankSampahController;
use App\Http\Controllers\Api\Bentor;
use App\Http\Controllers\Api\BeritaController;
use App\Http\Controllers\Api\Bs;
use App\Http\Controllers\Api\CronController;
use App\Http\Controllers\Api\Dlh;
use App\Http\Controllers\Api\FotoProfilController;
use App\Http\Controllers\Api\HapusAkunController;
use App\Http\Controllers\Api\JenisSampahController;
use App\Http\Controllers\Api\LokasiBentorController;
use App\Http\Controllers\Api\PemberitahuanController;
use App\Http\Controllers\Api\PerangkatController;
use App\Http\Controllers\Api\PesanJemputController;
use App\Http\Controllers\Api\Preloved;
use App\Http\Controllers\Api\ProfilController;
use App\Http\Controllers\Api\SensorController;
use App\Http\Controllers\Api\StatistikPublikController;
use App\Http\Controllers\Api\TeksBerjalanController;
use App\Http\Controllers\Api\Warga;
use Illuminate\Support\Facades\Route;

Route::get('/health', fn () => response()->json(['status' => 'sukses', 'pesan' => 'API aktif']));

// Dipanggil Vercel Cron sekali sehari (lihat vercel.json); dikunci CRON_SECRET
Route::get('/cron/pangkas', [CronController::class, 'pangkas']);

// --- PERANGKAT IoT (ditunda, aktif hanya jika FITUR_IOT=true) ---
// Tetap di /api/sensor (bukan /api/v1) karena alamat ini tertanam di firmware perangkat.
if (config('banksampah.fitur_iot')) {
    // Autentikasi dulu (percobaan gagal dibatasi per IP), baru kuota per perangkat
    Route::post('/sensor', [SensorController::class, 'store'])->middleware(['device.auth', 'throttle:sensor']);
    Route::get('/sensor', [SensorController::class, 'index'])->middleware(['auth:sanctum', 'akun.aktif']);
}

Route::prefix('v1')->group(function () {
    // --- AREA PUBLIK ---
    Route::post('/auth/register', [AuthController::class, 'register'])->middleware('throttle:register');
    Route::post('/auth/login', [AuthController::class, 'login'])->middleware('throttle:login');
    Route::get('/pendaftaran/bank-terdekat', [BankSampahController::class, 'terdekatPublik'])->middleware('throttle:etalase');
    Route::get('/etalase-preloved', Preloved\EtalaseController::class)->middleware('throttle:etalase');
    Route::get('/statistik-publik', StatistikPublikController::class)->middleware('throttle:etalase');
    Route::get('/teks-berjalan', TeksBerjalanController::class)->middleware('throttle:etalase');
    Route::get('/berita', [BeritaController::class, 'index'])->middleware('throttle:etalase');
    Route::get('/berita/{berita}', [BeritaController::class, 'show'])->whereNumber('berita')->middleware('throttle:etalase');

    // Unduhan laporan pengelola lewat tautan bertanda tangan (browser tidak membawa token)
    Route::get('/bs/laporan/unduh', [Bs\LaporanController::class, 'unduh'])
        ->name('bs.laporan.unduh')
        ->middleware(['signed:relative', 'throttle:etalase']);

    // --- AREA PRIVAT (wajib token login & akun aktif) ---
    // Akun dengan password sementara dari petugas hanya bisa melihat profil, mengganti password, dan keluar
    Route::middleware(['auth:sanctum', 'akun.aktif', 'password.diganti'])->group(function () {
        Route::post('/auth/logout', [AuthController::class, 'logout'])->withoutMiddleware('password.diganti');
        Route::get('/me', [ProfilController::class, 'show'])->withoutMiddleware('password.diganti');
        Route::patch('/me', [ProfilController::class, 'update']);
        Route::put('/me/password', [ProfilController::class, 'ubahPassword'])->withoutMiddleware('password.diganti');
        Route::post('/me/foto', [FotoProfilController::class, 'simpan'])->middleware('throttle:unggah-foto');
        Route::delete('/me/foto', [FotoProfilController::class, 'hapus']);
        Route::delete('/me', HapusAkunController::class)->middleware('throttle:konfirmasi-password');
        Route::get('/me/perangkat', [PerangkatController::class, 'index']);
        Route::post('/me/perangkat/keluar-lainnya', [PerangkatController::class, 'keluarLainnya']);
        Route::delete('/me/perangkat/{perangkat}', [PerangkatController::class, 'hapus'])->whereNumber('perangkat');

        // Chat warga dengan bentor per penjemputan (polling ?after_id=, bukan WebSocket)
        Route::get('/penjemputan/{penjemputan}/pesan', [PesanJemputController::class, 'index'])->whereNumber('penjemputan');
        Route::post('/penjemputan/{penjemputan}/pesan', [PesanJemputController::class, 'kirim'])->whereNumber('penjemputan')->middleware('throttle:pesan');
        Route::post('/penjemputan/{penjemputan}/pesan/baca', [PesanJemputController::class, 'baca'])->whereNumber('penjemputan');
        Route::get('/penjemputan/{penjemputan}/lokasi-bentor', LokasiBentorController::class)->whereNumber('penjemputan');

        // Pemberitahuan di dalam aplikasi (polling, bukan push)
        Route::get('/pemberitahuan', [PemberitahuanController::class, 'index']);
        Route::get('/pemberitahuan/belum-dibaca', [PemberitahuanController::class, 'belumDibaca']);
        Route::post('/pemberitahuan/baca-semua', [PemberitahuanController::class, 'bacaSemua']);
        Route::post('/pemberitahuan/{pemberitahuan}/baca', [PemberitahuanController::class, 'baca'])->whereNumber('pemberitahuan');

        // Umum
        Route::get('/bank-sampah', [BankSampahController::class, 'index']);
        Route::get('/bank-sampah/nearby', [BankSampahController::class, 'terdekat']);
        Route::get('/bank-sampah/{bankSampah}', [BankSampahController::class, 'show'])->whereNumber('bankSampah');
        Route::get('/jenis-sampah', [JenisSampahController::class, 'index']);

        // Warga
        Route::prefix('warga')->middleware('role:warga')->group(function () {
            Route::get('/saldo', [Warga\SaldoController::class, 'index']);
            Route::get('/setoran', [Warga\SetoranController::class, 'index']);
            Route::get('/pencapaian', Warga\PencapaianController::class);
            Route::get('/penjemputan', [Warga\PenjemputanController::class, 'index']);
            Route::post('/penjemputan', [Warga\PenjemputanController::class, 'store'])->middleware('throttle:jemput');
            Route::post('/penjemputan/{penjemputan}/batal', [Warga\PenjemputanController::class, 'batal']);
            Route::post('/penjemputan/{penjemputan}/nilai', [Warga\PenjemputanController::class, 'nilai']);
            Route::get('/penarikan', [Warga\PenarikanController::class, 'index']);
            Route::post('/penarikan', [Warga\PenarikanController::class, 'store'])->middleware('throttle:konfirmasi-password');
        });

        // Preloved & chat (warga). Ubah barang dengan foto baru: POST multipart + _method=PATCH
        Route::middleware('role:warga')->group(function () {
            Route::get('/preloved', [Preloved\BarangController::class, 'index']);
            Route::get('/preloved/saya', [Preloved\BarangController::class, 'saya']);
            Route::get('/preloved/favorit', [Preloved\FavoritController::class, 'index']);
            Route::post('/preloved/{prelovedItem}/favorit', [Preloved\FavoritController::class, 'simpan'])->middleware('throttle:favorit');
            Route::delete('/preloved/{prelovedItem}/favorit', [Preloved\FavoritController::class, 'hapus'])->middleware('throttle:favorit');
            Route::post('/preloved', [Preloved\BarangController::class, 'store'])->middleware('throttle:preloved-pasang');
            Route::get('/preloved/{prelovedItem}', [Preloved\BarangController::class, 'show'])->whereNumber('prelovedItem');
            Route::patch('/preloved/{prelovedItem}', [Preloved\BarangController::class, 'update']);
            Route::delete('/preloved/{prelovedItem}', [Preloved\BarangController::class, 'destroy']);
            Route::post('/preloved/{prelovedItem}/terjual', [Preloved\BarangController::class, 'terjual']);
            Route::post('/preloved/{prelovedItem}/lapor', [Preloved\BarangController::class, 'lapor'])->middleware('throttle:preloved-lapor');
            Route::post('/preloved/{prelovedItem}/chat', [Preloved\ChatController::class, 'buka']);

            Route::get('/chat', [Preloved\ChatController::class, 'index']);
            Route::get('/chat/{percakapan}/pesan', [Preloved\ChatController::class, 'pesan']);
            Route::post('/chat/{percakapan}/pesan', [Preloved\ChatController::class, 'kirim'])->middleware('throttle:pesan');
            Route::post('/chat/{percakapan}/baca', [Preloved\ChatController::class, 'baca']);
        });

        // Bank sampah (operator) — data dibatasi ke bank miliknya
        Route::prefix('bs')->middleware('role:bank_sampah')->group(function () {
            Route::get('/dashboard', Bs\DashboardController::class);
            Route::get('/harga', [Bs\HargaController::class, 'index']);
            Route::put('/harga', [Bs\HargaController::class, 'update']);
            Route::get('/nasabah', [Bs\NasabahController::class, 'index'])->middleware('throttle:cari-nasabah');
            Route::get('/setoran', [Bs\SetoranController::class, 'index']);
            Route::post('/setoran', [Bs\SetoranController::class, 'store']);
            Route::post('/setoran/{setoran}/batal', [Bs\SetoranController::class, 'batal'])->whereNumber('setoran');
            Route::get('/penjemputan', [Bs\PenjemputanController::class, 'index']);
            Route::patch('/penjemputan/{penjemputan}', [Bs\PenjemputanController::class, 'update']);
            Route::get('/armada', [Bs\ArmadaController::class, 'index']);
            Route::post('/armada', [Bs\ArmadaController::class, 'store']);
            Route::patch('/armada/{armada}', [Bs\ArmadaController::class, 'update']);
            Route::post('/bentor', [Bs\ArmadaController::class, 'buatBentor']);
            Route::patch('/bentor/{user}/status', [Bs\ArmadaController::class, 'ubahStatusBentor']);
            Route::post('/bentor/{user}/reset-password', [Bs\ResetPasswordController::class, 'bentor'])
                ->whereNumber('user')->middleware('throttle:reset-password');
            Route::post('/nasabah/{warga}/reset-password', [Bs\ResetPasswordController::class, 'nasabah'])
                ->whereNumber('warga')->middleware('throttle:reset-password');
            Route::get('/penarikan', [Bs\PenarikanController::class, 'index']);
            Route::patch('/penarikan/{penarikan}', [Bs\PenarikanController::class, 'update']);
            Route::get('/penjualan-pengepul', [Bs\PenjualanPengepulController::class, 'index']);
            Route::post('/penjualan-pengepul', [Bs\PenjualanPengepulController::class, 'store']);
            Route::get('/stok', [Bs\GudangController::class, 'stok']);
            Route::get('/profil-bank', [Bs\ProfilBankController::class, 'show']);
            Route::patch('/profil-bank', [Bs\ProfilBankController::class, 'update']);
            Route::post('/profil-bank/foto', [Bs\FotoBankController::class, 'simpan'])->middleware('throttle:unggah-foto');
            Route::delete('/profil-bank/foto', [Bs\FotoBankController::class, 'hapus']);
            Route::get('/nasabah/{warga}/buku-tabungan', Bs\BukuTabunganController::class)->whereNumber('warga');
            Route::get('/kas', [Bs\GudangController::class, 'kas']);
            Route::get('/laporan', [Bs\LaporanController::class, 'show']);
            Route::get('/kinerja-bentor', Bs\KinerjaBentorController::class);
        });

        // Bentor
        Route::prefix('bentor')->middleware('role:bentor')->group(function () {
            Route::get('/tugas', [Bentor\TugasController::class, 'index']);
            Route::post('/tugas/{penjemputan}/terima', [Bentor\TugasController::class, 'terima']);
            Route::post('/tugas/{penjemputan}/sampai', [Bentor\TugasController::class, 'sampai']);
            Route::patch('/tugas/{penjemputan}/status', [Bentor\TugasController::class, 'ubahStatus']);
            Route::post('/tugas/{penjemputan}/setoran', [Bentor\TugasController::class, 'catatSetoran']);
            Route::post('/tugas/{penjemputan}/kendala', [Bentor\TugasController::class, 'laporKendala']);
            Route::get('/rekap', Bentor\RekapController::class);
            Route::get('/armada', [Bentor\ArmadaController::class, 'show']);
            Route::patch('/armada/status', [Bentor\ArmadaController::class, 'ubahStatus'])->name('bentor.armada.status');
            Route::post('/lokasi', [Bentor\LokasiController::class, 'simpan'])->middleware('throttle:lokasi');
        });

        // DLH
        Route::prefix('dlh')->middleware('role:dlh')->group(function () {
            Route::get('/peta', Dlh\PetaController::class);
            Route::get('/dashboard', [Dlh\PantauanController::class, 'dashboard']);
            Route::get('/warga', [Dlh\PantauanController::class, 'warga']);
            Route::get('/bentor', [Dlh\PantauanController::class, 'bentor']);
            Route::get('/transaksi', [Dlh\PantauanController::class, 'transaksi']);
            Route::get('/donasi', [Dlh\PantauanController::class, 'donasi']);
            Route::get('/ringkasan', [Dlh\KinerjaController::class, 'ringkasan']);
            Route::get('/kinerja', [Dlh\KinerjaController::class, 'index']);
            Route::get('/kinerja/{bankSampah}/tren', [Dlh\KinerjaController::class, 'tren']);
            Route::get('/preloved', [Dlh\ModerasiController::class, 'index']);
            Route::get('/laporan-preloved', [Dlh\ModerasiController::class, 'laporan']);
            Route::patch('/preloved/{prelovedItem}', [Dlh\ModerasiController::class, 'ubahStatus']);
            Route::delete('/preloved/{prelovedItem}', [Dlh\ModerasiController::class, 'destroy']);

            Route::get('/bank-sampah', [Dlh\BankSampahController::class, 'index']);
            Route::post('/bank-sampah', [Dlh\BankSampahController::class, 'store']);
            Route::patch('/bank-sampah/{bankSampah}', [Dlh\BankSampahController::class, 'update']);
            Route::post('/bank-sampah/{bankSampah}/operator', [Dlh\BankSampahController::class, 'buatOperator']);
            Route::get('/bank-sampah/{bankSampah}/akun', [Dlh\AkunController::class, 'index']);
            Route::patch('/akun/{user}/status', [Dlh\AkunController::class, 'ubahStatus']);

            Route::get('/jenis-sampah', [Dlh\JenisSampahController::class, 'index']);
            Route::post('/jenis-sampah', [Dlh\JenisSampahController::class, 'store']);
            Route::patch('/jenis-sampah/{jenisSampah}', [Dlh\JenisSampahController::class, 'update']);

            Route::get('/berita', [Dlh\BeritaController::class, 'index']);
            Route::post('/berita', [Dlh\BeritaController::class, 'store']);
            Route::patch('/berita/{berita}', [Dlh\BeritaController::class, 'update'])->whereNumber('berita');
            Route::delete('/berita/{berita}', [Dlh\BeritaController::class, 'destroy'])->whereNumber('berita');

            Route::get('/teks-berjalan', [Dlh\TeksBerjalanController::class, 'index']);
            Route::post('/teks-berjalan', [Dlh\TeksBerjalanController::class, 'store']);
            Route::patch('/teks-berjalan/{teksBerjalan}', [Dlh\TeksBerjalanController::class, 'update'])->whereNumber('teksBerjalan');
            Route::delete('/teks-berjalan/{teksBerjalan}', [Dlh\TeksBerjalanController::class, 'destroy'])->whereNumber('teksBerjalan');
        });
    });
});
