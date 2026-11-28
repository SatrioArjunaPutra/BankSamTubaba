import 'package:flutter/material.dart';

bool _tanpaGerak(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Transisi halaman bergaya "shared axis": halaman baru masuk sambil memudar dari
/// sedikit ke kanan dan sedikit mengecil, halaman lama bergeser pelan ke kiri.
/// Layar penuh (tawaran tugas, permintaan masuk) naik dari bawah. Pengaturan
/// kurangi gerak di HP dihormati.
class TransisiHalaman extends PageTransitionsBuilder {
  const TransisiHalaman();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 380);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_tanpaGerak(context)) return child;
    final masuk = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final pudar = CurvedAnimation(parent: animation, curve: const Interval(0, .65, curve: Curves.easeOut));
    final keluar = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic);
    final dariBawah = route.fullscreenDialog;
    return SlideTransition(
      position: Tween(begin: Offset.zero, end: const Offset(-.05, 0)).animate(keluar),
      child: FadeTransition(
        opacity: Tween(begin: 1.0, end: .7).animate(keluar),
        child: FadeTransition(
          opacity: pudar,
          child: SlideTransition(
            position: Tween(begin: dariBawah ? const Offset(0, .08) : const Offset(.06, 0), end: Offset.zero).animate(masuk),
            child: ScaleTransition(scale: Tween(begin: .985, end: 1.0).animate(masuk), child: child),
          ),
        ),
      ),
    );
  }
}

/// Animasi yang berulang terus, mis. radar "menunggu tugas". Dimatikan oleh
/// test/flutter_test_config.dart karena pumpAndSettle tidak selesai bila ada.
bool animasiBerulang = true;

/// Gelombang yang terus berdenyut keluar dari [child], seperti radar aplikasi
/// driver saat mencari order. Diam bila kurangi gerak aktif atau [animasiBerulang] mati.
class Denyut extends StatefulWidget {
  const Denyut({super.key, required this.warna, required this.child, this.jariAwal = 0});

  final Color warna;
  final Widget child;

  /// Jari-jari gelombang saat mulai, biasanya setengah ukuran [child].
  final double jariAwal;

  @override
  State<Denyut> createState() => _DenyutState();
}

class _DenyutState extends State<Denyut> with SingleTickerProviderStateMixin {
  late final AnimationController _gerak = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (animasiBerulang && !_tanpaGerak(context)) {
      if (!_gerak.isAnimating) _gerak.repeat();
    } else {
      _gerak.stop();
    }
  }

  @override
  void dispose() {
    _gerak.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          painter: _GelombangDenyut(_gerak, warna: widget.warna, jariAwal: widget.jariAwal),
          child: Center(child: widget.child),
        ),
      );
}

class _GelombangDenyut extends CustomPainter {
  _GelombangDenyut(this.gerak, {required this.warna, required this.jariAwal}) : super(repaint: gerak);

  final Animation<double> gerak;
  final Color warna;
  final double jariAwal;

  @override
  void paint(Canvas canvas, Size size) {
    final pusat = size.center(Offset.zero);
    final maks = size.shortestSide / 2;
    // Dua gelombang berselang setengah putaran; saat diam tampil sebagai dua cincin tetap
    for (final geser in const [0.0, .5]) {
      final t = (gerak.value + geser) % 1;
      canvas.drawCircle(pusat, jariAwal + (maks - jariAwal) * t, Paint()..color = warna.withValues(alpha: .32 * (1 - t)));
    }
  }

  @override
  bool shouldRepaint(_GelombangDenyut lama) => lama.warna != warna || lama.jariAwal != jariAwal;
}

/// Isi muncul pelan dari bawah saat pertama tampil. Pengaturan kurangi gerak di HP dihormati.
class MunculBertahap extends StatefulWidget {
  const MunculBertahap({super.key, this.urutan = 0, required this.child});

  final int urutan;
  final Widget child;

  @override
  State<MunculBertahap> createState() => _MunculBertahapState();
}

class _MunculBertahapState extends State<MunculBertahap> with SingleTickerProviderStateMixin {
  static const _lama = 340;
  static const _jeda = 55;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _lama + widget.urutan * _jeda),
  );
  late final Animation<double> _nilai = CurvedAnimation(
    parent: _c,
    curve: Interval(widget.urutan * _jeda / (_lama + widget.urutan * _jeda), 1, curve: Curves.easeOutCubic),
  );
  bool _mulai = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mulai) return;
    _mulai = true;
    if (_tanpaGerak(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _nilai,
    builder: (_, child) => Opacity(
      opacity: _nilai.value,
      child: Transform.translate(offset: Offset(0, (1 - _nilai.value) * 14), child: child),
    ),
    child: widget.child,
  );
}

/// Peralihan halus saat pindah tab, tanpa membuang keadaan isi tab.
class PindahTab extends StatefulWidget {
  const PindahTab({super.key, required this.indeks, required this.child});

  final int indeks;
  final Widget child;

  @override
  State<PindahTab> createState() => _PindahTabState();
}

class _PindahTabState extends State<PindahTab> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );

  @override
  void didUpdateWidget(PindahTab lama) {
    super.didUpdateWidget(lama);
    if (lama.indeks != widget.indeks && !_tanpaGerak(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) {
      final t = Curves.easeOutCubic.transform(_c.value);
      return Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 8), child: child),
      );
    },
    child: widget.child,
  );
}

/// Sedikit mengecil saat ditekan, supaya terasa ada yang merespons sentuhan.
class TekanSkala extends StatefulWidget {
  const TekanSkala({super.key, required this.child});

  final Widget child;

  @override
  State<TekanSkala> createState() => _TekanSkalaState();
}

class _TekanSkalaState extends State<TekanSkala> {
  bool _ditekan = false;

  void _atur(bool nilai) {
    if (_ditekan != nilai) setState(() => _ditekan = nilai);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _atur(true),
    onPointerUp: (_) => _atur(false),
    onPointerCancel: (_) => _atur(false),
    child: AnimatedScale(
      scale: _ditekan ? .95 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

/// Angka yang naik dari nol, lalu bergerak ke nilai baru saat datanya berubah.
class AngkaNaik extends StatelessWidget {
  const AngkaNaik({super.key, required this.nilai, required this.format, this.style});

  final double nilai;
  final String Function(double) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Semantics(
    label: format(nilai),
    child: ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: nilai),
        duration: _tanpaGerak(context) ? Duration.zero : const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(format(v), maxLines: 1, style: style),
        ),
      ),
    ),
  );
}
