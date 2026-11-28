import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/komponen_ui.dart';
import '../../core/logo_aplikasi.dart';
import '../../core/models/user.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_controller.dart';

typedef _Tanya = (String tanya, String jawab);

const _tanyaWarga = <_Tanya>[
  (
    'Bagaimana cara menabung sampah?',
    'Pilah sampah dari rumah, lalu bawa ke bank sampah atau minta dijemput. Petugas menimbang tiap jenis sampah, '
        'dan nilainya langsung masuk ke saldomu di bank sampah itu.',
  ),
  (
    'Kenapa saldoku terpisah per bank sampah?',
    'Setiap bank sampah mengelola tabungan nasabahnya sendiri. Saldo di satu bank sampah ditarik di bank sampah itu juga.',
  ),
  (
    'Bagaimana cara menarik saldo?',
    'Ketuk Tarik saldo, pilih bank sampah, isi jumlahnya, lalu konfirmasi dengan password. Pengelola akan memeriksa '
        'permintaanmu. Saldo baru dipotong saat disetujui, dan uangnya kamu ambil tunai di bank sampah.',
  ),
  (
    'Apa bedanya setor jual dan donasi?',
    'Setor jual menambah saldomu sesuai harga per kg. Donasi berarti sampahnya kamu berikan ke bank sampah tanpa '
        'menambah saldo, tetapi tetap tercatat sebagai kontribusimu.',
  ),
  (
    'Bagaimana cara minta jemput?',
    'Ketuk tombol Jemput di tengah bawah, pilih bank sampah, lalu tandai lokasi di peta. Setelah bank sampah '
        'menjadwalkan bentor, kamu bisa chat bentor dan melacaknya saat menuju rumahmu.',
  ),
  (
    'Bentor belum datang sesuai jadwal?',
    'Buka Jemputan dan chat bentor dari kartu penjemputan, atau telepon nomor bank sampah. Bila bentor terkendala, '
        'bank sampah akan menjadwalkan ulang penjemputanmu.',
  ),
  (
    'Bagaimana jual barang preloved?',
    'Buka tab Preloved lalu ketuk Jual barang. Transaksi memakai COD: kamu dan pembeli bertemu langsung dan membayar '
        'di tempat. Jangan pernah mentransfer uang sebelum barang diterima.',
  ),
  (
    'Lupa password?',
    'Minta pengelola bank sampah tempatmu menabung untuk mereset password. Kamu akan diberi password sementara '
        'dan diminta menggantinya saat masuk.',
  ),
];

const _tanyaPengelola = <_Tanya>[
  (
    'Bagaimana mencatat setoran?',
    'Ketuk Catat setoran di tengah bawah, pilih warga, isi berat tiap jenis sampah, lalu simpan. Untuk setoran jual, '
        'saldo nasabah bertambah otomatis sesuai harga bank sampahmu.',
  ),
  (
    'Salah mencatat setoran?',
    'Buka Riwayat setoran, pilih setorannya, lalu Batalkan dengan alasan. Nilainya dikurangkan dari saldo nasabah '
        'bila saldonya masih cukup. Setelah itu catat ulang setoran yang benar.',
  ),
  (
    'Bagaimana menugaskan bentor?',
    'Permintaan baru muncul di tab Jemput. Ketuk Tugaskan: aplikasi menyarankan bentor yang siaga dan paling dekat. '
        'Bentor menerima tugas di aplikasinya, dan kamu bisa memantaunya di Peta armada.',
  ),
  (
    'Bentor belum menerima tugas?',
    'Tugas itu berlabel "Belum diterima". Kabari bentor lewat WhatsApp dari kartu tugas, atau alihkan ke bentor lain.',
  ),
  (
    'Bagaimana menyetujui penarikan saldo?',
    'Buka Kelola lalu Penarikan saldo. Periksa saldo nasabah, serahkan uang tunainya, lalu ketuk Setujui. '
        'Saldo dipotong saat disetujui.',
  ),
  (
    'Mengubah harga sampah?',
    'Buka Kelola lalu Atur harga. Harga baru berlaku untuk setoran berikutnya; setoran lama tetap memakai harga saat itu.',
  ),
  (
    'Menjual sampah ke pengepul?',
    'Buka Kelola lalu Jual ke pengepul. Stok gudang berkurang dan uang masuk tercatat di Buku kas.',
  ),
  (
    'Mengganti foto dan info bank sampah?',
    'Buka Kelola lalu Profil bank sampah untuk mengganti foto depan, nomor WhatsApp, jam buka, dan alamat. '
        'Nama, wilayah, dan titik peta diatur DLH.',
  ),
];

/// Pusat bantuan warga dan pengelola: pertanyaan yang sering diajukan dan arah bantuan lanjutan.
class PusatBantuanPage extends ConsumerWidget {
  const PusatBantuanPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final peran = ref.watch(authProvider).value?.role;
    final warga = peran == Role.warga;
    final daftar = warga ? _tanyaWarga : _tanyaPengelola;
    return Scaffold(
      appBar: AppBar(title: const Text('Pusat bantuan')),
      body: ListView(
        padding: paddingAman(context, dasar: const EdgeInsets.fromLTRB(16, 8, 16, 24)),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: kainTubaba.copyWith(borderRadius: BorderRadius.circular(22)),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Ada yang bisa dibantu?', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                      SizedBox(height: 4),
                      Text(
                        'Jawaban singkat untuk pertanyaan yang paling sering ditanyakan.',
                        style: TextStyle(color: Color(0xD9FFFFFF), fontSize: 12.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), shape: BoxShape.circle),
                  child: const Icon(Icons.support_agent_rounded, color: TemaAplikasi.limau, size: 28),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (final (tanya, jawab) in daftar)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                leading: const Icon(Icons.help_outline_rounded, color: TemaAplikasi.hijau),
                title: Text(tanya, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(jawab, style: const TextStyle(height: 1.45))],
              ),
            ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
              leading: const Icon(Icons.forum_outlined, color: TemaAplikasi.hijau),
              title: const Text('Masih butuh bantuan?', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(
                warga
                    ? 'Hubungi pengelola bank sampah tempatmu menabung. Nomor WhatsApp-nya ada di halaman bank sampah.'
                    : 'Untuk akun, data bank sampah, dan jenis sampah, hubungi DLH Kabupaten Tulang Bawang Barat.',
                style: const TextStyle(height: 1.4),
              ),
              trailing: warga ? const Icon(Icons.chevron_right) : null,
              onTap: warga ? () => context.push('/warga/cari') : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tentang aplikasi: versi, pengelola layanan, dan tautan kebijakan.
class TentangAplikasiPage extends StatelessWidget {
  const TentangAplikasiPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tentang aplikasi')),
        body: ListView(
          padding: paddingAman(context, dasar: const EdgeInsets.fromLTRB(20, 12, 20, 24)),
          children: [
            Center(
              child: Container(
                width: 96,
                height: 96,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: TemaAplikasi.garisHijau, width: 1.5),
                  boxShadow: [BoxShadow(color: TemaAplikasi.hijauPekat.withValues(alpha: .1), blurRadius: 20, offset: const Offset(0, 10))],
                ),
                child: const LogoAplikasi(ukuran: 64),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Bank Sampah Tubaba',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const Text(
              'Versi $versiAplikasi',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: TemaAplikasi.hijau),
            ),
            const SizedBox(height: 14),
            const Text(
              'Aplikasi tabungan sampah untuk warga Kabupaten Tulang Bawang Barat: setor dan donasi sampah, '
              'minta jemput dengan bentor, tarik saldo, serta jual-beli barang preloved antarwarga.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, height: 1.5, color: TemaAplikasi.redup),
            ),
            const SizedBox(height: 20),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  const ListTile(
                    leading: Icon(Icons.account_balance_outlined, color: TemaAplikasi.hijau),
                    title: Text('Pengelola layanan', style: TextStyle(fontSize: 12.5, color: TemaAplikasi.redup)),
                    subtitle: Text(
                      'Dinas Lingkungan Hidup Kabupaten Tulang Bawang Barat',
                      style: TextStyle(fontWeight: FontWeight.w700, color: TemaAplikasi.teks),
                    ),
                  ),
                  const Divider(height: 1, indent: 56),
                  ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined, color: TemaAplikasi.hijau),
                    title: const Text('Kebijakan privasi', style: TextStyle(fontWeight: FontWeight.w700)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/akun/privasi'),
                  ),
                  const Divider(height: 1, indent: 56),
                  ListTile(
                    leading: const Icon(Icons.description_outlined, color: TemaAplikasi.hijau),
                    title: const Text('Lisensi perangkat lunak', style: TextStyle(fontWeight: FontWeight.w700)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'Bank Sampah Tubaba',
                      applicationVersion: versiAplikasi,
                      applicationIcon: const Padding(padding: EdgeInsets.all(8), child: LogoAplikasi(ukuran: 48)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Peta © OpenStreetMap contributors dan Esri.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: TemaAplikasi.redup),
            ),
          ],
        ),
      );
}
