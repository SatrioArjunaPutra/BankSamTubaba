import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'gerak.dart';
import 'theme.dart';

export 'gerak.dart';

String ilustrasiJenis(String nama) {
  final n = nama.toLowerCase();
  if (n.contains('plastik')) {
    return 'plastik';
  }
  if (n.contains('kardus')) {
    return 'sampah';
  }
  if (n.contains('logam') || n.contains('kaleng')) {
    return 'logam';
  }
  if (n.contains('kertas')) {
    return 'kertas';
  }
  // Belum ada ilustrasi 3D; dipakai ikon yang sesuai, bukan gambar kardus
  if (n.contains('kaca') || n.contains('beling')) {
    return 'kaca';
  }
  if (n.contains('minyak') || n.contains('jelantah')) {
    return 'minyak';
  }
  return 'sampah';
}

/// Ikon pengganti untuk jenis sampah yang belum punya ilustrasi 3D.
const _ikonJenis = {'kaca': Icons.liquor_outlined, 'minyak': Icons.oil_barrel_outlined};

class IlustrasiReferensi extends StatelessWidget {
  const IlustrasiReferensi(this.nama, {super.key, this.ukuran = 40});
  final String nama;
  final double ukuran;
  @override
  Widget build(BuildContext context) {
    final ikon = _ikonJenis[nama];
    if (ikon != null) {
      return Container(
        width: ukuran,
        height: ukuran,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ukuran * .3),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF4AB778), Color(0xFF15803D)],
          ),
          boxShadow: [BoxShadow(color: TemaAplikasi.hijau.withValues(alpha: .28), blurRadius: ukuran * .2, offset: Offset(0, ukuran * .08))],
        ),
        child: Icon(ikon, size: ukuran * .58, color: Colors.white),
      );
    }
    return Image.asset(
      'assets/illustrations/$nama.png',
      width: ukuran,
      height: ukuran,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
  }
}

String sapaanWaktu([DateTime? waktu]) {
  final jam = (waktu ?? DateTime.now()).hour;
  if (jam < 11) return 'Selamat pagi,';
  if (jam < 15) return 'Selamat siang,';
  if (jam < 18) return 'Selamat sore,';
  return 'Selamat malam,';
}

/// Motif tapis untuk bidang hijau tua, sama dengan web.
const corakTapis = DecorationImage(
  image: AssetImage('assets/branding/corak-tapis.png'),
  repeat: ImageRepeat.repeat,
  scale: 2,
  alignment: Alignment.topCenter,
);

/// Kain corak Tubaba: hijau tua dengan motif tapis utuh, sama dengan web DLH.
/// Jangan ditumpuk dengan transparansi atau gradasi lain agar coraknya tetap terlihat.
const kainTubaba = BoxDecoration(color: TemaAplikasi.hijauPekat, image: corakTapis);

/// Kain corak Tubaba versi terang: corak yang sama bergaris hijau tua tipis di atas limau pucat.
const kainTubabaTerang = BoxDecoration(
  color: Color(0xFFF2FAE1),
  image: DecorationImage(
    image: AssetImage('assets/branding/corak-tapis.png'),
    repeat: ImageRepeat.repeat,
    scale: 2,
    alignment: Alignment.topCenter,
    colorFilter: ColorFilter.mode(TemaAplikasi.hijauPekat, BlendMode.srcIn),
    // Lebih tipis dari versi gelap agar teks di atasnya tetap mudah dibaca
    opacity: .55,
  ),
);

class KartuHero extends StatelessWidget {
  const KartuHero({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => MunculBertahap(
    child: DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: TemaAplikasi.hijauPekat.withValues(alpha: .28),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: TemaAplikasi.hijauPekat,
          image: corakTapis,
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: IconTheme(
              data: const IconThemeData(color: TemaAplikasi.limau),
              child: child,
            ),
          ),
        ),
      ),
    ),
    ),
  );
}

/// Kartu pintasan yang menonjol di beranda.
class KartuAjakan extends StatelessWidget {
  const KartuAjakan({
    super.key,
    required this.ikon,
    required this.judul,
    required this.keterangan,
    required this.onTap,
    this.warna = TemaAplikasi.hijau,
    this.latar = TemaAplikasi.hijauLembut,
  });
  final IconData ikon;
  final String judul;
  final String keterangan;
  final VoidCallback onTap;
  final Color warna;
  final Color latar;

  @override
  Widget build(BuildContext context) => MunculBertahap(
    urutan: 3,
    child: TekanSkala(
      child: Card(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: latar,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(ikon, size: 23, color: warna),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(judul, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(keterangan, style: const TextStyle(fontSize: 12.5, height: 1.35, color: TemaAplikasi.redup)),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right, color: TemaAplikasi.redup),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Pesan kosong di dalam halaman, supaya tidak tampil sebagai teks polos.
class KartuKosong extends StatelessWidget {
  const KartuKosong({super.key, required this.ikon, required this.judul, required this.keterangan});
  final IconData ikon;
  final String judul;
  final String keterangan;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: TemaAplikasi.hijauLembut,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(ikon, size: 22, color: TemaAplikasi.hijau),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(judul, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(keterangan, style: const TextStyle(fontSize: 12.5, height: 1.35, color: TemaAplikasi.redup)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Angka kecil di dalam KartuHero. Pasang di dalam Row.
class KotakAngkaHero extends StatelessWidget {
  const KotakAngkaHero(this.label, this.nilai, {super.key});
  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Angka panjang mengecil agar tetap satu baris, tinggi kotak tetap sama
          SizedBox(
            height: 22,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                nilai,
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFFD5EBDC), fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

class AksiCepat extends StatelessWidget {
  const AksiCepat({
    super.key,
    required this.ikon,
    required this.label,
    required this.onTap,
    this.utama = false,
    this.warna = TemaAplikasi.hijau,
    this.latar = TemaAplikasi.hijauLembut,
  });
  final IconData ikon;
  final String label;
  final VoidCallback onTap;

  /// Aksi yang paling sering dipakai pada peran ini.
  final bool utama;
  final Color warna;
  final Color latar;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: MunculBertahap(
        urutan: 2,
        child: TekanSkala(
        child: Semantics(
        button: true,
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: TemaAplikasi.garis),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
              child: Column(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: utama ? TemaAplikasi.hijauPekat : latar,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      ikon,
                      size: 23,
                      color: utama ? TemaAplikasi.limau : warna,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
      ),
    ),
  );
}

class JudulBagian extends StatelessWidget {
  const JudulBagian(this.judul, {super.key, this.aksi, this.onTap});
  final String judul;
  final String? aksi;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 4,
        height: 16,
        decoration: BoxDecoration(
          color: TemaAplikasi.hijau,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(judul, style: Theme.of(context).textTheme.titleMedium),
      ),
      if (aksi != null)
        TextButton(
          onPressed: onTap,
          child: Text(aksi!, style: const TextStyle(fontSize: 12)),
        ),
    ],
  );
}

/// Navigasi bawah selebar layar, dengan aksi utama opsional di tengah.
class NavigasiPill extends StatelessWidget {
  const NavigasiPill({
    super.key,
    required this.index,
    required this.onPilih,
    required this.tujuan,
    this.aksiTengah,
    this.labelTengah,
    this.angka = const {},
    this.satuanAngka = const {},
  });
  final int index;
  final ValueChanged<int> onPilih;
  final List<({IconData ikon, String label})> tujuan;
  final int? aksiTengah;

  /// Teks singkat di bawah aksi tengah. Label lengkapnya tetap jadi tooltip.
  final String? labelTengah;

  /// Angka di pojok ikon per indeks tujuan, mis. pesan belum dibaca. 0 tidak ditampilkan.
  final Map<int, int> angka;

  /// Arti angka untuk pembaca layar per indeks, mis. "baru"; bawaan "belum dibaca".
  final Map<int, String> satuanAngka;

  String _label(int i) {
    final n = angka[i] ?? 0;
    return n > 0 ? '${tujuan[i].label}, $n ${satuanAngka[i] ?? 'belum dibaca'}' : tujuan[i].label;
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      border: const Border(top: BorderSide(color: TemaAplikasi.garis)),
      boxShadow: [
        BoxShadow(
          color: TemaAplikasi.hijauPekat.withValues(alpha: .07),
          blurRadius: 18,
          offset: const Offset(0, -6),
        ),
      ],
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < tujuan.length; i++)
            Expanded(
              child: Semantics(
                selected: i == index,
                button: true,
                label: _label(i),
                child: Tooltip(
                  message: _label(i),
                  child: InkWell(
                    onTap: () => onPilih(i),
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: ExcludeSemantics(
                        child: i == aksiTengah
                            ? _tengah(tujuan[i])
                            : _biasa(tujuan[i], i == index, angka[i] ?? 0),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _tengah(({IconData ikon, String label}) t) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      TekanSkala(
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: TemaAplikasi.hijauPekat,
            borderRadius: BorderRadius.circular(15),
            boxShadow: [
              BoxShadow(
                color: TemaAplikasi.hijauPekat.withValues(alpha: .35),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Icon(t.ikon, color: TemaAplikasi.limau, size: 23),
        ),
      ),
      const SizedBox(height: 3),
      _teks(labelTengah ?? t.label, TemaAplikasi.hijauPekat, true),
    ],
  );

  Widget _biasa(({IconData ikon, String label}) t, bool aktif, int jumlah) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Badge(
        isLabelVisible: jumlah > 0,
        label: Text(jumlah > 99 ? '99+' : '$jumlah'),
        backgroundColor: const Color(0xFFDC2626),
        offset: const Offset(-6, -2),
        child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(horizontal: aktif ? 18 : 12, vertical: 4),
        decoration: BoxDecoration(
          color: aktif ? TemaAplikasi.hijauLembut : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: AnimatedScale(
          scale: aktif ? 1.08 : 1,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutBack,
          child: Icon(
            t.ikon,
            size: 22,
            color: aktif ? TemaAplikasi.hijau : TemaAplikasi.redup,
          ),
        ),
      ),
      ),
      const SizedBox(height: 3),
      _teks(t.label, aktif ? TemaAplikasi.hijau : TemaAplikasi.redup, aktif),
    ],
  );

  Widget _teks(String isi, Color warna, bool tebal) => AnimatedDefaultTextStyle(
    duration: const Duration(milliseconds: 200),
    style: TextStyle(
      fontFamily: 'Plus Jakarta Sans',
      color: warna,
      fontSize: 11.5,
      fontWeight: tebal ? FontWeight.w700 : FontWeight.w500,
    ),
    child: Text(isi, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

class SegmenReferensi<T> extends StatelessWidget {
  const SegmenReferensi({
    super.key,
    required this.nilai,
    required this.pilihan,
    required this.onUbah,
  });
  final T nilai;
  final List<(T, String)> pilihan;
  final ValueChanged<T>? onUbah;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: TemaAplikasi.garis),
    ),
    child: Row(
      children: [
        for (final p in pilihan)
          Expanded(
            child: Semantics(
              selected: nilai == p.$1,
              button: true,
              child: InkWell(
                onTap: onUbah == null ? null : () => onUbah!(p.$1),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 5,
                  ),
                  decoration: BoxDecoration(
                    color: nilai == p.$1
                        ? TemaAplikasi.hijauPekat
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    p.$2,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: nilai == p.$1 ? Colors.white : TemaAplikasi.redup,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Kotak putih berisi ilustrasi 3D dengan pita hijau bermotif tapis yang melengkung di bawah.
class KotakIkon extends StatelessWidget {
  const KotakIkon({super.key, required this.gambar, this.ukuran});

  /// Nama berkas di assets/illustrations/ikon tanpa .png
  final String gambar;

  /// Lebar kotak; kosong berarti mengikuti ruang yang tersedia
  final double? ukuran;

  @override
  Widget build(BuildContext context) {
    final kotak = LayoutBuilder(
      builder: (context, batas) {
        final sisi = batas.maxWidth;
        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(sisi * .26),
            border: Border.all(color: TemaAplikasi.garisHijau, width: 1.5),
            boxShadow: [
              BoxShadow(color: TemaAplikasi.hijauPekat.withValues(alpha: .07), blurRadius: 12, offset: const Offset(0, 5)),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: sisi * .3,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: TemaAplikasi.hijauPekat,
                    borderRadius: BorderRadius.vertical(top: Radius.elliptical(sisi * .9, sisi * .22)),
                    image: const DecorationImage(
                      image: AssetImage('assets/branding/corak-tapis.png'),
                      repeat: ImageRepeat.repeat,
                      scale: 4,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: const Alignment(0, -.3),
                child: Image.asset(
                  'assets/illustrations/ikon/$gambar.png',
                  width: sisi * .7,
                  height: sisi * .7,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              ),
            ],
          ),
        );
      },
    );
    return ukuran == null ? AspectRatio(aspectRatio: 1, child: kotak) : SizedBox.square(dimension: ukuran, child: kotak);
  }
}

/// Menu berupa kotak ilustrasi 3D dengan label di bawahnya.
class MenuKotak extends StatelessWidget {
  const MenuKotak({super.key, required this.gambar, required this.label, required this.onTap});

  final String gambar;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        // container: tiap menu jadi tombol tersendiri bagi pembaca layar, tidak tergabung satu baris
        child: Semantics(
          container: true,
          button: true,
          label: label,
          excludeSemantics: true,
          onTap: onTap,
          child: TekanSkala(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(
                  children: [
                    KotakIkon(gambar: gambar),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Tombol "geser untuk konfirmasi" seperti di aplikasi driver: aksi penting tidak
/// terpicu oleh ketukan tak sengaja saat berkendara. Pembaca layar tetap bisa
/// menjalankannya dengan ketuk dua kali.
class GeserKonfirmasi extends StatefulWidget {
  const GeserKonfirmasi({super.key, required this.label, required this.onSelesai, this.sibuk = false, this.ikon = Icons.arrow_forward_rounded});

  final String label;
  final VoidCallback? onSelesai;
  final bool sibuk;
  final IconData ikon;

  @override
  State<GeserKonfirmasi> createState() => _GeserKonfirmasiState();
}

class _GeserKonfirmasiState extends State<GeserKonfirmasi> {
  static const _tinggi = 60.0;
  static const _tombol = 52.0;
  double _geser = 0;

  bool get _aktif => widget.onSelesai != null && !widget.sibuk;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, batas) {
          final jauh = (batas.maxWidth - _tombol - 8).clamp(1.0, double.infinity);
          final kemajuan = (_geser / jauh).clamp(0.0, 1.0);
          return Semantics(
            button: true,
            enabled: _aktif,
            label: widget.label,
            onTap: _aktif ? widget.onSelesai : null,
            excludeSemantics: true,
            child: Container(
              height: _tinggi,
              decoration: BoxDecoration(
                color: _aktif ? TemaAplikasi.hijauPekat : TemaAplikasi.redup,
                image: _aktif ? corakTapis : null,
                borderRadius: BorderRadius.circular(_tinggi / 2),
              ),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.only(left: _tombol + 12, right: 16),
                      child: Center(
                        child: Opacity(
                          opacity: 1 - kemajuan * .8,
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: _geser == 0 ? const Duration(milliseconds: 220) : Duration.zero,
                    curve: Curves.easeOutBack,
                    left: 4 + _geser,
                    child: GestureDetector(
                      key: const ValueKey('pegangan-geser'),
                      onHorizontalDragUpdate: _aktif ? (d) => setState(() => _geser = (_geser + d.delta.dx).clamp(0, jauh)) : null,
                      onHorizontalDragEnd: _aktif
                          ? (_) {
                              final sampai = _geser >= jauh * .85;
                              setState(() => _geser = 0);
                              if (sampai) widget.onSelesai!();
                            }
                          : null,
                      child: Container(
                        width: _tombol,
                        height: _tombol,
                        decoration: BoxDecoration(
                          color: _aktif ? TemaAplikasi.limau : Colors.white70,
                          shape: BoxShape.circle,
                        ),
                        child: widget.sibuk
                            ? const Padding(
                                padding: EdgeInsets.all(15),
                                child: CircularProgressIndicator(strokeWidth: 2.5, color: TemaAplikasi.hijauPekat),
                              )
                            : Icon(widget.ikon, color: TemaAplikasi.hijauPekat),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
}

/// Kepala tab bergaya kain corak Tubaba: judul putih, keterangan, aksi di kanan,
/// dan isi tambahan di bawah (mis. ringkasan atau TabBar).
class KepalaKain extends StatelessWidget {
  const KepalaKain({super.key, required this.judul, this.keterangan, this.aksi, this.bawah, this.lengkung = true});

  final String judul;
  final String? keterangan;
  final Widget? aksi;
  final Widget? bawah;

  /// Sudut bawah melengkung; matikan bila di bawahnya langsung menempel TabBar.
  final bool lengkung;

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
        padding: EdgeInsets.fromLTRB(20, atas + 14, 20, bawah == null ? 22 : 10),
        decoration: lengkung
            ? kainTubaba.copyWith(borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)))
            : kainTubaba,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          judul,
                          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (keterangan != null)
                        Text(
                          keterangan!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                    ],
                  ),
                ),
                if (aksi != null) ...[const SizedBox(width: 8), aksi!],
              ],
            ),
            if (bawah != null) ...[const SizedBox(height: 14), bawah!],
          ],
        ),
      ),
    );
  }
}
