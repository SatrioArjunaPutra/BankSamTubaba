<?php

namespace App\Http\Controllers\Api\Bs;

use App\Http\Controllers\Controller;
use App\Http\Requests\Bs\UbahProfilBankRequest;
use App\Http\Resources\BankSampahResource;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Informasi layanan bank sampah milik pengelola: nomor HP publik (dipakai
 * warga untuk menelepon), jam buka, dan alamat.
 */
class ProfilBankController extends Controller
{
    public function show(Request $request): JsonResponse
    {
        return $this->sukses('Profil bank sampah berhasil dimuat.', new BankSampahResource($request->user()->bankSampah));
    }

    public function update(UbahProfilBankRequest $request): JsonResponse
    {
        $bank = $request->user()->bankSampah;
        $bank->update($request->validated());

        return $this->sukses('Profil bank sampah diperbarui.', new BankSampahResource($bank));
    }
}
