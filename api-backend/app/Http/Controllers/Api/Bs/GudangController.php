<?php

namespace App\Http\Controllers\Api\Bs;

use App\Http\Controllers\Controller;
use App\Services\GudangService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Stok gudang dan buku kas bank sampah milik pengelola yang login.
 */
class GudangController extends Controller
{
    public function stok(Request $request, GudangService $gudang): JsonResponse
    {
        $stok = $gudang->stok($request->user()->bank_sampah_id);

        return $this->sukses('Stok gudang berhasil dimuat.', [
            'jenis' => $stok,
            'total_stok_kg' => round(array_sum(array_column($stok, 'stok_kg')), 2),
        ]);
    }

    public function kas(Request $request, GudangService $gudang): JsonResponse
    {
        $request->validate(['bulan' => ['nullable', 'date_format:Y-m']], [], ['bulan' => 'bulan']);
        $bulan = $request->input('bulan') ?? now('Asia/Jakarta')->format('Y-m');

        return $this->sukses('Buku kas berhasil dimuat.', $gudang->kas($request->user()->bank_sampah_id, $bulan));
    }
}
