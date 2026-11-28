import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, SystemUiOverlayStyle;
import 'package:image_picker/image_picker.dart';

import 'theme.dart';
import 'widgets.dart';

/// Pasangan warna latar dan huruf inisial. Tetap di palet aplikasi (hijau,
/// limau, kuning tua) dan dipilih dari nama, jadi orang yang sama selalu
/// mendapat warna yang sama.
const _paletInisial = [
  (Color(0xFFEAF7EE), Color(0xFF0E3B26)),
  (Color(0xFFECFCCB), Color(0xFF3F6212)),
  (Color(0xFFFEF3C7), Color(0xFF92400E)),
  (Color(0xFFD5EBDC), Color(0xFF15803D)),
];

/// Dua huruf depan dari dua kata pertama ("Siti Aminah" → "SA"), satu huruf
/// bila namanya satu kata.
String inisialNama(String? nama) {
  final kata = (nama ?? '').trim().split(RegExp(r'\s+')).where((k) => k.isNotEmpty).toList();
  if (kata.isEmpty) return '?';
  final pertama = kata.first.characters.first.toUpperCase();
  return kata.length == 1 ? pertama : pertama + kata[1].characters.first.toUpperCase();
}

/// Avatar bulat: foto bila ada, inisial nama berwarna bila belum ada atau
/// gagal dimuat. Foto muncul perlahan di atas inisial setelah selesai dimuat.
class FotoProfil extends StatelessWidget {
  const FotoProfil({
    super.key,
    required this.nama,
    this.url,
    this.gambar,
    this.ukuran = 40,
    this.ikon,
    this.bingkai,
    this.tebalBingkai = 2,
  });

  final String? nama;
  final String? url;

  /// Gambar lokal (pratinjau sebelum diunggah); menggantikan [url].
  final ImageProvider? gambar;
  final double ukuran;

  /// Pengganti inisial, mis. ikon toko untuk bank sampah tanpa foto.
  final IconData? ikon;

  /// Garis tepi, mis. putih atau limau di atas latar hijau.
  final Color? bingkai;
  final double tebalBingkai;

  @override
  Widget build(BuildContext context) {
    final n = (nama ?? '').trim();
    final (latar, huruf) = _paletInisial[n.codeUnits.fold(0, (a, b) => a + b) % _paletInisial.length];
    final cadangan = Container(
      color: latar,
      alignment: Alignment.center,
      child: ikon != null
          ? Icon(ikon, size: ukuran * .5, color: huruf)
          : Text(
              inisialNama(n),
              maxLines: 1,
              style: TextStyle(fontSize: ukuran * .38, fontWeight: FontWeight.w800, color: huruf, height: 1),
            ),
    );

    final sumber = gambar ??
        (url == null
            ? null
            : ResizeImage.resizeIfNeeded((ukuran * MediaQuery.devicePixelRatioOf(context)).round(), null, NetworkImage(url!)));
    final isi = sumber == null
        ? cadangan
        : Stack(
            fit: StackFit.expand,
            children: [
              cadangan,
              Image(
                image: sumber,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
                frameBuilder: (_, foto, bingkai, sinkron) => sinkron
                    ? foto
                    : AnimatedOpacity(
                        opacity: bingkai == null ? 0 : 1,
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOut,
                        child: foto,
                      ),
              ),
            ],
          );

    return Semantics(
      label: n.isEmpty ? 'Foto profil' : 'Foto $n',
      image: true,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: ukuran,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: bingkai == null ? null : Border.all(color: bingkai!, width: tebalBingkai),
          ),
          child: ClipOval(child: isi),
        ),
      ),
    );
  }
}

/// Gambar kecil bank sampah di daftar: foto depan bila ada, ikon toko bila belum.
class FotoBank extends StatelessWidget {
  const FotoBank({super.key, this.url, this.ukuran = 44, this.redup = false});

  final String? url;
  final double ukuran;

  /// Tampilan pudar, mis. saldo Rp 0.
  final bool redup;

  @override
  Widget build(BuildContext context) {
    final ikon = Container(
      color: redup ? TemaAplikasi.latar : TemaAplikasi.hijauLembut,
      alignment: Alignment.center,
      child: Icon(Icons.storefront_outlined, size: ukuran * .5, color: redup ? TemaAplikasi.redup : TemaAplikasi.hijau),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(ukuran * .3),
      child: SizedBox.square(
        dimension: ukuran,
        child: url == null
            ? ikon
            : Opacity(
                opacity: redup ? .6 : 1,
                child: Image(
                  image: ResizeImage.resizeIfNeeded((ukuran * MediaQuery.devicePixelRatioOf(context)).round(), null, NetworkImage(url!)),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ikon,
                  loadingBuilder: (_, gambar, progres) => progres == null ? gambar : ikon,
                ),
              ),
      ),
    );
  }
}

/// Avatar yang bisa diketuk untuk mengganti foto, dengan lencana kamera kecil.
class FotoProfilUbah extends StatelessWidget {
  const FotoProfilUbah({super.key, required this.foto, required this.onTap, this.label = 'Ganti foto profil'});

  final FotoProfil foto;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final lencana = (foto.ukuran * .36).clamp(20.0, 30.0);
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox.square(
          dimension: foto.ukuran,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              foto,
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: lencana,
                  height: lencana,
                  decoration: BoxDecoration(
                    color: TemaAplikasi.limau,
                    shape: BoxShape.circle,
                    border: Border.all(color: TemaAplikasi.hijauPekat, width: 2),
                  ),
                  child: Icon(Icons.photo_camera_rounded, size: lencana * .55, color: TemaAplikasi.hijauPekat),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pemilih foto aplikasi; diganti di test agar tidak memanggil kamera/galeri.
Future<XFile?> Function(ImageSource sumber, {required bool depan}) ambilFoto = _ambilFotoPerangkat;

Future<XFile?> _ambilFotoPerangkat(ImageSource sumber, {required bool depan}) => ImagePicker().pickImage(
      source: sumber,
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 85,
      preferredCameraDevice: depan ? CameraDevice.front : CameraDevice.rear,
    );

enum _AksiFoto { kamera, galeri, hapus }

const _maksByte = 2 * 1024 * 1024;

/// Ganti atau hapus foto: lembar pilihan (kamera, galeri, hapus), pratinjau,
/// lalu simpan. [bulat] untuk foto profil; foto bank sampah dipratinjau
/// sebagai sampul persegi panjang. Mengembalikan true bila foto berubah.
Future<bool> aturFoto(
  BuildContext context, {
  required String judul,
  required String keterangan,
  required bool adaFoto,
  required Future<void> Function(XFile foto) unggah,
  required Future<void> Function() hapus,
  String? nama,
  bool bulat = true,
}) async {
  final aksi = await tampilkanSheet<_AksiFoto>(
    context,
    (c) => _LembarFoto(judul: judul, keterangan: keterangan, adaFoto: adaFoto),
  );
  if (aksi == null || !context.mounted) return false;

  if (aksi == _AksiFoto.hapus) {
    if (!await konfirmasi(context, 'Hapus foto?', bulat ? 'Avatar kembali memakai inisial nama.' : 'Bank sampah tampil tanpa foto.', ya: 'Hapus')) {
      return false;
    }
    if (!context.mounted) return false;
    return jalankan(context, hapus, sukses: 'Foto dihapus.');
  }

  final XFile? pilihan;
  try {
    pilihan = await ambilFoto(aksi == _AksiFoto.kamera ? ImageSource.camera : ImageSource.gallery, depan: bulat);
  } catch (_) {
    if (context.mounted) {
      tampilPesan(context, 'Kamera atau galeri tidak bisa dibuka. Periksa izin aplikasi.', gagal: true);
    }
    return false;
  }
  if (pilihan == null || !context.mounted) return false;
  final foto = pilihan;
  final isi = await foto.readAsBytes();
  if (!context.mounted) return false;
  if (isi.length > _maksByte) {
    tampilPesan(context, 'Foto lebih dari 2 MB. Pilih foto lain.', gagal: true);
    return false;
  }

  final tersimpan = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _PratinjauFoto(
        gambar: MemoryImage(isi),
        bulat: bulat,
        nama: nama,
        simpan: () => unggah(foto),
      ),
    ),
  );
  if (tersimpan == true && context.mounted) {
    tampilPesan(context, bulat ? 'Foto profil diperbarui.' : 'Foto bank sampah diperbarui.');
  }
  return tersimpan == true;
}

class _LembarFoto extends StatelessWidget {
  const _LembarFoto({required this.judul, required this.keterangan, required this.adaFoto});

  final String judul;
  final String keterangan;
  final bool adaFoto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judul, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(keterangan, style: const TextStyle(fontSize: 12.5, height: 1.4, color: TemaAplikasi.redup)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _PilihanFoto(Icons.photo_camera_outlined, 'Ambil foto', 'Pakai kamera HP', () => Navigator.pop(context, _AksiFoto.kamera)),
            _PilihanFoto(Icons.photo_library_outlined, 'Pilih dari galeri', 'JPG, PNG, atau WebP, maks 2 MB', () => Navigator.pop(context, _AksiFoto.galeri)),
            if (adaFoto)
              _PilihanFoto(Icons.delete_outline, 'Hapus foto', null, () => Navigator.pop(context, _AksiFoto.hapus), bahaya: true),
          ],
        ),
      );
}

class _PilihanFoto extends StatelessWidget {
  const _PilihanFoto(this.ikon, this.judul, this.keterangan, this.onTap, {this.bahaya = false});

  final IconData ikon;
  final String judul;
  final String? keterangan;
  final VoidCallback onTap;
  final bool bahaya;

  @override
  Widget build(BuildContext context) {
    final warna = bahaya ? Theme.of(context).colorScheme.error : TemaAplikasi.hijau;
    return ListTile(
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: bahaya ? warna.withValues(alpha: .1) : TemaAplikasi.hijauLembut,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(ikon, color: warna),
      ),
      title: Text(judul, style: TextStyle(fontWeight: FontWeight.w700, color: bahaya ? warna : null)),
      subtitle: keterangan == null ? null : Text(keterangan!, style: const TextStyle(fontSize: 12)),
    );
  }
}

/// Pratinjau sebelum foto dikirim: bentuk akhir di atas latar gelap dan
/// contoh tampilannya di daftar chat.
class _PratinjauFoto extends StatefulWidget {
  const _PratinjauFoto({required this.gambar, required this.bulat, required this.simpan, this.nama});

  final ImageProvider gambar;
  final bool bulat;
  final String? nama;
  final Future<void> Function() simpan;

  @override
  State<_PratinjauFoto> createState() => _PratinjauFotoState();
}

class _PratinjauFotoState extends State<_PratinjauFoto> {
  bool _mengirim = false;

  Future<void> _simpan() async {
    setState(() => _mengirim = true);
    try {
      await widget.simpan();
      HapticFeedback.lightImpact();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _mengirim = false);
      tampilPesan(context, pesanDari(e), gagal: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lebar = MediaQuery.sizeOf(context).width;
    final bingkai = widget.bulat
        ? Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 14))],
              image: DecorationImage(image: widget.gambar, fit: BoxFit.cover),
            ),
          )
        : Container(
            width: lebar - 40,
            height: (lebar - 40) * 9 / 16,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 14))],
              image: DecorationImage(image: widget.gambar, fit: BoxFit.cover),
            ),
          );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: TemaAplikasi.hijauPekat,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          // Tema AppBar memberi warna gelap pada judul; di latar hijau tua harus putih
          title: const Text('Pratinjau foto', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
          leading: IconButton(
            tooltip: 'Batal',
            icon: const Icon(Icons.close),
            onPressed: _mengirim ? null : () => Navigator.pop(context, false),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              children: [
                const Spacer(),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: .86, end: 1),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutBack,
                  builder: (_, s, child) => Transform.scale(scale: s, child: child),
                  child: bingkai,
                ),
                const SizedBox(height: 18),
                Text(
                  widget.bulat ? 'Begini fotomu akan terlihat.' : 'Begini warga akan melihat bank sampahmu.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 13.5),
                ),
                if (widget.bulat) ...[
                  const SizedBox(height: 22),
                  _ContohDaftar(gambar: widget.gambar, nama: widget.nama),
                ],
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Color(0x80FFFFFF)),
                          minimumSize: const Size.fromHeight(50),
                        ),
                        onPressed: _mengirim ? null : () => Navigator.pop(context, false),
                        child: const Text('Pilih lagi'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: TemaAplikasi.limau,
                          foregroundColor: TemaAplikasi.hijauPekat,
                          minimumSize: const Size.fromHeight(50),
                        ),
                        onPressed: _mengirim ? null : _simpan,
                        icon: _mengirim
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(strokeWidth: 2.4, color: TemaAplikasi.hijauPekat),
                              )
                            : const Icon(Icons.check_rounded),
                        label: Text(_mengirim ? 'Menyimpan…' : 'Simpan foto'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Contoh baris di daftar chat dengan foto baru, agar pengguna tahu fotonya terbaca kecil.
class _ContohDaftar extends StatelessWidget {
  const _ContohDaftar({required this.gambar, this.nama});

  final ImageProvider gambar;
  final String? nama;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Row(
          children: [
            FotoProfil(nama: nama, gambar: gambar, ukuran: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (nama ?? '').trim().isEmpty ? 'Kamu' : nama!.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  const Text(
                    'Sampahnya sudah saya pilah, Pak.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
                  ),
                ],
              ),
            ),
            const Text('09.41', style: TextStyle(fontSize: 11, color: TemaAplikasi.redup)),
          ],
        ),
      );
}
