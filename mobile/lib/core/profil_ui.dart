import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'config.dart';
import 'foto_profil.dart';
import 'komponen_ui.dart';
import 'logo_aplikasi.dart';
import 'theme.dart';
import 'widgets.dart';

/// Bagian atas halaman profil (warga & pengelola): latar hijau bermotif tapis
/// sampai bilah status, foto profil (atau inisial), nama, label peran, lalu
/// [kartu] yang menumpang di batas bawah latar.
class KepalaProfil extends StatelessWidget {
  const KepalaProfil({
    super.key,
    required this.nama,
    required this.keterangan,
    required this.label,
    required this.kartu,
    this.fotoUrl,
    this.onUbahFoto,
    this.onUbah,
    this.aksi,
    this.logo = false,
  });

  final String nama;
  final String keterangan;
  final List<String> label;
  final Widget kartu;

  /// Foto profil, atau foto bank sampah di beranda pengelola.
  final String? fotoUrl;

  /// Ketuk avatar untuk mengganti foto; menampilkan lencana kamera.
  final VoidCallback? onUbahFoto;
  final VoidCallback? onUbah;

  /// Tombol di kanan atas (mis. lonceng pemberitahuan); menggantikan tombol ubah profil.
  final Widget? aksi;

  /// Tampilkan logo kabupaten bila belum ada foto, bukan inisial nama (untuk beranda).
  final bool logo;

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.paddingOf(context).top;
    final Widget avatar;
    if (logo && fotoUrl == null) {
      avatar = Container(
        width: 60,
        height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: TemaAplikasi.limau, width: 2.5),
        ),
        child: const LogoAplikasi(ukuran: 40),
      );
    } else {
      final foto = FotoProfil(
        nama: nama,
        url: fotoUrl,
        ukuran: 60,
        ikon: logo ? Icons.storefront_rounded : null,
        bingkai: TemaAplikasi.limau,
        tebalBingkai: 2.5,
      );
      avatar = onUbahFoto == null ? foto : FotoProfilUbah(foto: foto, onTap: onUbahFoto!);
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Stack(
        children: [
          Container(
            height: atas + 168,
            decoration: const BoxDecoration(
              color: TemaAplikasi.hijauPekat,
              image: corakTapis,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, atas + 20, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    avatar,
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Nama bank sampah sering panjang: di beranda boleh dua baris
                          Text(
                            nama,
                            maxLines: logo ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white, fontSize: logo ? 18 : 20, fontWeight: FontWeight.w800, height: 1.2),
                          ),
                          Text(
                            keterangan,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 12.5),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final (i, l) in label.indexed)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: i == 0 ? TemaAplikasi.limau : Colors.white.withValues(alpha: .16),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    l,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: i == 0 ? TemaAplikasi.hijauPekat : Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (aksi != null)
                      aksi!
                    else if (onUbah != null)
                      Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: 'Ubah profil',
                          onPressed: onUbah,
                          icon: const Icon(Icons.edit_outlined, color: TemaAplikasi.hijauPekat),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: TemaAplikasi.garisHijau),
                    boxShadow: [
                      BoxShadow(color: TemaAplikasi.hijauPekat.withValues(alpha: .12), blurRadius: 22, offset: const Offset(0, 10)),
                    ],
                  ),
                  child: Padding(padding: const EdgeInsets.all(16), child: kartu),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Kelompok menu pengaturan dengan judul kecil di atas kartu.
class GrupPengaturan extends StatelessWidget {
  const GrupPengaturan(this.judul, this.butir, {super.key});

  final String judul;
  final List<ButirPengaturan> butir;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            judul.toUpperCase(),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .6, color: TemaAplikasi.redup),
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (i, b) in butir.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 64),
                b,
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class ButirPengaturan extends StatelessWidget {
  const ButirPengaturan(this.ikon, this.judul, {super.key, this.keterangan, this.onTap, this.bahaya = false, this.lencana});

  final IconData ikon;
  final String judul;
  final String? keterangan;
  final VoidCallback? onTap;
  final bool bahaya;

  /// Angka kecil di kanan, mis. jumlah penarikan yang menunggu.
  final int? lencana;

  @override
  Widget build(BuildContext context) {
    final warna = bahaya ? Theme.of(context).colorScheme.error : TemaAplikasi.hijau;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: bahaya ? warna.withValues(alpha: .1) : TemaAplikasi.hijauLembut,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(ikon, size: 20, color: warna),
      ),
      title: Text(
        judul,
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: bahaya ? warna : null),
      ),
      subtitle: keterangan == null ? null : Text(keterangan!, style: const TextStyle(fontSize: 12)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if ((lencana ?? 0) > 0)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: TemaAplikasi.kuningTua, borderRadius: BorderRadius.circular(10)),
              child: Text('$lencana', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
            ),
          if (onTap != null && !bahaya) const Icon(Icons.chevron_right, color: TemaAplikasi.redup),
        ],
      ),
    );
  }
}

/// Tombol keluar dalam kartu sendiri, lalu versi aplikasi di bawahnya.
class KakiProfil extends StatelessWidget {
  const KakiProfil({super.key, required this.onKeluar});

  final Future<void> Function() onKeluar;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 22),
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ButirPengaturan(
          Icons.logout,
          'Keluar',
          bahaya: true,
          onTap: () async {
            if (await konfirmasi(context, 'Keluar?', 'Kamu perlu masuk lagi untuk memakai aplikasi.', ya: 'Keluar')) {
              await onKeluar();
            }
          },
        ),
      ),
      const SizedBox(height: 18),
      const Text(
        'Bank Sampah Tubaba · versi $versiAplikasi\nDLH Kabupaten Tulang Bawang Barat',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11.5, height: 1.5, color: TemaAplikasi.redup),
      ),
    ],
  );
}

/// Satu angka ringkas di kartu profil, mis. jumlah nasabah.
class AngkaProfil extends StatelessWidget {
  const AngkaProfil({super.key, required this.label, required this.nilai, this.penting = false});

  final String label;
  final String nilai;
  final bool penting;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          nilai,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: penting ? TemaAplikasi.kuningTua : TemaAplikasi.hijauPekat,
          ),
        ),
      ),
      Text(label, style: const TextStyle(fontSize: 11, color: TemaAplikasi.redup)),
    ],
  );
}
