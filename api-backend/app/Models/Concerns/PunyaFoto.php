<?php

namespace App\Models\Concerns;

use Illuminate\Support\Facades\Storage;

/**
 * Model yang punya satu foto (kolom foto_path): pengguna dan bank sampah.
 */
trait PunyaFoto
{
    /** URL publik foto, atau null bila belum ada (atau kolomnya tidak ikut dipilih). */
    public function fotoUrl(): ?string
    {
        $path = $this->getAttribute('foto_path');

        return $path ? Storage::disk(config('filesystems.upload_disk'))->url($path) : null;
    }
}
