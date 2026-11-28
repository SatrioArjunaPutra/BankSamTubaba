import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/daftar_berhalaman.dart';
import '../../core/foto_profil.dart';
import '../../core/format.dart';
import '../../core/komponen_ui.dart';
import '../../core/models/operasional.dart';
import '../../core/models/transaksi.dart';
import '../../core/profil_ui.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../akun/akun_pages.dart';
import '../auth/auth_controller.dart';
import '../jemput/penilaian_jemput.dart';
import '../pemberitahuan/pemberitahuan_pages.dart';
import 'bs_providers.dart';
import 'nasabah_tab.dart';
import 'operasi_jemput.dart';

export 'operasi_jemput.dart' show FormJadwalJemput, KinerjaBentorPage, PetaArmadaPage;

/// Indeks tab kerangka pengelola.
abstract final class TabBs {
  static const beranda = 0;
  static const jemput = 1;
  static const nasabah = 2;
  static const kelola = 3;
}

/// Segarkan semua ringkasan yang terdampak perubahan penjemputan atau setoran.
void _segarkanRingkasan(WidgetRef ref) {
  ref.invalidate(dashboardBsProvider);
  ref.invalidate(permintaanBaruBsProvider);
  ref.invalidate(jumlahJemputBsProvider);
}

/// Kerangka pengelola bank sampah bergaya aplikasi mitra usaha:
/// Beranda (pusat kerja), Jemput (dispatcher), Catat setoran, Nasabah, Kelola.
class BsShell extends ConsumerStatefulWidget {
  const BsShell({super.key});

  @override
  ConsumerState<BsShell> createState() => _BsShellState();
}

class _BsShellState extends ConsumerState<BsShell> with WidgetsBindingObserver {
  int _tab = TabBs.beranda;

  /// Pemeriksaan berkala seperti aplikasi mitra: permintaan baru langsung terlihat
  /// tanpa menarik layar (polling, bukan push).
  static const _interval = Duration(seconds: 20);
  Timer? _timer;
  bool _foreground = true;
  Set<int>? _dikenal;

  /// Dipicu tiap pemeriksaan agar daftar di tab Jemput ikut diperbarui diam-diam.
  final _pemicuJemput = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _aturTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) => _periksa());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _pemicuJemput.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _periksa();
    _aturTimer();
  }

  void _aturTimer() {
    _timer?.cancel();
    _timer = _foreground ? Timer.periodic(_interval, (_) => _periksa()) : null;
  }

  Future<void> _periksa() async {
    try {
      final hasil = (await ref.read(bankSampahRepositoryProvider).penjemputan('diajukan')).items;
      if (!mounted) return;
      final dikenal = _dikenal;
      _dikenal = {...?dikenal, ...hasil.map((p) => p.id)};
      if (dikenal != null) {
        _segarkanRingkasan(ref);
        _pemicuJemput.value++;
        final masuk = hasil.where((p) => !dikenal.contains(p.id)).toList();
        if (masuk.isNotEmpty) await _beritahu(masuk);
      }
    } catch (_) {
      // Jaringan putus: dicoba lagi di putaran berikutnya
    }
  }

  /// Permintaan baru masuk: getar, lalu layar penuh seperti pesanan masuk. Bila
  /// pengelola sedang di halaman lain, cukup getar; angka di tab Jemput ikut naik.
  Future<void> _beritahu(List<Penjemputan> masuk) async {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) {
      HapticFeedback.heavyImpact();
      return;
    }
    final tugaskan = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PermintaanMasukPage(permintaan: masuk.first, jumlah: masuk.length),
      ),
    );
    if (tugaskan == true && mounted && await tugaskanJemput(context, ref, masuk.first)) {
      _pemicuJemput.value++;
    }
  }

  Future<void> _catatSetoran([Penjemputan? dariJemput]) async {
    final ok = await context.push<bool>('/bs/setoran/baru', extra: dariJemput);
    if (ok == true) _segarkanRingkasan(ref);
  }

  void _keTab(int i) => setState(() => _tab = i);

  /// Lonceng pemberitahuan; pemberitahuan yang diketuk membuka tab atau halaman terkait.
  Widget _lonceng() => Material(
        color: Colors.white,
        shape: const CircleBorder(),
        child: LoncengPemberitahuan(
          onBuka: (p) {
            if (p.tujuan.containsKey('penarikan')) {
              context.push('/bs/penarikan');
            } else if (p.tujuan.containsKey('setoran')) {
              context.push('/bs/setoran');
            } else if (p.tujuan.containsKey('penjemputan')) {
              _segarkanRingkasan(ref);
              _keTab(TabBs.jemput);
            }
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final jemputBaru = ref.watch(dashboardBsProvider).value?.jemputDiajukan ?? 0;
    return Scaffold(
      extendBody: true,
      body: PindahTab(
        indeks: _tab,
        child: IndexedStack(
          index: _tab,
          children: [
            BerandaBs(keTab: _keTab, catat: _catatSetoran, lonceng: _lonceng()),
            _JemputTab(catat: _catatSetoran, pemicu: _pemicuJemput),
            const NasabahTab(),
            const _KelolaBs(),
          ],
        ),
      ),
      bottomNavigationBar: NavigasiPill(
        index: switch (_tab) {
          TabBs.jemput => 1,
          TabBs.nasabah => 3,
          TabBs.kelola => 4,
          _ => 0,
        },
        aksiTengah: 2,
        labelTengah: 'Catat',
        angka: {1: jemputBaru},
        satuanAngka: const {1: 'baru'},
        onPilih: (i) {
          if (i == 2) {
            _catatSetoran();
            return;
          }
          final tujuan = [TabBs.beranda, TabBs.jemput, TabBs.beranda, TabBs.nasabah, TabBs.kelola][i];
          if (tujuan == TabBs.jemput) ref.invalidate(jumlahJemputBsProvider);
          _keTab(tujuan);
        },
        tujuan: const [
          (ikon: Icons.home_outlined, label: 'Beranda'),
          (ikon: Icons.local_shipping_outlined, label: 'Jemput'),
          (ikon: Icons.add, label: 'Catat setoran'),
          (ikon: Icons.people_outline, label: 'Nasabah'),
          (ikon: Icons.grid_view_rounded, label: 'Kelola'),
        ],
      ),
    );
  }
}

/// Beranda pengelola sebagai pusat kerja: angka hari ini, hal yang perlu ditindak,
/// permintaan jemput terbaru, ringkasan bulan ini, dan akses cepat.
class BerandaBs extends ConsumerWidget {
  const BerandaBs({super.key, required this.keTab, this.catat, this.lonceng});

  final ValueChanged<int> keTab;
  final Future<void> Function([Penjemputan?])? catat;

  /// Lonceng pemberitahuan di kanan atas header.
  final Widget? lonceng;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dash = ref.watch(dashboardBsProvider);
    final permintaan = ref.watch(permintaanBaruBsProvider).value ?? const <Penjemputan>[];
    final user = ref.watch(authProvider).value;

    return RefreshIndicator(
      onRefresh: () async {
        _segarkanRingkasan(ref);
        await ref.read(dashboardBsProvider.future);
      },
      child: TampilanAsync(
        nilai: dash,
        onUlang: () => ref.invalidate(dashboardBsProvider),
        data: (d) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: paddingAman(context, dasar: const EdgeInsets.only(bottom: 20), adaFab: true),
          children: [
            KepalaProfil(
              logo: true,
              fotoUrl: user?.bankSampah?.fotoUrl,
              nama: user?.bankSampah?.nama ?? 'Bank Sampah',
              keterangan: user?.name ?? 'Pengelola',
              label: ['Pengelola', ?user?.bankSampah?.kode],
              aksi: lonceng,
              kartu: _RingkasHariIni(hariIni: d.hariIni),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const JudulBagian('Perlu tindakan'),
                  const SizedBox(height: 8),
                  MunculBertahap(child: _PerluTindakan(dashboard: d, permintaan: permintaan, keTab: keTab)),
                  if (permintaan.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    JudulBagian('Permintaan jemput', aksi: 'Lihat semua', onTap: () => keTab(TabBs.jemput)),
                    const SizedBox(height: 8),
                    for (final (i, p) in permintaan.take(3).indexed)
                      MunculBertahap(urutan: i + 1, child: _KartuPermintaan(penjemputan: p)),
                  ],
                  const SizedBox(height: 22),
                  const JudulBagian('Bulan ini'),
                  const SizedBox(height: 8),
                  MunculBertahap(urutan: 2, child: _KartuBulanIni(dashboard: d)),
                  const SizedBox(height: 22),
                  const JudulBagian('Akses cepat'),
                  const SizedBox(height: 10),
                  // Kisi 3 kolom dari baris biasa (bukan GridView) agar beranda tetap satu area gulir
                  const MunculBertahap(
                    urutan: 3,
                    child: Column(
                      children: [
                        _BarisAkses([
                          _AksesCepat(ikon: Icons.radar_rounded, label: 'Peta armada', rute: '/bs/armada', warna: TemaAplikasi.hijau),
                          _AksesCepat(ikon: Icons.leaderboard_rounded, label: 'Kinerja', rute: '/bs/kinerja-bentor', warna: Color(0xFF0E7490)),
                          _AksesCepat(ikon: Icons.receipt_long_rounded, label: 'Riwayat', rute: '/bs/setoran', warna: Color(0xFF7C3AED)),
                        ]),
                        SizedBox(height: 10),
                        _BarisAkses([
                          _AksesCepat(ikon: Icons.sell_rounded, label: 'Harga', rute: '/bs/harga', warna: TemaAplikasi.kuningTua),
                          _AksesCepat(ikon: Icons.warehouse_rounded, label: 'Stok', rute: '/bs/stok', warna: Color(0xFFEA580C)),
                          _AksesCepat(ikon: Icons.summarize_rounded, label: 'Laporan', rute: '/bs/laporan', warna: TemaAplikasi.hijauPekat),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Isi kartu di header beranda pengelola: berat sampah hari ini dan rinciannya.
class _RingkasHariIni extends StatelessWidget {
  const _RingkasHariIni({required this.hariIni});

  final RingkasSetoran hariIni;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sampah masuk hari ini',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: TemaAplikasi.redup),
                    ),
                    AngkaNaik(
                      nilai: hariIni.totalKg,
                      format: kg,
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -.5, color: TemaAplikasi.hijauPekat),
                    ),
                  ],
                ),
              ),
              // Lencana bergradasi: penanda visual angka utama, bukan kotak polos
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [TemaAplikasi.hijauSedang, TemaAplikasi.hijauPekat],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: TemaAplikasi.hijau.withValues(alpha: .35), blurRadius: 14, offset: const Offset(0, 6))],
                ),
                child: const Icon(Icons.recycling_rounded, color: TemaAplikasi.limau, size: 28),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _StatMini(ikon: Icons.receipt_long_rounded, warna: TemaAplikasi.hijau, label: 'Setoran', nilai: angka(hariIni.jumlah))),
              const SizedBox(width: 8),
              Expanded(
                child: _StatMini(ikon: Icons.volunteer_activism_rounded, warna: const Color(0xFFEA580C), label: 'Donasi', nilai: kg(hariIni.kgDonasi)),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: _StatMini(ikon: Icons.payments_rounded, warna: TemaAplikasi.kuningTua, label: 'Nilai', nilai: rupiah(hariIni.totalNilai)),
              ),
            ],
          ),
        ],
      );
}

/// Angka kecil berlatar warna lembut dengan ikon, untuk ringkasan di kartu.
class _StatMini extends StatelessWidget {
  const _StatMini({required this.ikon, required this.warna, required this.label, required this.nilai});

  final IconData ikon;
  final Color warna;
  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
        decoration: BoxDecoration(color: warna.withValues(alpha: .08), borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(ikon, size: 18, color: warna),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(nilai, maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ),
            Text(label, style: const TextStyle(fontSize: 11.5, color: TemaAplikasi.redup)),
          ],
        ),
      );
}

/// Antrean kerja: permintaan jemput dan penarikan yang menunggu. Kosong berarti semua beres.
class _PerluTindakan extends ConsumerWidget {
  const _PerluTindakan({required this.dashboard, required this.permintaan, required this.keTab});

  final DashboardBank dashboard;
  final List<Penjemputan> permintaan;
  final ValueChanged<int> keTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = dashboard;
    final kendala = permintaan.where((p) => p.kendala != null).length;
    final butir = [
      if (d.jemputDiajukan > 0)
        _ButirTindakan(
          ikon: Icons.local_shipping_outlined,
          judul: '${angka(d.jemputDiajukan)} permintaan jemput',
          keterangan: kendala > 0
              ? '${angka(kendala)} gagal dijemput, perlu dijadwalkan ulang'
              : 'Tugaskan bentor untuk menjemput',
          mendesak: kendala > 0,
          onTap: () => keTab(TabBs.jemput),
        ),
      if (d.penarikanDiajukan > 0)
        _ButirTindakan(
          ikon: Icons.account_balance_wallet_outlined,
          judul: 'Penarikan menunggu',
          keterangan: '${angka(d.penarikanDiajukan)} permintaan · ${rupiah(d.totalPenarikanDiajukan)}',
          onTap: () async {
            await context.push('/bs/penarikan');
            ref.invalidate(dashboardBsProvider);
          },
        ),
    ];
    if (butir.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: TemaAplikasi.hijauLembut,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: TemaAplikasi.garisHijau),
        ),
        child: const Row(
          children: [
            Icon(Icons.task_alt_rounded, color: TemaAplikasi.hijau),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Semua beres', style: TextStyle(fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat)),
                  Text(
                    'Tidak ada permintaan jemput atau penarikan yang menunggu.',
                    style: TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < butir.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 68),
            butir[i],
          ],
        ],
      ),
    );
  }
}

class _ButirTindakan extends StatelessWidget {
  const _ButirTindakan({
    required this.ikon,
    required this.judul,
    required this.keterangan,
    required this.onTap,
    this.mendesak = false,
  });

  final IconData ikon;
  final String judul;
  final String keterangan;
  final VoidCallback onTap;
  final bool mendesak;

  @override
  Widget build(BuildContext context) => ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: mendesak ? const Color(0xFFFEF3C7) : TemaAplikasi.hijauLembut,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(ikon, color: mendesak ? TemaAplikasi.kuningTua : TemaAplikasi.hijau),
        ),
        title: Text(judul, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
        subtitle: Text(
          keterangan,
          style: TextStyle(fontSize: 12.5, color: mendesak ? TemaAplikasi.kuningTua : TemaAplikasi.redup),
        ),
        trailing: const Icon(Icons.chevron_right),
      );
}

/// Permintaan jemput ringkas di beranda dengan tombol tugaskan langsung.
class _KartuPermintaan extends ConsumerWidget {
  const _KartuPermintaan({required this.penjemputan});

  final Penjemputan penjemputan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = penjemputan;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            FotoProfil(nama: p.warga?.name, url: p.warga?.fotoUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.warga?.name ?? 'Warga', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  Text(
                    [p.alamat, if (p.perkiraanKg != null) '±${kg(p.perkiraanKg)}'].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                  ),
                  if (p.kendala != null)
                    const Text(
                      'Gagal dijemput sebelumnya',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: TemaAplikasi.kuningTua),
                    ),
                  if (p.createdAt != null) ...[
                    const SizedBox(height: 6),
                    ChipTunggu(sejak: p.createdAt!, label: 'Menunggu'),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () async {
                if (await tugaskanJemput(context, ref, p)) _segarkanRingkasan(ref);
              },
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
              child: const Text('Tugaskan'),
            ),
          ],
        ),
      ),
    );
  }
}


/// Ringkasan bulan ini dalam satu kartu: berat, nilai, donasi, setoran, dan nasabah.
class _KartuBulanIni extends StatelessWidget {
  const _KartuBulanIni({required this.dashboard});

  final DashboardBank dashboard;

  @override
  Widget build(BuildContext context) {
    final b = dashboard.bulanIni;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: _StatMini(ikon: Icons.scale_rounded, warna: TemaAplikasi.hijau, label: 'Berat terkumpul', nilai: kg(b.totalKg))),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatMini(ikon: Icons.payments_rounded, warna: TemaAplikasi.kuningTua, label: 'Nilai setoran', nilai: rupiah(b.totalNilai)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _StatMini(ikon: Icons.volunteer_activism_rounded, warna: const Color(0xFFEA580C), label: 'Donasi', nilai: kg(b.kgDonasi)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatMini(ikon: Icons.receipt_long_rounded, warna: const Color(0xFF7C3AED), label: 'Jumlah setoran', nilai: angka(b.jumlah)),
                ),
              ],
            ),
            const Divider(height: 22),
            Row(
              children: [
                const Icon(Icons.people_outline, size: 18, color: TemaAplikasi.hijau),
                const SizedBox(width: 8),
                Text('${angka(dashboard.jumlahNasabah)} nasabah', style: const TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                Flexible(
                  child: Text(
                    'Saldo ${rupiah(dashboard.totalSaldoNasabah)}',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Satu baris tiga ubin akses cepat dengan tinggi sama.
class _BarisAkses extends StatelessWidget {
  const _BarisAkses(this.ubin);

  final List<Widget> ubin;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (var i = 0; i < ubin.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: SizedBox(height: 96, child: ubin[i])),
          ],
        ],
      );
}

/// Ubin akses cepat berwarna: ikon dalam lencana bergradasi lembut, mengecil saat ditekan.
class _AksesCepat extends StatelessWidget {
  const _AksesCepat({required this.ikon, required this.label, required this.rute, required this.warna});

  final IconData ikon;
  final String label;
  final String rute;
  final Color warna;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: TekanSkala(
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => context.push(rute),
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: TemaAplikasi.garis),
                  gradient: LinearGradient(
                    colors: [Colors.white, warna.withValues(alpha: .06)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [warna.withValues(alpha: .18), warna.withValues(alpha: .08)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(ikon, color: warna, size: 23),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Tab Jemput bergaya dispatcher: status armada, tab berangka, dan kartu penjemputan.
class _JemputTab extends ConsumerWidget {
  const _JemputTab({required this.catat, required this.pemicu});

  final Future<void> Function([Penjemputan?]) catat;

  /// Pemeriksaan berkala dari kerangka: daftar dimuat ulang diam-diam.
  final Listenable pemicu;

  static const _tab = [
    ('Baru', 'diajukan'),
    ('Dijadwalkan', 'dijadwalkan,menuju'),
    ('Diambil', 'diambil'),
    ('Riwayat', 'selesai,ditolak,dibatalkan'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jumlah = ref.watch(jumlahJemputBsProvider).value ?? const <String, int>{};
    return DefaultTabController(
      length: _tab.length,
      child: Column(
        children: [
          KepalaKain(
            judul: 'Penjemputan',
            keterangan: ref.watch(authProvider).value?.bankSampah?.nama,
            lengkung: false,
            bawah: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _StatusArmada(),
                const SizedBox(height: 4),
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  dividerColor: Colors.transparent,
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white70,
                  indicatorColor: TemaAplikasi.limau,
                  indicatorWeight: 3,
                  labelPadding: const EdgeInsets.only(right: 18),
                  tabs: [
                    for (final t in _tab)
                      Tab(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(t.$1),
                            if ((jumlah[t.$2] ?? 0) > 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                decoration: BoxDecoration(color: TemaAplikasi.limau, borderRadius: BorderRadius.circular(99)),
                                child: Text(
                                  angka(jumlah[t.$2]!),
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                for (final t in _tab) _DaftarJemputBs(status: t.$2, catat: catat, pemicu: pemicu),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ringkasan armada di kepala tab Jemput: berapa bentor siaga, bertugas, dan istirahat.
class _StatusArmada extends ConsumerWidget {
  const _StatusArmada();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final armada = ref.watch(armadaBsProvider).value?.$1;
    int jumlah(String s) => armada?.where((a) => a.driverAktif && a.status == s).length ?? 0;
    Widget titik(String label, int n, Color warna) => Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: warna, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text('${angka(n)} $label', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ],
          ),
        );
    return Row(
      children: [
        const Icon(Icons.two_wheeler, size: 18, color: TemaAplikasi.limau),
        const SizedBox(width: 8),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                titik('siaga', jumlah('siaga'), TemaAplikasi.limau),
                titik('bertugas', jumlah('bertugas'), const Color(0xFFFCD34D)),
                titik('istirahat', jumlah('nonaktif'), Colors.white54),
              ],
            ),
          ),
        ),
        // Dasbor dispatcher: posisi bentor dan permintaan di satu peta
        IconButton(
          tooltip: 'Peta armada',
          onPressed: () => context.push('/bs/armada'),
          icon: const Icon(Icons.radar_rounded, color: TemaAplikasi.limau),
        ),
        TextButton(
          onPressed: () async {
            await context.push('/bs/bentor');
            ref.invalidate(armadaBsProvider);
          },
          style: TextButton.styleFrom(foregroundColor: TemaAplikasi.limau, minimumSize: const Size(0, 36)),
          child: const Text('Kelola'),
        ),
      ],
    );
  }
}

class _DaftarJemputBs extends ConsumerWidget {
  const _DaftarJemputBs({required this.status, required this.catat, required this.pemicu});

  final String status;
  final Future<void> Function([Penjemputan?]) catat;
  final Listenable pemicu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titikBank = ref.watch(titikBankBsProvider).value;
    return DaftarBerhalaman<Penjemputan>(
      pemicu: pemicu,
      muat: (hal) => ref.read(bankSampahRepositoryProvider).penjemputan(status, halaman: hal),
      kosong: switch (status) {
        'diajukan' => 'Tidak ada permintaan jemput baru\nPermintaan dari warga akan muncul di sini.',
        'diambil' => 'Tidak ada sampah yang menunggu ditimbang\nSampah yang sudah diambil bentor muncul di sini.',
        'dijadwalkan,menuju' => 'Tidak ada penjemputan terjadwal\nTugaskan bentor dari permintaan baru.',
        _ => 'Belum ada riwayat penjemputan\nPenjemputan yang selesai atau ditolak tercatat di sini.',
      },
      itemBuilder: (context, p, segarkan) => _KartuJemputBs(
        penjemputan: p,
        titikBank: titikBank,
        catat: catat,
        segarkan: () {
          segarkan();
          _segarkanRingkasan(ref);
        },
      ),
    );
  }
}

/// Kartu penjemputan untuk pengelola: siapa, di mana, seberapa jauh, lalu aksi sesuai status.
class _KartuJemputBs extends ConsumerWidget {
  const _KartuJemputBs({required this.penjemputan, required this.titikBank, required this.catat, required this.segarkan});

  final Penjemputan penjemputan;
  final LatLng? titikBank;
  final Future<void> Function([Penjemputan?]) catat;
  final VoidCallback segarkan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = penjemputan;
    final jarak = titikBank == null
        ? null
        : jarakKm(const Distance().as(LengthUnit.Meter, titikBank!, LatLng(p.lat, p.lng)) / 1000);
    final hp = p.warga?.phone;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                FotoProfil(nama: p.warga?.name, url: p.warga?.fotoUrl),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.warga?.name ?? '-', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      Text(
                        'Diajukan ${waktuRamah(p.createdAt)}',
                        style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                      ),
                    ],
                  ),
                ),
                LabelStatus(labelStatusJemput[p.status] ?? p.status, warna: warnaStatus(p.status)),
              ],
            ),
            // Penghitung waktu seperti pesanan di aplikasi mitra: berapa lama warga menunggu
            if (p.status == 'diajukan' && p.createdAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Align(alignment: Alignment.centerLeft, child: ChipTunggu(sejak: p.createdAt!, label: 'Menunggu')),
              ),
            const SizedBox(height: 10),
            _BarisInfo(
              ikon: Icons.location_on_outlined,
              teks: jarak == null ? p.alamat : '${p.alamat} · $jarak dari bank',
            ),
            if (p.perkiraanKg != null) _BarisInfo(ikon: Icons.scale_outlined, teks: 'Perkiraan ${kg(p.perkiraanKg)}'),
            if (p.catatan != null && p.catatan!.isNotEmpty)
              _BarisInfo(ikon: Icons.sticky_note_2_outlined, teks: 'Catatan: ${p.catatan}'),
            if (p.jadwalAt != null)
              _BarisInfo(
                ikon: Icons.two_wheeler,
                teks: 'Jadwal ${waktuRamah(p.jadwalAt)} · ${p.driver?.name ?? ''} (${p.platNomor ?? ''})',
              ),
            // Seperti order ojek: pengelola tahu bentor sudah melihat dan menerima tugasnya
            if (p.status == 'dijadwalkan')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: p.diterimaAt == null
                    ? _BelumDiterima(penjemputan: p, segarkan: segarkan)
                    : _BarisInfo(ikon: Icons.check_circle_outline, teks: 'Diterima bentor ${waktuRamah(p.diterimaAt)}'),
              ),
            // Bentor sudah tiba dan menunggu warga menyerahkan sampah
            if (p.sudahSampai)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: _BarisInfo(ikon: Icons.where_to_vote_outlined, teks: 'Bentor sudah sampai ${waktuRamah(p.sampaiAt)}'),
              ),
            if (hp != null)
              _BarisInfo(
                ikon: Icons.phone_outlined,
                teks: hp,
                onTap: () => launchUrl(Uri(scheme: 'tel', path: hp), mode: LaunchMode.externalApplication),
              ),
            if (p.fotoUrl != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    p.fotoUrl!,
                    height: 120,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            if (p.rating != null) RingkasPenilaian(rating: p.rating!, ulasan: p.ulasan),
            if (p.fotoBuktiUrl != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Foto bukti dari bentor',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: TemaAplikasi.redup),
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        p.fotoBuktiUrl!,
                        height: 120,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Text('Foto bukti tidak dapat dimuat.', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ),
            if (p.status == 'diajukan' && p.kendala != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    const Icon(Icons.report_problem_outlined, size: 18, color: TemaAplikasi.kuningTua),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Gagal dijemput: ${p.kendala}. Jadwalkan ulang.',
                        style: const TextStyle(fontSize: 12.5, color: TemaAplikasi.kuningTua),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            _AksiJemput(penjemputan: p, catat: catat, segarkan: segarkan),
          ],
        ),
      ),
    );
  }
}

/// Tugas yang belum diterima bentor, dengan lama menunggunya. Lewat 10 menit muncul
/// tombol Alihkan, seperti order yang dialihkan ke driver lain.
class _BelumDiterima extends ConsumerWidget {
  const _BelumDiterima({required this.penjemputan, required this.segarkan});

  static const _batas = Duration(minutes: 10);

  final Penjemputan penjemputan;
  final VoidCallback segarkan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = penjemputan;
    final sejak = p.dijadwalkanAt;
    final lama = sejak == null ? Duration.zero : DateTime.now().difference(sejak);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (sejak == null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(99)),
            child: const Text(
              'Menunggu diterima bentor',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: TemaAplikasi.kuningTua),
            ),
          )
        else
          ChipTunggu(sejak: sejak, label: 'Menunggu diterima bentor', kuning: _batas, merah: _batas * 2),
        if (lama >= _batas)
          OutlinedButton.icon(
            onPressed: () async {
              if (await tugaskanJemput(context, ref, p, ulang: true)) segarkan();
            },
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 12)),
            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
            label: const Text('Alihkan'),
          ),
      ],
    );
  }
}

class _BarisInfo extends StatelessWidget {
  const _BarisInfo({required this.ikon, required this.teks, this.onTap});

  final IconData ikon;
  final String teks;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isi = Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, size: 16, color: onTap == null ? TemaAplikasi.redup : TemaAplikasi.hijau),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              teks,
              style: TextStyle(
                fontSize: 13,
                color: onTap == null ? TemaAplikasi.teks : TemaAplikasi.hijau,
                fontWeight: onTap == null ? FontWeight.w400 : FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    return onTap == null ? isi : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(8), child: isi);
  }
}

/// Tombol sesuai status: jadwalkan/tolak, jadwal ulang/batalkan, lacak bentor, atau catat setoran.
class _AksiJemput extends ConsumerWidget {
  const _AksiJemput({required this.penjemputan, required this.catat, required this.segarkan});

  final Penjemputan penjemputan;
  final Future<void> Function([Penjemputan?]) catat;
  final VoidCallback segarkan;

  Future<String?> _mintaAlasan(BuildContext context, {String judul = 'Tolak penjemputan', String ya = 'Tolak'}) {
    final teks = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => DialogAplikasi(
        judul: judul,
        isi: TextField(controller: teks, autofocus: true, decoration: const InputDecoration(labelText: 'Alasan')),
        aksi: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.pop(c, teks.text.trim().isEmpty ? null : teks.text.trim()),
            child: Text(ya),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = penjemputan;
    final repo = ref.read(bankSampahRepositoryProvider);
    const kecil = Size(0, 42);
    return switch (p.status) {
      'diajukan' => Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () async {
                final alasan = await _mintaAlasan(context);
                if (alasan == null || !context.mounted) return;
                final ok = await jalankan(context, () => repo.tolakJemput(p.id, alasan), sukses: 'Penjemputan ditolak.');
                if (ok) segarkan();
              },
              child: const Text('Tolak'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: kecil),
              onPressed: () async {
                if (await tugaskanJemput(context, ref, p)) segarkan();
              },
              child: const Text('Jadwalkan'),
            ),
          ],
        ),
      'dijadwalkan' => Wrap(
          // Tombol turun baris di layar sempit, tidak meluap
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              onPressed: () async {
                final alasan = await _mintaAlasan(context, judul: 'Batalkan penjemputan', ya: 'Batalkan');
                if (alasan == null || !context.mounted) return;
                final ok = await jalankan(
                  context,
                  () => repo.batalkanJemput(p.id, alasan),
                  sukses: 'Penjemputan dibatalkan. Warga dan bentor sudah dikabari.',
                );
                if (ok) segarkan();
              },
              child: const Text('Batalkan'),
            ),
            FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: kecil),
              onPressed: () async {
                if (await tugaskanJemput(context, ref, p, ulang: true)) segarkan();
              },
              child: const Text('Jadwal ulang'),
            ),
          ],
        ),
      'menuju' => Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => context.push('/bs/jemput/${p.id}/lacak'),
            icon: const Icon(Icons.share_location, size: 18),
            label: const Text('Lacak bentor'),
          ),
        ),
      'diambil' => Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: kecil),
            onPressed: () async {
              await catat(p);
              segarkan();
            },
            icon: const Icon(Icons.scale),
            label: const Text('Catat Setoran'),
          ),
        ),
      _ => const SizedBox.shrink(),
    };
  }
}

/// Tab Kelola: profil pengelola, menu operasional dalam kisi per kelompok, lalu akun.
class _KelolaBs extends ConsumerWidget {
  const _KelolaBs();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    final d = ref.watch(dashboardBsProvider).value;
    final menunggu = d?.penarikanDiajukan ?? 0;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(dashboardBsProvider);
        await ref.read(dashboardBsProvider.future);
      },
      child: ListView(
        padding: paddingAman(context, dasar: const EdgeInsets.only(bottom: 24)),
        children: [
          KepalaProfil(
            nama: user?.name ?? 'Pengelola',
            keterangan: user?.bankSampah?.nama ?? 'Bank sampah',
            label: ['Pengelola', ?user?.bankSampah?.kode],
            fotoUrl: user?.fotoUrl,
            onUbahFoto: () => ubahFotoProfil(context, ref),
            onUbah: () => context.push('/akun'),
            kartu: Row(
              children: [
                Expanded(child: AngkaProfil(label: 'Nasabah', nilai: angka(d?.jumlahNasabah ?? 0))),
                Expanded(flex: 2, child: AngkaProfil(label: 'Saldo nasabah', nilai: rupiah(d?.totalSaldoNasabah ?? 0))),
                Expanded(child: AngkaProfil(label: 'Minta tarik', nilai: angka(menunggu), penting: menunggu > 0)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _KelompokMenu('Keuangan', [
                  _UbinMenu(
                    Icons.account_balance_wallet_outlined,
                    'Penarikan saldo',
                    warna: TemaAplikasi.kuningTua,
                    lencana: menunggu,
                    onTap: () async {
                      await context.push('/bs/penarikan');
                      ref.invalidate(dashboardBsProvider);
                    },
                  ),
                  _UbinMenu(Icons.account_balance_outlined, 'Buku kas', warna: TemaAplikasi.hijau, onTap: () => context.push('/bs/kas')),
                  _UbinMenu(Icons.summarize_outlined, 'Laporan bulanan', warna: TemaAplikasi.hijauPekat, onTap: () => context.push('/bs/laporan')),
                ]),
                _KelompokMenu('Setoran dan gudang', [
                  _UbinMenu(Icons.receipt_long_outlined, 'Riwayat setoran', warna: const Color(0xFF7C3AED), onTap: () => context.push('/bs/setoran')),
                  _UbinMenu(Icons.warehouse_outlined, 'Stok gudang', warna: const Color(0xFFEA580C), onTap: () => context.push('/bs/stok')),
                  _UbinMenu(Icons.factory_outlined, 'Jual ke pengepul', warna: const Color(0xFF0E7490), onTap: () => context.push('/bs/pengepul')),
                ]),
                _KelompokMenu('Armada', [
                  _UbinMenu(Icons.radar_rounded, 'Peta armada', warna: TemaAplikasi.hijau, onTap: () => context.push('/bs/armada')),
                  _UbinMenu(Icons.leaderboard_outlined, 'Kinerja bentor', warna: const Color(0xFF0E7490), onTap: () => context.push('/bs/kinerja-bentor')),
                  _UbinMenu(Icons.two_wheeler_outlined, 'Kelola bentor', warna: TemaAplikasi.hijauPekat, onTap: () => context.push('/bs/bentor')),
                ]),
                _KelompokMenu('Operasional', [
                  _UbinMenu(Icons.sell_outlined, 'Atur harga', warna: TemaAplikasi.kuningTua, onTap: () => context.push('/bs/harga')),
                  _UbinMenu(Icons.map_outlined, 'Peta wilayah', warna: const Color(0xFF7C3AED), onTap: () => context.push('/bs/peta')),
                ]),
                GrupPengaturan('Akun', [
                  ButirPengaturan(
                    Icons.storefront_outlined,
                    'Profil bank sampah',
                    keterangan: 'Nomor HP publik, jam buka, dan alamat',
                    onTap: () => context.push('/bs/profil-bank'),
                  ),
                  ButirPengaturan(Icons.person_outline, 'Ubah profil', onTap: () => context.push('/akun')),
                  ButirPengaturan(Icons.lock_outline, 'Ganti password', onTap: () => context.push('/akun/password')),
                  ButirPengaturan(
                    Icons.devices_outlined,
                    'Perangkat aktif',
                    keterangan: 'Lihat dan keluarkan perangkat lain',
                    onTap: () => context.push('/akun/perangkat'),
                  ),
                ]),
                GrupPengaturan('Bantuan', [
                  ButirPengaturan(
                    Icons.live_help_outlined,
                    'Pusat bantuan',
                    keterangan: 'Setoran, penugasan bentor, penarikan, dan harga',
                    onTap: () => context.push('/akun/bantuan'),
                  ),
                  ButirPengaturan(Icons.privacy_tip_outlined, 'Kebijakan privasi', onTap: () => context.push('/akun/privasi')),
                  ButirPengaturan(Icons.info_outline, 'Tentang aplikasi', onTap: () => context.push('/akun/tentang')),
                ]),
                KakiProfil(onKeluar: () => ref.read(authProvider.notifier).logout()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu kelompok menu dalam kisi tiga kolom.
class _KelompokMenu extends StatelessWidget {
  const _KelompokMenu(this.judul, this.isi);

  final String judul;
  final List<Widget> isi;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Semantics(
                header: true,
                child: Text(
                  judul.toUpperCase(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .6, color: TemaAplikasi.redup),
                ),
              ),
            ),
            LayoutBuilder(
              builder: (context, batas) {
                const kolom = 3;
                const jarak = 10.0;
                final lebar = (batas.maxWidth - jarak * (kolom - 1)) / kolom;
                return Wrap(
                  spacing: jarak,
                  runSpacing: jarak,
                  children: [for (final u in isi) SizedBox(width: lebar, child: u)],
                );
              },
            ),
          ],
        ),
      );
}

class _UbinMenu extends StatelessWidget {
  const _UbinMenu(this.ikon, this.label, {required this.onTap, this.lencana = 0, this.warna = TemaAplikasi.hijau});

  final IconData ikon;
  final String label;
  final VoidCallback onTap;
  final int lencana;

  /// Warna ikon dan rona ubin; sama dengan Akses cepat di beranda untuk menu yang sama.
  final Color warna;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: lencana > 0 ? '$label, ${angka(lencana)} menunggu' : label,
        excludeSemantics: true,
        child: TekanSkala(
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: TemaAplikasi.garis),
                  gradient: LinearGradient(
                    colors: [Colors.white, warna.withValues(alpha: .07)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 104),
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
                  child: Column(
                    children: [
                      Badge(
                        isLabelVisible: lencana > 0,
                        label: Text(angka(lencana)),
                        backgroundColor: const Color(0xFFDC2626),
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [warna.withValues(alpha: .2), warna.withValues(alpha: .08)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Icon(ikon, color: warna, size: 23),
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
