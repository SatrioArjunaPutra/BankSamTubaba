<?php

namespace App\Http\Resources;

use App\Models\JenisSampah;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin JenisSampah
 */
class JenisSampahResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'nama' => $this->nama,
            'satuan' => $this->satuan,
            'panduan' => $this->panduan,
            'is_aktif' => $this->is_aktif,
        ];
    }
}
