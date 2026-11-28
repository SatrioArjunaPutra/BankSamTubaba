<?php

namespace Database\Seeders;

use App\Models\JenisSampah;
use Illuminate\Database\Seeder;

/**
 * Master jenis sampah default. Aman dijalankan ulang dan dipakai juga di
 * production (jenis yang sudah ada tidak diubah).
 */
class JenisSampahSeeder extends Seeder
{
    public const DEFAULT = ['Plastik', 'Kardus', 'Kertas', 'Logam', 'Botol Kaca', 'Minyak Jelantah'];

    /** Teks awal panduan pilah; DLH bisa mengubahnya dari web. */
    public const PANDUAN = [
        'Plastik' => 'Diterima: botol minuman, gelas plastik, kemasan sabun atau sampo, kantong plastik bersih. Kosongkan, bilas, lalu keringkan. Tidak diterima: plastik berminyak atau masih ada sisa makanan.',
        'Kardus' => 'Diterima: kardus bekas kemasan dan karton tebal. Lipat rata dan simpan di tempat kering. Tidak diterima: kardus basah, berjamur, atau terkena minyak.',
        'Kertas' => 'Diterima: kertas HVS, koran, majalah, dan buku bekas. Pisahkan dari plastik sampul. Tidak diterima: tisu bekas, kertas basah, atau kertas berlapis lilin.',
        'Logam' => 'Diterima: kaleng minuman dan makanan, besi, serta aluminium bekas. Bilas kaleng dari sisa isinya. Ikat atau bungkus bagian yang tajam agar aman dibawa.',
        'Botol Kaca' => 'Diterima: botol kecap, sirup, dan minuman. Kosongkan, bilas, dan lepas tutupnya. Tidak diterima: kaca pecah, cermin, atau bola lampu.',
        'Minyak Jelantah' => 'Diterima: minyak goreng bekas pakai. Dinginkan, saring dari sisa makanan, lalu simpan di botol atau jeriken bertutup rapat. Jangan dicampur air atau oli.',
    ];

    public function run(): void
    {
        foreach (self::DEFAULT as $nama) {
            JenisSampah::firstOrCreate(['nama' => $nama], ['satuan' => 'kg', 'is_aktif' => true, 'panduan' => self::PANDUAN[$nama] ?? null]);
        }
    }
}
