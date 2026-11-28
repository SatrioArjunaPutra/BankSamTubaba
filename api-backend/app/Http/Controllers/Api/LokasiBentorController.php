<?php

namespace App\Http\Controllers\Api;

use App\Enums\StatusPenjemputan;
use App\Enums\UserRole;
use App\Http\Controllers\Controller;
use App\Models\Penjemputan;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Posisi bentor untuk satu penjemputan, hanya saat statusnya menuju.
 * Warga pemilik penjemputan dan pengelola bank itu saja; selain itu 404.
 */
class LokasiBentorController extends Controller
{
    public function __invoke(Request $request, Penjemputan $penjemputan): JsonResponse
    {
        $user = $request->user();
        $boleh = ($user->hasRole(UserRole::Warga) && (int) $penjemputan->warga_id === $user->id)
            || ($user->hasRole(UserRole::BankSampah) && $penjemputan->dimilikiOleh($user));
        abort_unless($boleh, 404);

        $tujuan = ['lat' => (float) $penjemputan->lat, 'lng' => (float) $penjemputan->lng];
        $armada = $penjemputan->status === StatusPenjemputan::Menuju ? $penjemputan->armada : null;
        // Bentor sudah tiba di lokasi warga (tetap menuju sampai sampah diambil)
        $sampaiAt = $penjemputan->sampai_at?->toIso8601String();

        if (! $armada || $armada->lokasi_at === null) {
            return $this->sukses('Lokasi bentor belum tersedia.', [
                'dibagikan' => false,
                'status' => $penjemputan->status->value,
                'sampai_at' => $sampaiAt,
                'tujuan' => $tujuan,
            ]);
        }

        return $this->sukses('Lokasi bentor berhasil dimuat.', [
            'dibagikan' => true,
            'status' => $penjemputan->status->value,
            'lat' => $armada->lat_terakhir,
            'lng' => $armada->lng_terakhir,
            'diperbarui_at' => $armada->lokasi_at->toIso8601String(),
            'basi' => $armada->lokasiBasi(),
            'sampai_at' => $sampaiAt,
            'tujuan' => $tujuan,
            'bentor' => $armada->driver?->name,
            'bentor_foto_url' => $armada->driver?->fotoUrl(),
            'plat_nomor' => $armada->plat_nomor,
        ]);
    }
}
