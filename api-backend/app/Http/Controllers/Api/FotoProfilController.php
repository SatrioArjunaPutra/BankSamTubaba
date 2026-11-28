<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\UnggahFotoRequest;
use App\Http\Resources\UserResource;
use App\Services\FotoProfilService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Foto profil pengguna yang sedang masuk (semua peran), seperti foto akun di
 * aplikasi layanan: tampil di chat, daftar nasabah, dan kartu bentor.
 */
class FotoProfilController extends Controller
{
    public function simpan(UnggahFotoRequest $request, FotoProfilService $foto): JsonResponse
    {
        $user = $foto->ganti($request->user(), $request->file('foto'), 'foto-profil');

        return $this->sukses('Foto profil diperbarui.', new UserResource($user->load('bankSampah')));
    }

    public function hapus(Request $request, FotoProfilService $foto): JsonResponse
    {
        $user = $foto->hapus($request->user());

        return $this->sukses('Foto profil dihapus.', new UserResource($user->load('bankSampah')));
    }
}
