<?php

namespace App\Http\Controllers\Api\Bentor;

use App\Enums\StatusArmada;
use App\Http\Controllers\Controller;
use App\Http\Requests\Bentor\BagikanLokasiRequest;
use Illuminate\Http\JsonResponse;

/**
 * Bentor membagikan posisinya selama online (siaga atau bertugas), seperti
 * aplikasi driver. Bank sampahnya memakai posisi ini untuk peta armada dan
 * penugasan; warga hanya melihatnya saat bentor menuju rumahnya. Saat
 * istirahat lokasi ditolak dan posisi lama dihapus.
 */
class LokasiController extends Controller
{
    public function simpan(BagikanLokasiRequest $request): JsonResponse
    {
        $armada = $request->user()->armada;
        abort_unless($armada, 404);

        if ($armada->status === StatusArmada::Nonaktif) {
            $armada->hapusLokasi();

            return response()->json([
                'status' => 'gagal',
                'pesan' => 'Lokasi tidak dibagikan saat istirahat.',
            ], 422);
        }

        $armada->forceFill([
            'lat_terakhir' => $request->validated('lat'),
            'lng_terakhir' => $request->validated('lng'),
            'lokasi_at' => now(),
        ])->save();

        return $this->sukses('Lokasi dibagikan.');
    }
}
