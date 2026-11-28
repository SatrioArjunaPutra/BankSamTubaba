<?php

namespace App\Enums;

/**
 * Alasan bentor tidak bisa menyelesaikan penjemputan. Penjemputan kembali
 * diajukan agar bank sampah bisa menjadwalkan ulang.
 */
enum AlasanKendala: string
{
    case WargaTidakAda = 'warga_tidak_ada';
    case AlamatTidakDitemukan = 'alamat_tidak_ditemukan';
    case SampahTidakAda = 'sampah_tidak_ada';
    case KendaraanBermasalah = 'kendaraan_bermasalah';
    case Lainnya = 'lainnya';

    public function label(): string
    {
        return match ($this) {
            self::WargaTidakAda => 'Warga tidak ada di tempat',
            self::AlamatTidakDitemukan => 'Alamat tidak ditemukan',
            self::SampahTidakAda => 'Sampah tidak tersedia',
            self::KendaraanBermasalah => 'Kendaraan bermasalah',
            self::Lainnya => 'Kendala lain',
        };
    }
}
