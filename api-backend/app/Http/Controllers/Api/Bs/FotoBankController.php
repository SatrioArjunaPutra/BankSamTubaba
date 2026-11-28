<?php

namespace App\Http\Controllers\Api\Bs;

use App\Http\Controllers\Controller;
use App\Http\Requests\UnggahFotoRequest;
use App\Http\Resources\BankSampahResource;
use App\Services\FotoProfilService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Foto bank sampah milik pengelola, tampil ke warga di daftar dan detail bank
 * sampah seperti foto toko. Hanya bank tempat pengelola bertugas.
 */
class FotoBankController extends Controller
{
    public function simpan(UnggahFotoRequest $request, FotoProfilService $foto): JsonResponse
    {
        $bank = $foto->ganti($request->user()->bankSampah, $request->file('foto'), 'foto-bank');

        return $this->sukses('Foto bank sampah diperbarui.', new BankSampahResource($bank));
    }

    public function hapus(Request $request, FotoProfilService $foto): JsonResponse
    {
        $bank = $foto->hapus($request->user()->bankSampah);

        return $this->sukses('Foto bank sampah dihapus.', new BankSampahResource($bank));
    }
}
