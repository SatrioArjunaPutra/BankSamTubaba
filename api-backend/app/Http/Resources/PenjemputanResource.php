<?php

namespace App\Http\Resources;

use App\Enums\UserRole;
use App\Models\Penjemputan;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Support\Facades\Storage;

/**
 * @mixin Penjemputan
 */
class PenjemputanResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'bank_sampah_id' => $this->bank_sampah_id,
            // Nomor publik bank sampah: jalan cadangan bagi warga selain chat dengan bentor
            'bank_sampah' => $this->whenLoaded('bankSampah', fn () => $this->bankSampah ? [
                ...RingkasBankSampah::dari($this->bankSampah),
                'no_hp_publik' => $this->bankSampah->no_hp_publik,
            ] : null),
            'warga_id' => $this->warga_id,
            // Kontak warga hanya untuk operator & bentor yang menjemput
            'warga' => $this->whenLoaded('warga', fn () => [
                'id' => $this->warga->id,
                'name' => $this->warga->name,
                'phone' => $this->warga->phone,
                'foto_url' => $this->warga->fotoUrl(),
            ]),
            'armada_id' => $this->armada_id,
            'armada' => $this->whenLoaded('armada', fn () => $this->armada ? [
                'id' => $this->armada->id,
                'plat_nomor' => $this->armada->plat_nomor,
                // Nomor pribadi bentor tidak diberikan ke warga; warga memakai chat penjemputan
                'driver' => $this->armada->relationLoaded('driver') ? [
                    'id' => $this->armada->driver->id,
                    'name' => $this->armada->driver->name,
                    'foto_url' => $this->armada->driver->fotoUrl(),
                    ...($request->user()?->hasRole(UserRole::Warga) ? [] : ['phone' => $this->armada->driver->phone]),
                ] : null,
            ] : null),
            'alamat' => $this->alamat,
            'lat' => $this->lat,
            'lng' => $this->lng,
            'perkiraan_kg' => $this->perkiraan_kg !== null ? (float) $this->perkiraan_kg : null,
            'catatan' => $this->catatan,
            'foto_url' => $this->foto_path ? Storage::disk(config('filesystems.upload_disk'))->url($this->foto_path) : null,
            'foto_bukti_url' => $this->foto_bukti_path ? Storage::disk(config('filesystems.upload_disk'))->url($this->foto_bukti_path) : null,
            'status' => $this->status->value,
            'alasan_tolak' => $this->alasan_tolak,
            // Kendala terakhir dari bentor, ditampilkan saat penjemputan perlu dijadwalkan ulang
            'kendala' => $this->kendala_at ? [
                'alasan' => $this->kendala_alasan?->value,
                'label' => $this->kendala_alasan?->label(),
                'catatan' => $this->kendala_catatan,
                'at' => $this->kendala_at->toIso8601String(),
            ] : null,
            'penilaian' => $this->dinilai_at ? [
                'rating' => $this->rating,
                'ulasan' => $this->ulasan,
                'at' => $this->dinilai_at->toIso8601String(),
            ] : null,
            // Hanya di daftar penjemputan warga dan daftar tugas bentor: pesan lawan bicara yang belum dibaca
            'pesan_belum_dibaca' => $this->when(
                array_key_exists('pesan_belum_dibaca', $this->resource->getAttributes()),
                fn () => (int) $this->pesan_belum_dibaca,
            ),
            // Hanya di daftar penjemputan warga dan daftar tugas bentor: pratinjau chat
            'pesan_terakhir' => $this->whenLoaded('pesanTerakhir', fn () => $this->pesanTerakhir ? [
                'isi' => $this->pesanTerakhir->isi,
                'milik_saya' => (int) $this->pesanTerakhir->pengirim_id === (int) $request->user()?->id,
                'dikirim_at' => $this->pesanTerakhir->created_at?->toIso8601String(),
            ] : null),
            'jadwal_at' => $this->jadwal_at?->toIso8601String(),
            'dijadwalkan_at' => $this->dijadwalkan_at?->toIso8601String(),
            'diterima_at' => $this->diterima_at?->toIso8601String(),
            'sampai_at' => $this->sampai_at?->toIso8601String(),
            // Hasil timbang untuk riwayat bentor (setoran batal tidak ikut)
            'setoran' => $this->whenLoaded('setoran', fn () => $this->setoran ? [
                'tipe' => $this->setoran->tipe->value,
                'total_kg' => (float) $this->setoran->total_kg,
                'total_nilai' => (float) $this->setoran->total_nilai,
            ] : null),
            'diambil_at' => $this->diambil_at?->toIso8601String(),
            'selesai_at' => $this->selesai_at?->toIso8601String(),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
