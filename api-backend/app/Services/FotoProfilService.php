<?php

namespace App\Services;

use App\Support\GambarAman;
use Illuminate\Contracts\Filesystem\Filesystem;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Throwable;

/**
 * Foto profil pengguna dan foto bank sampah. Disimpan bersih dari metadata
 * dan kecil (sisi terpanjang 512 px) karena hanya tampil sebagai avatar dan
 * sampul. Foto lama dihapus setelah yang baru tersimpan.
 */
class FotoProfilService
{
    public const SISI_FOTO = 512;

    /**
     * @template T of Model
     *
     * @param  T  $pemilik  model dengan kolom foto_path
     * @return T
     */
    public function ganti(Model $pemilik, UploadedFile $foto, string $folder): Model
    {
        $baru = GambarAman::simpan($foto, $folder, 'foto', self::SISI_FOTO);
        $lama = $pemilik->getAttribute('foto_path');

        try {
            $pemilik->forceFill(['foto_path' => $baru])->save();
        } catch (Throwable $e) {
            $this->disk()->delete($baru);

            throw $e;
        }

        if ($lama) {
            $this->disk()->delete($lama);
        }

        return $pemilik;
    }

    /**
     * @template T of Model
     *
     * @param  T  $pemilik
     * @return T
     */
    public function hapus(Model $pemilik): Model
    {
        $lama = $pemilik->getAttribute('foto_path');
        if ($lama) {
            $pemilik->forceFill(['foto_path' => null])->save();
            $this->disk()->delete($lama);
        }

        return $pemilik;
    }

    private function disk(): Filesystem
    {
        return Storage::disk(config('filesystems.upload_disk'));
    }
}
