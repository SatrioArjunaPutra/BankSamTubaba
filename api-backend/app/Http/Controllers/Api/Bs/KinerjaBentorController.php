<?php

namespace App\Http\Controllers\Api\Bs;

use App\Http\Controllers\Controller;
use App\Http\Requests\Bs\KinerjaBentorRequest;
use App\Models\Armada;
use App\Services\KinerjaBentorService;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;

/**
 * Kinerja tiap bentor bank sampah ini dalam satu bulan (WIB), seperti
 * dasbor armada: jemput selesai, berat, ketepatan tiba, kecepatan menerima
 * tugas, dan nilai warga. Urut dari yang paling banyak menjemput.
 */
class KinerjaBentorController extends Controller
{
    public function __invoke(KinerjaBentorRequest $request, KinerjaBentorService $kinerja): JsonResponse
    {
        $bulan = CarbonImmutable::createFromFormat('Y-m', $request->validated('bulan') ?? now('Asia/Jakarta')->format('Y-m'), 'Asia/Jakarta');
        $armada = Armada::milik($request->user())->with('driver:id,name,foto_path')->orderBy('plat_nomor')->get();
        $angka = $kinerja->untukArmada($armada->modelKeys(), $bulan->startOfMonth(), $bulan->endOfMonth());

        $daftar = $armada
            ->map(fn (Armada $a) => [
                'armada_id' => $a->id,
                'plat_nomor' => $a->plat_nomor,
                'status' => $a->status->value,
                'driver' => $a->driver ? ['id' => $a->driver->id, 'name' => $a->driver->name, 'foto_url' => $a->driver->fotoUrl()] : null,
                ...$angka[$a->id],
            ])
            ->sortByDesc('jemput_selesai')
            ->values();

        return $this->sukses('Kinerja bentor berhasil dimuat.', [
            'bulan' => $bulan->format('Y-m'),
            'toleransi_tepat_waktu_menit' => KinerjaBentorService::TOLERANSI_TEPAT_WAKTU_MENIT,
            'bentor' => $daftar,
        ]);
    }
}
