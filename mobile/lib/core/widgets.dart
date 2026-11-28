import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/api_exception.dart';
import 'gerak.dart' show animasiBerulang;
import 'theme.dart';

/// Tampilkan AsyncValue: loading, error (dengan tombol coba lagi), atau data.
class TampilanAsync<T> extends StatelessWidget {
  const TampilanAsync({super.key, required this.nilai, required this.data, this.onUlang});

  final AsyncValue<T> nilai;
  final Widget Function(T data) data;
  final VoidCallback? onUlang;

  @override
  Widget build(BuildContext context) {
    return nilai.when(
      skipLoadingOnRefresh: true,
      data: data,
      loading: () => const _KerangkaMuat(),
      error: (e, _) => PesanGagal(pesan: pesanDari(e), onUlang: onUlang),
    );
  }
}

String pesanDari(Object e) => e is ApiException ? e.pesan : 'Terjadi kesalahan. Coba lagi.';

class PesanGagal extends StatelessWidget {
  const PesanGagal({super.key, required this.pesan, this.onUlang});

  final String pesan;
  final VoidCallback? onUlang;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off, size: 48, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 12),
          Text(pesan, textAlign: TextAlign.center),
          if (onUlang != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: onUlang, icon: const Icon(Icons.refresh), label: const Text('Coba lagi')),
          ],
        ]),
      ),
    );
  }
}

/// Keadaan kosong berilustrasi: ikon 3D (atau ikon biasa) di atas lingkaran
/// berlapis dengan titik hiasan, judul, keterangan, dan tombol aksi opsional.
/// Baris pertama [pesan] menjadi judul, sisanya keterangan.
class Kosong extends StatelessWidget {
  const Kosong({super.key, required this.pesan, this.ikon = Icons.inbox_outlined, this.gambar, this.aksi, this.onAksi});

  final String pesan;
  final IconData ikon;

  /// Nama ikon 3D di assets/illustrations/ikon tanpa .png; menggantikan [ikon].
  final String? gambar;

  /// Tombol ajakan, mis. "Minta jemput".
  final String? aksi;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    final baris = pesan.split('\n');
    // Bisa digulir: ruang sempit (mis. keyboard terbuka di ruang chat) tidak overflow
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: .7, end: 1),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutBack,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: _Melayang(child: _IlustrasiKosong(ikon: ikon, gambar: gambar)),
          ),
          const SizedBox(height: 18),
          Text(
            baris.first,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          if (baris.length > 1) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Text(
                baris.skip(1).join('\n'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, height: 1.45, color: TemaAplikasi.redup),
              ),
            ),
          ],
          if (aksi != null && onAksi != null) ...[
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 22)),
              onPressed: onAksi,
              child: Text(aksi!),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Lingkaran berlapis dengan ikon dan titik hiasan limau serta kuning.
class _IlustrasiKosong extends StatelessWidget {
  const _IlustrasiKosong({required this.ikon, this.gambar});

  final IconData ikon;
  final String? gambar;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 132,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 124,
              height: 124,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [Color(0xFFDDF3E3), Color(0x00EAF7EE)], stops: [.55, 1]),
              ),
            ),
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: TemaAplikasi.garisHijau, width: 1.5),
                boxShadow: [BoxShadow(color: TemaAplikasi.hijauPekat.withValues(alpha: .08), blurRadius: 18, offset: const Offset(0, 8))],
              ),
              alignment: Alignment.center,
              child: gambar != null
                  ? Image.asset('assets/illustrations/ikon/$gambar.png', width: 60, height: 60, excludeFromSemantics: true)
                  : Icon(ikon, size: 38, color: TemaAplikasi.hijau),
            ),
            const Positioned(top: 14, right: 16, child: _Titik(10, TemaAplikasi.limau)),
            const Positioned(bottom: 20, left: 10, child: _Titik(7, Color(0xFFFCD34D))),
            const Positioned(top: 34, left: 12, child: _Titik(5, TemaAplikasi.hijauPucat)),
          ],
        ),
      );
}

class _Titik extends StatelessWidget {
  const _Titik(this.ukuran, this.warna);

  final double ukuran;
  final Color warna;

  @override
  Widget build(BuildContext context) =>
      Container(width: ukuran, height: ukuran, decoration: BoxDecoration(color: warna, shape: BoxShape.circle));
}

/// Gerak naik-turun pelan untuk ilustrasi; diam bila kurangi gerak aktif.
class _Melayang extends StatefulWidget {
  const _Melayang({required this.child});

  final Widget child;

  @override
  State<_Melayang> createState() => _MelayangState();
}

class _MelayangState extends State<_Melayang> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final diam = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (animasiBerulang && !diam) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, -4 * Curves.easeInOut.transform(_c.value)),
          child: child,
        ),
        child: widget.child,
      );
}

/// Kilau yang berjalan di atas bentuk kerangka (seperti aplikasi belanja saat
/// memuat). Bentuk di [child] cukup diberi warna padat; kilau hanya tampak di
/// atas bentuk itu. Diam bila kurangi gerak aktif.
///
/// Sengaja tidak ikut [animasiBerulang]: kerangka hanya tampil selagi memuat,
/// dan di test geraknya membuat pumpAndSettle menunggu sampai data datang.
class Kilau extends StatefulWidget {
  const Kilau({super.key, required this.child});

  final Widget child;

  @override
  State<Kilau> createState() => _KilauState();
}

class _KilauState extends State<Kilau> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final diam = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!diam) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (kotak) => LinearGradient(
            colors: const [Color(0xFFE6ECE8), Color(0xFFF6F9F7), Color(0xFFE6ECE8)],
            stops: const [.1, .3, .45],
            begin: const Alignment(-1, -.3),
            end: const Alignment(1, .3),
            transform: _GeserGradien(_c.value * 2.4 - 1.2),
          ).createShader(kotak),
          child: child,
        ),
        child: widget.child,
      );
}

class _GeserGradien extends GradientTransform {
  const _GeserGradien(this.persen);

  final double persen;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.translationValues(bounds.width * persen, 0, 0);
}

Widget _balok(double? lebar, double tinggi, {double sudut = 8}) => Container(
      width: lebar,
      height: tinggi,
      decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(sudut)),
    );

/// Kerangka beberapa kartu daftar selagi halaman pertama dimuat.
class KerangkaDaftar extends StatelessWidget {
  const KerangkaDaftar({super.key, this.jumlah = 4});

  final int jumlah;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Memuat',
        child: Column(
          children: [
            for (var i = 0; i < jumlah; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: TemaAplikasi.garis),
                ),
                child: Kilau(
                  child: Row(
                    children: [
                      Container(width: 44, height: 44, decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _balok(i.isEven ? 150 : 120, 12),
                            const SizedBox(height: 8),
                            _balok(null, 10),
                            const SizedBox(height: 6),
                            _balok(i.isEven ? 90 : 130, 10),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _balok(54, 22, sudut: 11),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
}

/// Kerangka ringkas selagi data dimuat, pengganti lingkaran putar.
class _KerangkaMuat extends StatelessWidget {
  const _KerangkaMuat();

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Memuat',
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Kilau(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _balok(110, 12),
                const SizedBox(height: 12),
                _balok(190, 30),
                const SizedBox(height: 12),
                _balok(150, 12),
              ],
            ),
          ),
        ),
      );
}

/// Ruang tambahan di akhir daftar agar item terakhir tidak tertutup FAB.
const ruangFab = 88.0;

/// Padding untuk isi halaman yang digulir, ditambah inset bilah navigasi sistem.
///
/// ListView/GridView dengan padding eksplisit tidak menambahkan inset sistem
/// sendiri, sehingga di Android 15 (edge-to-edge) tombol terakhir tertutup
/// bilah navigasi. Memakai `MediaQuery.paddingOf` (sama seperti SafeArea):
/// bernilai 0 saat keyboard terbuka atau di dalam Scaffold yang sudah punya
/// bottomNavigationBar.
EdgeInsets paddingAman(BuildContext context, {EdgeInsets dasar = const EdgeInsets.all(16), bool adaFab = false}) =>
    dasar.copyWith(bottom: dasar.bottom + (adaFab ? ruangFab : 0) + MediaQuery.paddingOf(context).bottom);

/// Semua bottom sheet lewat sini: tidak menabrak status bar (`useSafeArea`) dan
/// isinya tidak tertutup bilah navigasi.
///
/// [gulir] (bawaan): isi dinaikkan setinggi keyboard dan bisa digulir, sehingga
/// formulir tidak overflow saat keyboard terbuka. Matikan untuk sheet yang
/// sudah mengatur tinggi & gulirnya sendiri (mis. berisi ListView).
Future<T?> tampilkanSheet<T>(BuildContext context, WidgetBuilder builder, {bool isScrollControlled = true, bool gulir = true}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: true,
      builder: (c) => SafeArea(
        top: false,
        child: gulir
            ? Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
                child: SingleChildScrollView(child: builder(c)),
              )
            : builder(c),
      ),
    );

/// AlertDialog standar aplikasi: tombol Batal & aksi utama sejajar di kanan.
/// Tema global membuat FilledButton selebar layar (untuk formulir); di dalam
/// dialog ukurannya dikembalikan normal.
class DialogAplikasi extends StatelessWidget {
  const DialogAplikasi({super.key, required this.judul, required this.isi, required this.aksi});

  final String judul;
  final Widget isi;
  final List<Widget> aksi;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 40))),
      ),
      child: AlertDialog(title: Text(judul), content: isi, actions: aksi),
    );
  }
}

/// Pesan singkat di bawah layar dengan ikon: centang hijau untuk sukses, tanda seru untuk gagal.
void tampilPesan(BuildContext context, String pesan, {bool gagal = false, SnackBarAction? aksi}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(
        children: [
          Icon(
            gagal ? Icons.error_outline_rounded : Icons.check_circle_rounded,
            color: gagal ? Colors.white : TemaAplikasi.limau,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(pesan)),
        ],
      ),
      backgroundColor: gagal ? Theme.of(context).colorScheme.error : TemaAplikasi.hijauPekat,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      action: aksi,
    ));
}

/// Jalankan aksi API dengan pesan sukses/gagal. Mengembalikan true jika sukses.
Future<bool> jalankan(BuildContext context, Future<void> Function() aksi, {String? sukses}) async {
  try {
    await aksi();
    if (context.mounted && sukses != null) {
      HapticFeedback.lightImpact();
      tampilPesan(context, sukses);
    }
    return true;
  } catch (e) {
    if (context.mounted) tampilPesan(context, pesanDari(e), gagal: true);
    return false;
  }
}

Future<bool> konfirmasi(BuildContext context, String judul, String isi, {String ya = 'Ya'}) async {
  final hasil = await showDialog<bool>(
    context: context,
    builder: (c) => DialogAplikasi(
      judul: judul,
      isi: Text(isi),
      aksi: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ya)),
      ],
    ),
  );
  return hasil ?? false;
}

class LabelStatus extends StatelessWidget {
  const LabelStatus(this.teks, {super.key, this.warna});

  final String teks;
  final Color? warna;

  @override
  Widget build(BuildContext context) {
    final w = warna ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: w.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      // Status mentah dari API ("tersedia", "siaga") diawali huruf kapital
      child: Text(teks.isEmpty ? teks : teks[0].toUpperCase() + teks.substring(1), style: TextStyle(color: w, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

Color warnaStatus(String status) => switch (status) {
      'diajukan' => TemaAplikasi.kuningTua,
      'dijadwalkan' || 'menuju' => const Color(0xFF2563EB),
      'diambil' => TemaAplikasi.hijauPekat,
      'selesai' || 'disetujui' || 'siaga' => TemaAplikasi.hijau,
      'ditolak' || 'dibatalkan' || 'nonaktif' => Colors.red.shade700,
      'bertugas' => const Color(0xFF2563EB),
      _ => Colors.grey.shade700,
    };

/// Minta password sebelum aksi penting (mis. tarik saldo). null bila dibatalkan.
Future<String?> mintaPassword(BuildContext context, {required String judul, required String keterangan, String ya = 'Lanjutkan'}) =>
    showDialog<String>(
      context: context,
      builder: (c) => _DialogPassword(judul: judul, keterangan: keterangan, ya: ya),
    );

class _DialogPassword extends StatefulWidget {
  const _DialogPassword({required this.judul, required this.keterangan, required this.ya});

  final String judul;
  final String keterangan;
  final String ya;

  @override
  State<_DialogPassword> createState() => _DialogPasswordState();
}

class _DialogPasswordState extends State<_DialogPassword> {
  final _password = TextEditingController();
  bool _sembunyi = true;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _kirim() {
    if (_password.text.isNotEmpty) Navigator.pop(context, _password.text);
  }

  @override
  Widget build(BuildContext context) => DialogAplikasi(
        judul: widget.judul,
        isi: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.keterangan, style: const TextStyle(height: 1.4)),
            const SizedBox(height: 14),
            TextField(
              controller: _password,
              autofocus: true,
              obscureText: _sembunyi,
              onSubmitted: (_) => _kirim(),
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: IconButton(
                  tooltip: _sembunyi ? 'Tampilkan password' : 'Sembunyikan password',
                  icon: Icon(_sembunyi ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _sembunyi = !_sembunyi),
                ),
              ),
            ),
          ],
        ),
        aksi: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          FilledButton(onPressed: _kirim, child: Text(widget.ya)),
        ],
      );
}
