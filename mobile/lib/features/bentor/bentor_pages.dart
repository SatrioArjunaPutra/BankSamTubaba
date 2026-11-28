import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart' show HapticFeedback, SystemUiOverlayStyle;
import 'package:flutter_map/flutter_map.dart' show Marker, Polyline, StrokePattern;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/daftar_berhalaman.dart';
import '../../core/foto_profil.dart';
import '../../core/format.dart';
import '../../core/komponen_ui.dart';
import '../../core/models/bank_sampah.dart';
import '../../core/models/operasional.dart';
import '../../core/models/transaksi.dart';
import '../../core/peta.dart';
import '../../core/profil_ui.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../akun/akun_pages.dart';
import '../auth/auth_controller.dart';
import '../pemberitahuan/pemberitahuan_pages.dart';
import 'berbagi_lokasi.dart';

final armadaBentorProvider = FutureProvider.autoDispose<Armada>(
  (ref) => ref.watch(bentorRepositoryProvider).armada(),
);

final _selesaiBentorProvider = FutureProvider.autoDispose<int>(
  (ref) async => (await ref.watch(bentorRepositoryProvider).tugas(status: 'selesai')).total,
);

/// Rekap kerja hari ini dan bulan ini untuk beranda, kinerja, dan profil.
final _rekapBentorProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(bentorRepositoryProvider).rekap(),
);

/// Bank sampah tempat bentor bekerja: titik markas dan jam buka di peta beranda.
final _bankBentorProvider = FutureProvider.autoDispose<BankSampah?>((ref) async {
  final id = ref.watch(authProvider).value?.bankSampah?.id;
  if (id == null) return null;
  return ref.watch(umumRepositoryProvider).detailBankSampah(id);
});

/// Bank sampah lebih jauh dari ini tidak ikut dipaskan di peta agar radar tidak mengecil.
const _batasMeterBank = 8000.0;

/// Pemeriksaan tugas baru selama beranda terbuka (polling, bukan push).
const _intervalTugas = Duration(seconds: 20);

/// Jarak garis lurus dari posisi bentor ke rumah warga dalam meter; null bila posisi belum diketahui.
double? _meterDari(LatLng? posisi, Penjemputan t) =>
    posisi == null ? null : const Distance().as(LengthUnit.Meter, posisi, LatLng(t.lat, t.lng));

Future<void> _bukaNavigasi(BuildContext context, Penjemputan t) async {
  final ok = await launchUrl(
    Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${t.lat},${t.lng}'),
    mode: LaunchMode.externalApplication,
  ).catchError((_) => false);
  if (!ok && context.mounted) tampilPesan(context, 'Tidak bisa membuka Google Maps.', gagal: true);
}

/// Aplikasi bentor bergaya driver: Beranda (peta + tugas), Pesan, Kinerja, Profil.
class BentorBerandaPage extends ConsumerStatefulWidget {
  const BentorBerandaPage({super.key});

  @override
  ConsumerState<BentorBerandaPage> createState() => _BentorBerandaPageState();
}

class _BentorBerandaPageState extends ConsumerState<BentorBerandaPage> with WidgetsBindingObserver {
  int _tab = 0;
  List<Penjemputan>? _tugas;
  String? _galat;
  Set<int>? _dikenal;
  Timer? _timer;
  bool _foreground = true;

  /// Urut tugas dari yang terdekat ke posisi bentor (bukan jadwal).
  bool _terdekat = false;

  /// Posisi bentor untuk jarak ke tiap warga; diambil otomatis, paling sering tiap 2 menit.
  LatLng? _posisi;
  DateTime? _waktuPosisi;
  MasalahLokasi? _masalahGps;
  bool _mencariPosisi = false;

  /// Fokus "Posisiku": peta dibangun ulang berpusat di sini; kosong lagi saat daftar tugas berubah.
  LatLng? _fokus;
  int _versiPeta = 0;
  String? _tugasSebelumnya;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _muat();
    _aturTimer();
    // Seperti aplikasi driver: posisi bentor tampil di peta sejak dibuka
    WidgetsBinding.instance.addPostFrameCallback((_) => _ambilPosisi());
    // Selama online lokasi dibagikan ke bank sampah; istirahat menghentikannya
    ref.listenManual(armadaBentorProvider, (_, armada) {
      final status = armada.value?.status;
      if (status == null) return;
      unawaited(ref.read(berbagiLokasiProvider.notifier).sesuaikan(online: status != 'nonaktif'));
    }, fireImmediately: true);
  }

  /// Ambil posisi GPS tanpa menahan layar. Tanpa [paksa], tidak mencoba lagi bila
  /// GPS mati atau izin ditolak agar bentor tidak terus ditanya.
  Future<void> _ambilPosisi({bool paksa = false}) async {
    if (_mencariPosisi) return;
    final terakhir = _waktuPosisi;
    if (!paksa && terakhir != null && DateTime.now().difference(terakhir) < const Duration(minutes: 2)) return;
    if (!paksa && _masalahGps != null && _masalahGps != MasalahLokasi.tidakDitemukan) return;
    _mencariPosisi = true;
    final hasil = await ref.read(lokasiSaatIniProvider)();
    _mencariPosisi = false;
    if (!mounted) return;
    setState(() {
      if (hasil.titik != null) {
        _posisi = hasil.titik;
        _waktuPosisi = DateTime.now();
      }
      _masalahGps = hasil.masalah;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _muat();
    _aturTimer();
  }

  /// Berjalan di semua tab: tugas baru dan pesan warga tetap terpantau.
  void _aturTimer() {
    _timer?.cancel();
    _timer = _foreground ? Timer.periodic(_intervalTugas, (_) => _muat()) : null;
  }

  Future<void> _muat() async {
    try {
      final hasil = (await ref.read(bentorRepositoryProvider).tugas()).items;
      if (!mounted) return;
      final dikenal = _dikenal;
      if (dikenal == null) _lanjutkanPerjalanan(hasil);
      final baru = dikenal == null ? const <Penjemputan>[] : hasil.where((t) => !dikenal.contains(t.id)).toList();
      setState(() {
        _tugas = hasil;
        _galat = null;
        _dikenal = {...?dikenal, ...hasil.map((t) => t.id)};
        // Daftar tugas berubah: kembali memaskan kamera ke semua titik, bukan fokus "Posisiku"
        final idLama = _tugasSebelumnya;
        final idBaru = hasil.map((t) => t.id).join(',');
        if (idLama != null && idLama != idBaru) _fokus = null;
        _tugasSebelumnya = idBaru;
      });
      if (hasil.isNotEmpty) unawaited(_ambilPosisi());
      if (baru.isNotEmpty) {
        ref.invalidate(armadaBentorProvider);
        _beritahuTugasBaru(baru);
      }
    } catch (e) {
      if (mounted) setState(() => _galat = pesanDari(e));
    }
  }

  /// Tugas baru masuk: layar penuh yang bergetar seperti order masuk di aplikasi driver.
  Future<void> _beritahuTugasBaru(List<Penjemputan> baru) async {
    final belum = baru.where((t) => t.belumDiterima).toList();
    // Jangan menutupi halaman tugas yang sedang dijalankan; cukup getar
    if (belum.isEmpty || !(ModalRoute.of(context)?.isCurrent ?? false)) {
      HapticFeedback.heavyImpact();
      return;
    }
    await _tawarkan(belum.first, jumlahBaru: belum.length, masuk: true);
  }

  /// Layar tawaran tugas: terima dengan geser, lihat detailnya dulu, atau kembalikan.
  /// [masuk]: tugas baru saja masuk, jadi layar bergetar seperti order masuk.
  Future<void> _tawarkan(Penjemputan t, {int jumlahBaru = 1, bool masuk = false}) async {
    final hasil = await Navigator.of(context).push<_HasilTawaran>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _TawaranTugasPage(tugas: t, posisi: _posisiKini, jumlahBaru: jumlahBaru, getar: masuk),
      ),
    );
    if (!mounted) return;
    if (hasil == _HasilTawaran.detail) {
      await _buka(t);
    } else if (hasil != null) {
      ref.invalidate(armadaBentorProvider);
      await _muat();
    }
  }

  /// Seperti aplikasi driver: dibuka ulang saat perjalanan berjalan (mis. aplikasi
  /// tertutup ketika bentor di Google Maps) langsung kembali ke layar perjalanan.
  void _lanjutkanPerjalanan(List<Penjemputan> tugas) {
    final jalan = tugas.where((t) => t.status == 'menuju' || t.status == 'diambil').firstOrNull;
    if (jalan == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tab == 0 && (ModalRoute.of(context)?.isCurrent ?? false)) _buka(jalan);
    });
  }

  /// Pusatkan peta ke posisi bentor (tombol "Posisiku").
  Future<void> _keposisiku() async {
    await _ambilPosisi(paksa: true);
    final posisi = _posisiKini;
    if (!mounted) return;
    if (posisi == null) {
      tampilPesan(context, _masalahGps?.pesan ?? 'Lokasi belum ditemukan.', gagal: true);
      return;
    }
    setState(() {
      _fokus = posisi;
      _versiPeta++;
    });
  }

  /// Posisi terbaru: dari berbagi lokasi saat menuju, atau dari pengambilan GPS biasa.
  LatLng? get _posisiKini => ref.read(berbagiLokasiProvider).posisi ?? _posisi;

  Future<void> _aturUrutan(bool terdekat) async {
    if (!terdekat) {
      setState(() => _terdekat = false);
      return;
    }
    await _ambilPosisi(paksa: true);
    if (!mounted) return;
    if (_posisiKini == null) {
      tampilPesan(context, _masalahGps?.pesan ?? 'Lokasi belum ditemukan.', gagal: true);
      return;
    }
    setState(() => _terdekat = true);
  }

  List<Penjemputan> get _urut {
    final daftar = [...?_tugas];
    final posisi = _posisiKini;
    if (_terdekat && posisi != null) {
      const jarak = Distance();
      daftar.sort((a, b) => jarak
          .as(LengthUnit.Meter, posisi, LatLng(a.lat, a.lng))
          .compareTo(jarak.as(LengthUnit.Meter, posisi, LatLng(b.lat, b.lng))));
    }
    // Tugas yang sedang berjalan selalu di depan
    daftar.sort((a, b) => (a.status == 'dijadwalkan' ? 1 : 0).compareTo(b.status == 'dijadwalkan' ? 1 : 0));
    return daftar;
  }

  Future<void> _buka(Penjemputan t) async {
    final hasil = await context.push<Object?>('/bentor/tugas/${t.id}', extra: t);
    if (!mounted) return;
    await _muat();
    ref.invalidate(armadaBentorProvider);
    ref.invalidate(_selesaiBentorProvider);
    ref.invalidate(_rekapBentorProvider);
    if (hasil is Setoran && mounted) await _rayakan(t, hasil);
  }

  /// Layar "Penjemputan selesai", lalu langsung diarahkan ke tugas berikutnya bila ada.
  Future<void> _rayakan(Penjemputan selesai, Setoran setoran) async {
    final berikut = _urut.where((t) => t.id != selesai.id).firstOrNull;
    final lanjut = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _SelesaiTugasPage(tugas: selesai, setoran: setoran, berikut: berikut, posisi: _posisiKini),
      ),
    );
    if (lanjut == true && berikut != null && mounted) await _buka(berikut);
  }

  Future<void> _aktif(bool aktif) async {
    // Berhenti menerima tugas harus disengaja, bukan tersentuh tanpa sadar
    if (!aktif &&
        !await konfirmasi(
          context,
          'Istirahat dulu?',
          'Bank sampah tidak akan menugaskanmu sampai kamu aktif lagi.',
          ya: 'Istirahat',
        )) {
      return;
    }
    if (!mounted) return;
    final ok = await jalankan(
      context,
      () => ref.read(bentorRepositoryProvider).ubahStatusArmada(aktif ? 'siaga' : 'nonaktif'),
      sukses: aktif ? 'Kamu online. Siap menerima tugas.' : 'Kamu sedang istirahat.',
    );
    if (ok) ref.invalidate(armadaBentorProvider);
  }

  @override
  Widget build(BuildContext context) {
    final armada = ref.watch(armadaBentorProvider).value;
    final rekap = ref.watch(_rekapBentorProvider).value;
    // Menjaga layanan berbagi lokasi tetap hidup selama aplikasi bentor terbuka
    final berbagi = ref.watch(berbagiLokasiProvider);
    final belumDibaca = (_tugas ?? const <Penjemputan>[]).fold<int>(0, (n, t) => n + t.pesanBelumDibaca);
    return Scaffold(
      extendBody: true,
      bottomNavigationBar: NavigasiPill(
        index: _tab,
        angka: {1: belumDibaca},
        onPilih: (i) {
          if (i == _tab) return;
          setState(() => _tab = i);
          if (i <= 1) _muat();
          if (i == 2) ref.invalidate(_rekapBentorProvider);
        },
        tujuan: const [
          (ikon: Icons.home_outlined, label: 'Beranda'),
          (ikon: Icons.chat_bubble_outline, label: 'Pesan'),
          (ikon: Icons.insights_outlined, label: 'Kinerja'),
          (ikon: Icons.person_outline, label: 'Profil'),
        ],
      ),
      body: PindahTab(
        indeks: _tab,
        child: switch (_tab) {
          1 => _PesanBentor(
              tugas: _tugas,
              galat: _galat,
              onSegarkan: _muat,
              onBuka: (t) async {
                await context.push('/bentor/tugas/${t.id}/chat');
                if (mounted) await _muat();
              },
            ),
          2 => _KinerjaBentor(rekap: rekap),
          3 => _ProfilBentor(armada: armada, selesai: ref.watch(_selesaiBentorProvider).value, bulanIni: rekap?.bulanIni),
          _ => _berandaDriver(armada, rekap, berbagi, ref.watch(_bankBentorProvider).value),
        },
      ),
    );
  }

  /// Beranda seperti aplikasi driver. Tanpa tugas: peta dengan radar "menunggu tugas"
  /// (online) atau peta pudar (istirahat) dan panel ringkas. Ada tugas: titik bernomor
  /// di peta dan lembar tugas yang bisa ditarik.
  Widget _berandaDriver(Armada? armada, RekapBentor? rekap, KeadaanBerbagi berbagi, BankSampah? bank) {
    final tugas = _urut;
    final posisi = berbagi.posisi ?? _posisi;
    final layar = MediaQuery.sizeOf(context);
    final atas = MediaQuery.paddingOf(context).top;
    final adaTugas = tugas.isNotEmpty;
    final tanpaTugas = _tugas != null && !adaTugas;
    final istirahat = armada?.status == 'nonaktif';
    final markas = bank?.lat == null || bank?.lng == null ? null : LatLng(bank!.lat!, bank.lng!);
    final meterKeBank = posisi == null || markas == null ? null : const Distance().as(LengthUnit.Meter, posisi, markas);
    // Markas ikut dipaskan bila dekat; bila jauh peta tetap berpusat di bentor
    final paskanMarkas = markas != null && (meterKeBank == null || meterKeBank <= _batasMeterBank);
    final radar = tanpaTugas && !istirahat && posisi != null;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Stack(
        children: [
          // Ada tugas: peta berakhir di batas lembar terendah agar titik tunggal tetap terlihat
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: adaTugas ? layar.height * .3 : 0,
            // Kunci berubah saat tugas, posisi, markas, atau fokus berubah: kamera dipaskan ulang
            child: PetaOsm(
              key: ValueKey('${tugas.map((t) => t.id).join(',')}-${posisi != null}-${markas != null}-$_versiPeta'),
              pusat: _fokus ?? (adaTugas ? LatLng(tugas.first.lat, tugas.first.lng) : (posisi ?? markas ?? pusatTubaba)),
              zoom: _fokus != null ? 16 : (adaTugas || posisi != null ? 15 : (markas != null ? 14 : 10)),
              batas: _fokus != null
                  ? const []
                  : adaTugas
                      ? [for (final t in tugas) LatLng(t.lat, t.lng), ?posisi]
                      : [?posisi, if (paskanMarkas) markas],
              // Ruang bebas peta: di bawah kartu status, di atas lembar tugas atau panel ringkas
              paddingBatas: adaTugas
                  ? EdgeInsets.fromLTRB(48, atas + 110, 48, layar.height * .25 + 40)
                  : EdgeInsets.fromLTRB(72, atas + 130, 72, layar.height * .4 + 40),
              penanda: [
                if (markas != null) _penandaMarkas(markas),
                // Titik jemput bernomor sesuai urutan di panel, seperti rute multi-order
                for (final (i, t) in tugas.indexed) _penandaTugas(i + 1, t, () => _buka(t)),
                if (posisi != null) radar ? _penandaRadar(posisi) : _penandaBentor(posisi, redup: istirahat && tanpaTugas),
              ],
            ),
          ),
          // Istirahat tanpa tugas: peta dipudarkan seperti mode offline aplikasi driver
          if (istirahat && tanpaTugas)
            Positioned.fill(
              child: IgnorePointer(child: ColoredBox(color: Colors.white.withValues(alpha: .55))),
            ),
          Positioned(
            left: 14,
            right: 14,
            top: atas + 10,
            child: _KartuStatus(armada: armada, lonceng: _lonceng()),
          ),
          Positioned(
            right: 14,
            top: atas + 104,
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              elevation: 4,
              child: IconButton(
                tooltip: 'Posisiku',
                onPressed: _keposisiku,
                icon: const Icon(Icons.my_location, color: TemaAplikasi.hijauPekat),
              ),
            ),
          ),
          if (adaTugas)
            _lembarTugas(tugas, armada, rekap, berbagi)
          else
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _PanelBawah(
                children: [
                  ..._peringatan(berbagi),
                  // Berganti halus antara memuat, menunggu, dan istirahat: memudar sambil menyesuaikan tinggi
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 380),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (anak, gerak) => FadeTransition(
                      opacity: gerak,
                      child: SizeTransition(sizeFactor: gerak, alignment: Alignment.topCenter, child: anak),
                    ),
                    child: _tugas == null
                        ? KeyedSubtree(
                            key: const ValueKey('memuat'),
                            child: _galat != null
                                ? PesanGagal(pesan: _galat!, onUlang: _muat)
                                : const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                          )
                        : istirahat
                            ? _PanelIstirahat(key: const ValueKey('istirahat'), rekap: rekap, onAktif: () => _aktif(true))
                            : _PanelMenunggu(
                                key: const ValueKey('menunggu'),
                                namaBank: bank?.nama ?? ref.watch(authProvider).value?.bankSampah?.nama ?? 'bank sampah',
                                bank: bank,
                                meterKeBank: meterKeBank,
                                rekap: rekap,
                                // Saat bertugas status tidak bisa diubah sampai perjalanan selesai
                                onIstirahat: armada == null || armada.status == 'bertugas' ? null : () => _aktif(false),
                              ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Pita peringatan koneksi dan GPS, di puncak panel ringkas maupun lembar tugas.
  List<Widget> _peringatan(KeadaanBerbagi berbagi) => [
        // Koneksi putus: data terakhir tetap tampil, pemeriksaan berjalan sendiri
        if (_galat != null && _tugas != null) ...[
          _Pemberitahuan(
            ikon: Icons.wifi_off_rounded,
            teks: 'Koneksi terputus. Menampilkan data terakhir, mencoba lagi otomatis.',
            merah: true,
            aksi: ('Coba lagi', _muat),
          ),
          const SizedBox(height: 12),
        ],
        if (_masalahGps != null && _masalahGps != MasalahLokasi.tidakDitemukan) ...[
          _Pemberitahuan(
            ikon: Icons.location_off_outlined,
            teks: 'GPS belum aktif, jarak dan lokasimu tidak terlihat. ${_masalahGps!.pesan}',
            merah: true,
            aksi: _masalahGps!.bukaPengaturan == null
                ? ('Coba lagi', () => _ambilPosisi(paksa: true))
                : ('Pengaturan', () async => _masalahGps!.bukaPengaturan!()),
          ),
          const SizedBox(height: 12),
        ],
      ];

  /// Lembar tugas yang bisa ditarik: ketersediaan, angka hari ini, tugas terdepan, lalu antrean.
  Widget _lembarTugas(List<Penjemputan> tugas, Armada? armada, RekapBentor? rekap, KeadaanBerbagi berbagi) =>
      DraggableScrollableSheet(
        initialChildSize: .55,
        minChildSize: .3,
        maxChildSize: .92,
        snap: true,
        builder: (context, gulir) => DecoratedBox(
          decoration: BoxDecoration(
            color: TemaAplikasi.latar,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            boxShadow: [
              BoxShadow(color: TemaAplikasi.hijauPekat.withValues(alpha: .18), blurRadius: 24, offset: const Offset(0, -6)),
            ],
          ),
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(_rekapBentorProvider);
              ref.invalidate(armadaBentorProvider);
              await _muat();
            },
            child: ListView(
              controller: gulir,
              // Kartu tugas tetap dibangun walau terdorong banner GPS/koneksi (pembaca layar ikut menemukannya)
              scrollCacheExtent: const ScrollCacheExtent.pixels(1200),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 120),
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 5,
                    decoration: BoxDecoration(color: TemaAplikasi.garis, borderRadius: BorderRadius.circular(9)),
                  ),
                ),
                const SizedBox(height: 14),
                ..._peringatan(berbagi),
                _BarisKetersediaan(armada: armada, onAktif: _aktif),
                const SizedBox(height: 12),
                _RingkasHariIni(rekap: rekap),
                // Warga hanya melihat lokasi saat bentor menuju rumahnya
                if (berbagi.aktif && tugas.any((t) => t.status == 'menuju')) ...[
                  const SizedBox(height: 12),
                  const _Pemberitahuan(
                    ikon: Icons.share_location,
                    teks: 'Lokasimu sedang dibagikan ke warga yang kamu tuju.',
                    hijau: true,
                  ),
                ],
                const SizedBox(height: 18),
                ..._isiTugas(tugas),
              ],
            ),
          ),
        ),
      );

  /// Tugas terdepan dalam kartu besar, lalu antrean bernomor sesuai titik di peta.
  List<Widget> _isiTugas(List<Penjemputan> tugas) {
    final utama = tugas.first;
    final antrean = tugas.skip(1).toList();
    return [
      JudulBagian(utama.status == 'dijadwalkan' ? 'Tugas berikutnya' : 'Sedang berjalan'),
      const SizedBox(height: 8),
      _KartuTugasUtama(
        tugas: utama,
        meter: _meterDari(_posisiKini, utama),
        onBuka: () => _buka(utama),
        onTerima: () => _tawarkan(utama),
      ),
      const SizedBox(height: 18),
      JudulBagian(antrean.isEmpty ? 'Urutan tugas' : 'Antrean · ${antrean.length}'),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Urut jadwal'),
            selected: !_terdekat,
            onSelected: (_) => _aturUrutan(false),
          ),
          ChoiceChip(
            avatar: const Icon(Icons.near_me_outlined, size: 16),
            label: const Text('Terdekat'),
            selected: _terdekat,
            onSelected: (_) => _aturUrutan(true),
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (antrean.isEmpty)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(16)),
          child: const Row(
            children: [
              Icon(Icons.inbox_outlined, color: TemaAplikasi.hijau),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Antrean kosong. Tugas baru dari bank sampah akan masuk ke sini.',
                  style: TextStyle(fontSize: 12.5, color: TemaAplikasi.hijauPekat),
                ),
              ),
            ],
          ),
        ),
      for (final (i, t) in antrean.indexed)
        _KartuAntrean(nomor: i + 2, tugas: t, meter: _meterDari(_posisiKini, t), onBuka: () => _buka(t)),
    ];
  }

  /// Lonceng pemberitahuan; pesan dari warga membuka chat, kabar lain menyegarkan tugas.
  Widget _lonceng() => Material(
        color: Colors.white,
        shape: const CircleBorder(),
        child: LoncengPemberitahuan(
          onBuka: (p) {
            if (p.tujuan['pesan_jemput'] case final id?) {
              context.push('/bentor/tugas/$id/chat');
              return;
            }
            setState(() => _tab = 0);
            _aturTimer();
            _muat();
          },
        ),
      );
}

/// Ikon bentor di peta; pudar saat istirahat.
Widget _ikonBentor({bool redup = false}) => Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: redup ? TemaAplikasi.redup : TemaAplikasi.hijauPekat,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Icon(Icons.two_wheeler, color: redup ? Colors.white : TemaAplikasi.limau, size: 19),
    );

Marker _penandaBentor(LatLng titik, {bool redup = false}) =>
    Marker(point: titik, width: 40, height: 40, child: _ikonBentor(redup: redup));

/// Bentor online tanpa tugas: gelombang radar seperti "mencari order" di aplikasi driver.
Marker _penandaRadar(LatLng titik) => Marker(
      point: titik,
      width: 170,
      height: 170,
      child: Semantics(
        label: 'Posisimu, menunggu tugas',
        child: Denyut(key: const ValueKey('radar-bentor'), warna: TemaAplikasi.hijau, jariAwal: 20, child: _ikonBentor()),
      ),
    );

/// Markas bentor: bank sampah tempatnya bekerja.
Marker _penandaMarkas(LatLng titik) => penandaPin(titik, warna: TemaAplikasi.kuningTua, ikon: Icons.warehouse_rounded);

/// Kartu kain di atas peta: identitas bentor, status saat ini, dan lonceng.
class _KartuStatus extends ConsumerWidget {
  const _KartuStatus({required this.armada, required this.lonceng});

  final Armada? armada;
  final Widget lonceng;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = armada;
    final user = ref.watch(authProvider).value;
    final nama = user?.name ?? 'Bentor';
    final (label, warna, latar) = switch (a?.status) {
      'siaga' => ('Online', TemaAplikasi.hijauPekat, TemaAplikasi.limau),
      'bertugas' => ('Bertugas', TemaAplikasi.hijauPekat, const Color(0xFFFDE68A)),
      'nonaktif' => ('Istirahat', Colors.white, Colors.white.withValues(alpha: .18)),
      _ => ('Memuat…', Colors.white, Colors.white.withValues(alpha: .18)),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      decoration: kainTubaba.copyWith(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .22), blurRadius: 18, offset: const Offset(0, 8))],
      ),
      child: Row(
        children: [
          FotoProfil(nama: nama, url: user?.fotoUrl, ukuran: 44, bingkai: Colors.white),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      label: 'Status $label',
                      excludeSemantics: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: latar, borderRadius: BorderRadius.circular(99)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 5),
                            Text(label, style: TextStyle(color: warna, fontSize: 11, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [?a?.platNomor, ?user?.bankSampah?.nama].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          lonceng,
        ],
      ),
    );
  }
}

/// Ketersediaan di puncak lembar tugas, dalam jangkauan jempol: tugas baru tetap bisa
/// masuk, atau sedang istirahat. Masuk istirahat selalu lewat konfirmasi; saat
/// bertugas status tidak bisa diubah sampai perjalanan selesai.
class _BarisKetersediaan extends StatelessWidget {
  const _BarisKetersediaan({required this.armada, required this.onAktif});

  final Armada? armada;
  final ValueChanged<bool> onAktif;

  @override
  Widget build(BuildContext context) {
    final a = armada;
    if (a == null) return const SizedBox(height: 44);
    final istirahat = a.status == 'nonaktif';
    final bertugas = a.status == 'bertugas';
    final warna = istirahat ? TemaAplikasi.redup : (bertugas ? TemaAplikasi.kuningTua : TemaAplikasi.hijau);
    final teks = Text(
      istirahat
          ? 'Kamu istirahat. Tugas baru tidak masuk, tugas di bawah tetap dijalankan.'
          : bertugas
              ? 'Sedang bertugas. Selesaikan perjalanan untuk bisa istirahat.'
              : 'Online. Tugas baru dari bank sampah tetap bisa masuk.',
      style: const TextStyle(fontSize: 12.5, height: 1.35, color: TemaAplikasi.teks),
    );
    final titik = Container(width: 10, height: 10, decoration: BoxDecoration(color: warna, shape: BoxShape.circle));
    if (istirahat) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [titik, const SizedBox(width: 10), Expanded(child: teks)]),
          const SizedBox(height: 10),
          Tooltip(
            message: 'Ketersediaan menerima tugas',
            child: FilledButton.icon(
              onPressed: () => onAktif(true),
              style: FilledButton.styleFrom(
                backgroundColor: TemaAplikasi.hijauPekat,
                foregroundColor: TemaAplikasi.limau,
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.power_settings_new_rounded, size: 20),
              label: const Text('Mulai terima tugas'),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        titik,
        const SizedBox(width: 10),
        Expanded(child: teks),
        if (!bertugas) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: 'Ketersediaan menerima tugas',
            child: OutlinedButton.icon(
              onPressed: () => onAktif(false),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                backgroundColor: Colors.white,
              ),
              icon: const Icon(Icons.pause_rounded, size: 18),
              label: const Text('Istirahat'),
            ),
          ),
        ],
      ],
    );
  }
}

/// Panel putih di dasar beranda saat belum ada tugas, di atas navigasi bawah.
class _PanelBawah extends StatelessWidget {
  const _PanelBawah({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          boxShadow: [
            BoxShadow(color: TemaAplikasi.hijauPekat.withValues(alpha: .18), blurRadius: 24, offset: const Offset(0, -6)),
          ],
        ),
        child: Padding(
          // Navigasi bawah menimpa isi halaman (extendBody), jadi sisakan ruang setinggi navigasi
          padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.paddingOf(context).bottom + 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      );
}

/// Online tanpa tugas: menunggu tugas seperti "mencari order", dengan markas dan angka hari ini.
class _PanelMenunggu extends StatelessWidget {
  const _PanelMenunggu({
    super.key,
    required this.namaBank,
    required this.bank,
    required this.meterKeBank,
    required this.rekap,
    required this.onIstirahat,
  });

  final String namaBank;
  final BankSampah? bank;
  final double? meterKeBank;
  final RekapBentor? rekap;

  /// Null saat bertugas atau status armada belum dimuat.
  final VoidCallback? onIstirahat;

  @override
  Widget build(BuildContext context) {
    final b = bank;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SizedBox(
              width: 34,
              height: 34,
              child: Denyut(
                warna: TemaAplikasi.hijau,
                jariAwal: 6,
                child: CircleAvatar(radius: 6, backgroundColor: TemaAplikasi.hijau),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Menunggu tugas…', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                    'Tugas dari $namaBank langsung muncul di layar ini. Lokasimu terlihat oleh bank sampah selama online.',
                    style: const TextStyle(fontSize: 12.5, height: 1.35, color: TemaAplikasi.redup),
                  ),
                ],
              ),
            ),
            if (onIstirahat != null) ...[
              const SizedBox(width: 8),
              Tooltip(
                message: 'Ketersediaan menerima tugas',
                child: OutlinedButton.icon(
                  onPressed: onIstirahat,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.pause_rounded, size: 18),
                  label: const Text('Istirahat'),
                ),
              ),
            ],
          ],
        ),
        if (b != null) ...[
          const SizedBox(height: 12),
          _BarisMarkas(bank: b, meter: meterKeBank),
        ],
        const SizedBox(height: 12),
        _RingkasHariIni(rekap: rekap),
      ],
    );
  }
}

/// Markas bentor: bank sampah tempatnya bekerja, jaraknya, dan jam bukanya.
class _BarisMarkas extends StatelessWidget {
  const _BarisMarkas({required this.bank, required this.meter});

  final BankSampah bank;
  final double? meter;

  @override
  Widget build(BuildContext context) {
    final jam = bank.jamBuka?.trim();
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.warehouse_outlined, size: 19, color: TemaAplikasi.kuningTua),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            [
              'Bank sampah',
              if (meter != null) '${jarakKm(meter! / 1000)} dari posisimu',
              if (jam != null && jam.isNotEmpty) 'Buka $jam',
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// Istirahat tanpa tugas: seperti mode offline aplikasi driver, satu tombol besar untuk aktif lagi.
class _PanelIstirahat extends StatelessWidget {
  const _PanelIstirahat({super.key, required this.rekap, required this.onAktif});

  final RekapBentor? rekap;
  final VoidCallback onAktif;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(color: TemaAplikasi.hijauPekat, shape: BoxShape.circle),
                child: const Icon(Icons.bedtime_outlined, color: TemaAplikasi.limau, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Kamu sedang istirahat', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    SizedBox(height: 2),
                    Text(
                      'Bank sampah tidak bisa menugaskanmu sampai kamu aktif lagi.',
                      style: TextStyle(fontSize: 12.5, height: 1.35, color: TemaAplikasi.redup),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Tooltip(
            message: 'Ketersediaan menerima tugas',
            child: FilledButton.icon(
              onPressed: onAktif,
              style: FilledButton.styleFrom(
                backgroundColor: TemaAplikasi.hijauPekat,
                foregroundColor: TemaAplikasi.limau,
                minimumSize: const Size.fromHeight(56),
              ),
              icon: const Icon(Icons.power_settings_new_rounded),
              label: const Text('Mulai terima tugas'),
            ),
          ),
          const SizedBox(height: 12),
          _RingkasHariIni(rekap: rekap),
        ],
      );
}

/// Kotak masuk bentor: chat dengan warga dari tugas yang sedang berjalan.
class _PesanBentor extends StatelessWidget {
  const _PesanBentor({required this.tugas, required this.galat, required this.onSegarkan, required this.onBuka});

  final List<Penjemputan>? tugas;
  final String? galat;
  final Future<void> Function() onSegarkan;
  final ValueChanged<Penjemputan> onBuka;

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.paddingOf(context).top;
    final daftar = tugas;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: RefreshIndicator(
        onRefresh: onSegarkan,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 110),
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(20, atas + 18, 20, 22),
              decoration: kainTubaba.copyWith(borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28))),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pesan', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                  Text(
                    'Chat dengan warga selama penjemputan berjalan',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (daftar == null)
              galat == null
                  ? const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
                  : PesanGagal(pesan: galat!, onUlang: onSegarkan)
            else if (daftar.isEmpty)
              const Kosong(
                pesan: 'Belum ada percakapan.\nChat dengan warga terbuka saat kamu mendapat tugas jemput.',
                ikon: Icons.chat_bubble_outline,
              )
            else
              for (final t in daftar)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      onTap: () => onBuka(t),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      leading: FotoProfil(nama: t.warga?.name ?? 'Warga', url: t.warga?.fotoUrl, ukuran: 48),
                      title: Text(
                        t.warga?.name ?? 'Warga',
                        style: TextStyle(fontWeight: t.pesanBelumDibaca > 0 ? FontWeight.w800 : FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${t.pesanTerakhir?.teks ?? 'Belum ada pesan'}\n${labelStatusJemput[t.status] ?? t.status} · ${t.alamat}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: t.pesanBelumDibaca > 0 ? TemaAplikasi.teks : null,
                          fontWeight: t.pesanBelumDibaca > 0 ? FontWeight.w600 : null,
                        ),
                      ),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (t.pesanTerakhir?.dikirimAt != null)
                            Text(
                              DateFormat('HH.mm').format(t.pesanTerakhir!.dikirimAt!.toLocal()),
                              style: TextStyle(
                                fontSize: 11,
                                color: t.pesanBelumDibaca > 0 ? TemaAplikasi.hijau : TemaAplikasi.redup,
                                fontWeight: t.pesanBelumDibaca > 0 ? FontWeight.w800 : null,
                              ),
                            ),
                          const SizedBox(height: 4),
                          if (t.pesanBelumDibaca > 0)
                            Badge(label: Text('${t.pesanBelumDibaca}'), backgroundColor: TemaAplikasi.hijau)
                          else
                            const Icon(Icons.chevron_right, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// Tiga angka di panel beranda, seperti ringkasan pendapatan di aplikasi driver:
/// jemput dan sampah hari ini, serta nilai rata-rata dari warga bulan ini.
class _RingkasHariIni extends StatelessWidget {
  const _RingkasHariIni({required this.rekap});

  final RekapBentor? rekap;

  @override
  Widget build(BuildContext context) {
    final r = rekap;
    final nilai = r?.bulanIni.rata2Rating;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TemaAplikasi.garis),
      ),
      child: Row(
        children: [
          Expanded(child: AngkaProfil(label: 'Jemput hari ini', nilai: angka(r?.hariIni.jemputSelesai ?? 0))),
          Expanded(child: AngkaProfil(label: 'Sampah hari ini', nilai: kg(r?.hariIni.totalKg ?? 0))),
          Expanded(
            child: AngkaProfil(
              label: 'Nilai bulan ini',
              nilai: nilai == null ? '—' : '★ ${nilai.toStringAsFixed(1).replaceAll('.', ',')}',
            ),
          ),
        ],
      ),
    );
  }
}

/// Pita keterangan: hijau (info), kuning (perhatian), atau merah (GPS/koneksi bermasalah), dengan aksi opsional.
class _Pemberitahuan extends StatelessWidget {
  const _Pemberitahuan({required this.ikon, required this.teks, this.hijau = false, this.merah = false, this.aksi});

  final IconData ikon;
  final String teks;
  final bool hijau;
  final bool merah;
  final (String, Future<void> Function())? aksi;

  @override
  Widget build(BuildContext context) {
    final (latar, warna) = merah
        ? (const Color(0xFFFEE2E2), const Color(0xFFB91C1C))
        : hijau
            ? (TemaAplikasi.hijauLembut, TemaAplikasi.hijauPekat)
            : (const Color(0xFFFEF3C7), TemaAplikasi.kuningTua);
    return Container(
      padding: EdgeInsets.fromLTRB(12, 10, aksi == null ? 12 : 4, 10),
      decoration: BoxDecoration(color: latar, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(ikon, color: warna, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(teks, style: TextStyle(fontSize: 12.5, height: 1.35, color: warna))),
          if (aksi != null)
            TextButton(
              onPressed: aksi!.$2,
              style: TextButton.styleFrom(foregroundColor: warna, minimumSize: const Size(0, 40)),
              child: Text(aksi!.$1),
            ),
        ],
      ),
    );
  }
}

/// Titik jemput bernomor di peta beranda; garis putus-putus berarti belum diterima.
Marker _penandaTugas(int nomor, Penjemputan t, VoidCallback onTap) {
  final warna = t.status == 'dijadwalkan' ? TemaAplikasi.hijauPekat : TemaAplikasi.kuningTua;
  return Marker(
    point: LatLng(t.lat, t.lng),
    width: 40,
    height: 40,
    child: Semantics(
      button: true,
      label: 'Tugas $nomor, ${t.warga?.name ?? 'warga'}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: t.belumDiterima ? Colors.white : warna,
            shape: BoxShape.circle,
            border: Border.all(color: t.belumDiterima ? warna : Colors.white, width: 3),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 6, offset: const Offset(0, 2))],
          ),
          child: Text(
            '$nomor',
            style: TextStyle(
              color: t.belumDiterima ? warna : TemaAplikasi.limau,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _chip(String teks, {bool tegas = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: tegas ? TemaAplikasi.hijauLembut : TemaAplikasi.latar,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        teks,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: tegas ? TemaAplikasi.hijau : TemaAplikasi.teks),
      ),
    );

/// Jarak dan perkiraan waktu tiba, mis. "2,7 km · ± 9 mnt"; kosong bila posisi belum diketahui.
String _jarakEta(double? meter) => meter == null ? '' : '${jarakKm(meter / 1000)} · ${perkiraanTiba(meter)}';

/// Tugas terdepan dalam kartu besar: jadwal, warga, alamat, jarak dan perkiraan tiba, lalu dua tombol.
/// Tugas yang belum diterima menampilkan tombol Terima tugas.
class _KartuTugasUtama extends StatelessWidget {
  const _KartuTugasUtama({required this.tugas, required this.meter, required this.onBuka, required this.onTerima});

  final Penjemputan tugas;
  final double? meter;
  final VoidCallback onBuka;
  final VoidCallback onTerima;

  @override
  Widget build(BuildContext context) {
    final t = tugas;
    final jarak = _jarakEta(meter);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (t.belumDiterima) _chipPerhatian('Belum diterima'),
                if (t.sudahSampai)
                  _chip('Sudah sampai', tegas: true)
                else if (!t.belumDiterima)
                  _chip(labelStatusJemput[t.status] ?? t.status),
                if (t.perkiraanKg != null) _chip('±${kg(t.perkiraanKg)}'),
                if (jarak.isNotEmpty) _chip(jarak),
              ],
            ),
            // Tugas terjadwal: kapan harus berangkat, bukan sekadar tanggal
            if (t.status == 'dijadwalkan' && t.jadwalAt != null) ...[
              const SizedBox(height: 10),
              _PengingatJadwal(jadwal: t.jadwalAt!, meter: meter),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                FotoProfil(nama: t.warga?.name ?? 'Warga', url: t.warga?.fotoUrl, ukuran: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    t.warga?.name ?? 'Warga',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.location_on_outlined, size: 16, color: TemaAplikasi.hijau),
                const SizedBox(width: 5),
                Expanded(child: Text(t.alamat, style: const TextStyle(color: TemaAplikasi.redup, fontSize: 13))),
              ],
            ),
            if (t.catatan != null && t.catatan!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('“${t.catatan}”', style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic)),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: t.belumDiterima ? onBuka : () => _bukaNavigasi(context, t),
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
                    icon: Icon(t.belumDiterima ? Icons.info_outline : Icons.navigation_outlined, size: 16),
                    label: Text(t.belumDiterima ? 'Detail' : 'Navigasi'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: t.belumDiterima ? onTerima : onBuka,
                    style: FilledButton.styleFrom(
                      backgroundColor: TemaAplikasi.hijauPekat,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 50),
                    ),
                    child: Text(
                      t.belumDiterima ? 'Terima tugas' : (t.status == 'dijadwalkan' ? 'Mulai jemput' : 'Lanjut jemput'),
                    ),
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

/// Jadwal tugas dengan hitung mundur ("Hari ini, 14.00 · 35 mnt lagi"), dan saran
/// berangkat bila sisa waktunya tinggal sekitar waktu tempuh, seperti pengingat order terjadwal.
class _PengingatJadwal extends StatelessWidget {
  const _PengingatJadwal({required this.jadwal, required this.meter});

  final DateTime jadwal;

  /// Jarak ke rumah warga; tanpa GPS dianggap 15 menit perjalanan.
  final double? meter;

  @override
  Widget build(BuildContext context) {
    final sisa = jadwal.difference(DateTime.now());
    final tempuh = Duration(minutes: meter == null ? 15 : menitTempuh(meter!));
    final lewat = sisa.isNegative;
    final mepet = lewat || sisa <= tempuh + const Duration(minutes: 10);
    final warna = mepet ? TemaAplikasi.kuningTua : TemaAplikasi.hijauPekat;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: mepet ? const Color(0xFFFEF3C7) : TemaAplikasi.hijauLembut,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(mepet ? Icons.alarm_rounded : Icons.schedule_rounded, color: warna, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  // Lebih dari sehari lagi cukup tanggalnya; hitung mundur hanya untuk yang dekat
                  sisa.inHours >= 24 ? jadwalRamah(jadwal) : '${jadwalRamah(jadwal)} · ${sisaWaktu(jadwal)}',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: warna),
                ),
                if (mepet)
                  Text(
                    lewat
                        ? 'Sudah lewat jadwal. Berangkat sekarang atau kabari warga lewat chat.'
                        : 'Berangkat sekarang agar tiba tepat waktu.',
                    style: TextStyle(fontSize: 12, height: 1.3, color: warna),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _chipPerhatian(String teks) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(99)),
      child: Text(teks, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: TemaAplikasi.kuningTua)),
    );

/// Tugas lain dalam antrean: nomor urut (sama dengan di peta), jam, warga, alamat, dan jarak.
class _KartuAntrean extends StatelessWidget {
  const _KartuAntrean({required this.nomor, required this.tugas, required this.meter, required this.onBuka});

  final int nomor;
  final Penjemputan tugas;
  final double? meter;
  final VoidCallback onBuka;

  @override
  Widget build(BuildContext context) {
    final t = tugas;
    final jam = t.jadwalAt == null ? 'Tanpa jam' : DateFormat('d MMM, HH.mm', 'id_ID').format(t.jadwalAt!.toLocal());
    final jarak = _jarakEta(meter);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: onBuka,
        leading: CircleAvatar(
          backgroundColor: t.belumDiterima ? Colors.white : TemaAplikasi.hijauPekat,
          foregroundColor: t.belumDiterima ? TemaAplikasi.hijauPekat : TemaAplikasi.limau,
          child: Text('$nomor', style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        title: Text(t.warga?.name ?? 'Warga', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        subtitle: Text(
          [
            if (t.belumDiterima) 'Belum diterima',
            jam,
            t.alamat,
            if (jarak.isNotEmpty) jarak,
            if (t.perkiraanKg != null) '±${kg(t.perkiraanKg)}',
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12),
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

enum _HasilTawaran { diterima, detail, dikembalikan }

/// Layar penuh saat tugas baru masuk, seperti order masuk di aplikasi driver:
/// peta lokasi warga, jarak dan perkiraan tiba, lalu geser untuk menerima.
class _TawaranTugasPage extends ConsumerStatefulWidget {
  const _TawaranTugasPage({required this.tugas, required this.posisi, this.jumlahBaru = 1, this.getar = false});

  final Penjemputan tugas;
  final LatLng? posisi;
  final int jumlahBaru;

  /// Bergetar tiga kali saat tampil (tugas baru masuk), bukan saat dibuka dari kartu.
  final bool getar;

  @override
  ConsumerState<_TawaranTugasPage> createState() => _TawaranTugasPageState();
}

class _TawaranTugasPageState extends ConsumerState<_TawaranTugasPage> {
  bool _sibuk = false;
  Timer? _getar;

  @override
  void initState() {
    super.initState();
    if (!widget.getar) return;
    // Tiga getaran seperti order masuk; HP yang getar sentuhnya mati tetap melihat layar penuh
    HapticFeedback.heavyImpact();
    var sisa = 2;
    _getar = Timer.periodic(const Duration(milliseconds: 400), (t) {
      HapticFeedback.heavyImpact();
      if (--sisa == 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _getar?.cancel();
    super.dispose();
  }

  Future<void> _terima() async {
    setState(() => _sibuk = true);
    final ok = await jalankan(
      context,
      () => ref.read(bentorRepositoryProvider).terimaTugas(widget.tugas.id),
      sukses: 'Tugas diterima. Warga sudah dikabari.',
    );
    if (!mounted) return;
    setState(() => _sibuk = false);
    if (ok) Navigator.pop(context, _HasilTawaran.diterima);
  }

  /// Seperti menolak order: tugas kembali ke bank sampah untuk diberikan ke bentor lain.
  Future<void> _kembalikan() async {
    final hasil = await tampilkanSheet<(String, String?)>(context, (_) => const _FormKendala(sebelumBerangkat: true));
    if (hasil == null || !mounted) return;
    setState(() => _sibuk = true);
    final ok = await jalankan(
      context,
      () => ref.read(bentorRepositoryProvider).laporKendala(widget.tugas.id, hasil.$1, hasil.$2),
      sukses: 'Tugas dikembalikan ke bank sampah untuk dijadwalkan ulang.',
    );
    if (!mounted) return;
    setState(() => _sibuk = false);
    if (ok) Navigator.pop(context, _HasilTawaran.dikembalikan);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tugas;
    final rumah = LatLng(t.lat, t.lng);
    final posisi = widget.posisi;
    final meter = _meterDari(posisi, t);
    final atas = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: TemaAplikasi.hijauPekat,
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: PetaOsm(
                    pusat: rumah,
                    zoom: 15,
                    interaktif: false,
                    batas: [rumah, ?posisi],
                    paddingBatas: EdgeInsets.fromLTRB(56, atas + 90, 56, 48),
                    garis: [if (posisi != null) _garisRute(posisi, rumah)],
                    penanda: [
                      penandaPin(rumah, warna: TemaAplikasi.hijau, ikon: Icons.home_rounded),
                      if (posisi != null) _penandaBentor(posisi),
                    ],
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  top: atas + 12,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(color: TemaAplikasi.limau, borderRadius: BorderRadius.circular(99)),
                        child: Text(
                          widget.jumlahBaru > 1 ? '${widget.jumlahBaru} TUGAS BARU' : 'TUGAS BARU',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat, letterSpacing: .6),
                        ),
                      ),
                      const Spacer(),
                      Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: 'Tutup',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, color: TemaAplikasi.hijauPekat),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text('Tugas baru!', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    // Tugas kita terjadwal, bukan instan: kapan harus datang jadi info pertama
                    if (t.jadwalAt != null) ...[
                      const SizedBox(height: 10),
                      _PengingatJadwal(jadwal: t.jadwalAt!, meter: meter),
                    ],
                    const SizedBox(height: 12),
                    // Tiga angka utama order: jarak, perkiraan tiba, dan perkiraan berat
                    Row(
                      children: [
                        Expanded(child: _AngkaTawaran(label: 'Jarak', nilai: meter == null ? '—' : jarakKm(meter / 1000))),
                        Expanded(child: _AngkaTawaran(label: 'Perkiraan tiba', nilai: meter == null ? '—' : perkiraanTiba(meter))),
                        Expanded(
                          child: _AngkaTawaran(label: 'Perkiraan berat', nilai: t.perkiraanKg == null ? '—' : kg(t.perkiraanKg)),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.warga?.name ?? 'Warga', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              _Baris(ikon: Icons.location_on_outlined, teks: t.alamat),
                              if (t.catatan != null && t.catatan!.isNotEmpty)
                                _Baris(ikon: Icons.sticky_note_2_outlined, teks: '“${t.catatan}”'),
                            ],
                          ),
                        ),
                        // Foto sampah dari warga: bentor bisa menilai muatan sebelum menerima
                        if (t.fotoUrl != null) ...[
                          const SizedBox(width: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              t.fotoUrl!,
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                              semanticLabel: 'Foto sampah dari warga',
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    GeserKonfirmasi(
                      label: 'Geser untuk terima tugas',
                      ikon: Icons.check_rounded,
                      sibuk: _sibuk,
                      onSelesai: _terima,
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: _sibuk ? null : () => Navigator.pop(context, _HasilTawaran.detail),
                            child: const Text('Lihat detail dulu'),
                          ),
                        ),
                        Expanded(
                          child: TextButton(
                            onPressed: _sibuk ? null : _kembalikan,
                            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                            child: const Text('Tidak bisa ambil'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AngkaTawaran extends StatelessWidget {
  const _AngkaTawaran({required this.label, required this.nilai});

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(nilai, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat)),
          ),
          Text(label, style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup)),
        ],
      );
}

/// Garis putus-putus dari bentor ke rumah warga (garis lurus, bukan rute jalan).
Polyline _garisRute(LatLng dari, LatLng ke) => Polyline(
      points: [dari, ke],
      color: TemaAplikasi.hijauPekat,
      strokeWidth: 4,
      pattern: StrokePattern.dashed(segments: const [12, 8]),
    );

/// Kinerja bentor: rekap hari ini dan bulan ini, grafik tujuh hari, ulasan terbaru,
/// lalu riwayat penjemputan selesai yang bisa diketuk untuk melihat rinciannya.
class _KinerjaBentor extends ConsumerWidget {
  const _KinerjaBentor({required this.rekap});

  final RekapBentor? rekap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final atas = MediaQuery.paddingOf(context).top;
    final r = rekap;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DaftarBerhalaman<Penjemputan>(
        padding: const EdgeInsets.only(bottom: 110),
        muat: (hal) => ref.read(bentorRepositoryProvider).tugas(status: 'selesai', halaman: hal),
        kosong: 'Belum ada penjemputan selesai\nTugas yang sudah ditimbang tercatat di sini.',
        kosongGambar: 'jemput',
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(20, atas + 18, 20, 22),
              decoration: kainTubaba.copyWith(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Kinerja', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                  const Text('Rekap penjemputan dan nilai dari warga', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: _KartuRekap(judul: 'Hari ini', rekap: r?.hariIni)),
                      const SizedBox(width: 10),
                      Expanded(child: _KartuRekap(judul: 'Bulan ini', rekap: r?.bulanIni)),
                    ],
                  ),
                ],
              ),
            ),
            if (r != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: MunculBertahap(child: _KartuPerforma(rekap: r)),
              ),
            if (r != null && r.tujuhHari.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: MunculBertahap(urutan: 1, child: _GrafikMingguan(hari: r.tujuhHari)),
              ),
            if (r != null && r.ulasanTerbaru.isNotEmpty) ...[
              const Padding(padding: EdgeInsets.fromLTRB(20, 20, 20, 8), child: JudulBagian('Ulasan terbaru')),
              for (final u in r.ulasanTerbaru)
                Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: _KartuUlasan(ulasan: u)),
            ],
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: JudulBagian('Riwayat penjemputan'),
            ),
          ],
        ),
        itemBuilder: (context, t, _) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _KartuRiwayat(
            tugas: t,
            onTap: () => tampilkanSheet<void>(context, (_) => _DetailRiwayat(tugas: t)),
          ),
        ),
      ),
    );
  }
}

/// Performa bulan ini seperti di aplikasi driver: ketepatan tiba, kecepatan menerima
/// tugas, dan nilai warga, masing-masing dengan arti singkatnya.
class _KartuPerforma extends StatelessWidget {
  const _KartuPerforma({required this.rekap});

  final RekapBentor rekap;

  @override
  Widget build(BuildContext context) {
    final r = rekap;
    final nilai = r.bulanIni.rata2Rating;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: TemaAplikasi.garis),
        boxShadow: [BoxShadow(color: TemaAplikasi.hijauPekat.withValues(alpha: .06), blurRadius: 18, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.speed_rounded, color: TemaAplikasi.hijau),
              SizedBox(width: 8),
              Expanded(child: Text('Performa bulan ini', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800))),
            ],
          ),
          const SizedBox(height: 14),
          _BarisPerforma(
            ikon: Icons.schedule_rounded,
            label: 'Tepat waktu',
            nilai: r.tepatWaktuPersen == null ? '—' : '${r.tepatWaktuPersen}%',
            keterangan: 'Tiba paling lambat ${r.toleransiMenit} menit setelah jadwal',
            persen: r.tepatWaktuPersen,
          ),
          const SizedBox(height: 12),
          _BarisPerforma(
            ikon: Icons.bolt_rounded,
            label: 'Menerima tugas',
            nilai: r.responsMenit == null ? '—' : '± ${r.responsMenit} mnt',
            keterangan: 'Rata-rata sejak ditugaskan sampai kamu terima',
            // Semakin cepat semakin baik: penuh di bawah 5 menit, kosong di 60 menit
            persen: r.responsMenit == null ? null : (100 - (r.responsMenit! - 5).clamp(0, 55) * 100 ~/ 55),
          ),
          const SizedBox(height: 12),
          _BarisPerforma(
            ikon: Icons.star_rounded,
            label: 'Nilai warga',
            nilai: nilai == null ? '—' : '★ ${nilai.toStringAsFixed(1).replaceAll('.', ',')}',
            keterangan: r.bulanIni.jumlahRating == 0 ? 'Belum ada penilaian bulan ini' : 'Dari ${r.bulanIni.jumlahRating} penilaian',
            persen: nilai == null ? null : (nilai / 5 * 100).round(),
          ),
        ],
      ),
    );
  }
}

class _BarisPerforma extends StatelessWidget {
  const _BarisPerforma({required this.ikon, required this.label, required this.nilai, required this.keterangan, required this.persen});

  final IconData ikon;
  final String label;
  final String nilai;
  final String keterangan;

  /// 0–100 untuk bilah kemajuan; null bila belum ada data.
  final int? persen;

  @override
  Widget build(BuildContext context) {
    final p = persen;
    final warna = p == null ? TemaAplikasi.redup : (p >= 80 ? TemaAplikasi.hijau : (p >= 50 ? TemaAplikasi.kuningTua : const Color(0xFFB91C1C)));
    return Semantics(
      label: '$label $nilai. $keterangan',
      excludeSemantics: true,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: warna.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
            child: Icon(ikon, color: warna, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
                    Text(nilai, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: warna)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: (p ?? 0) / 100),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 6,
                      backgroundColor: TemaAplikasi.garis,
                      valueColor: AlwaysStoppedAnimation(warna),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(keterangan, style: const TextStyle(fontSize: 11.5, color: TemaAplikasi.redup)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KartuRekap extends StatelessWidget {
  const _KartuRekap({required this.judul, required this.rekap});

  final String judul;
  final RekapKerja? rekap;

  @override
  Widget build(BuildContext context) {
    final r = rekap;
    final nilai = r?.rata2Rating;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(judul.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: TemaAplikasi.redup, letterSpacing: .5)),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${angka(r?.jemputSelesai ?? 0)} jemput',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat),
            ),
          ),
          Text(kg(r?.totalKg ?? 0), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.star_rounded, size: 17, color: Color(0xFFF59E0B)),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  nilai == null ? 'Belum dinilai' : '${nilai.toStringAsFixed(1).replaceAll('.', ',')} · ${r!.jumlahRating} nilai',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Grafik batang jemputan selesai tujuh hari terakhir; hari ini disorot.
class _GrafikMingguan extends StatelessWidget {
  const _GrafikMingguan({required this.hari});

  final List<RekapHarian> hari;

  @override
  Widget build(BuildContext context) {
    final maks = hari.fold<int>(1, (m, h) => h.jemputSelesai > m ? h.jemputSelesai : m);
    final totalJemput = hari.fold<int>(0, (n, h) => n + h.jemputSelesai);
    final totalKg = hari.fold<double>(0, (n, h) => n + h.totalKg);
    return Semantics(
      label: '7 hari terakhir: ${angka(totalJemput)} jemput, ${kg(totalKg)}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: TemaAplikasi.garis),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('7 hari terakhir', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
                Text(
                  '${angka(totalJemput)} jemput · ${kg(totalKg)}',
                  style: const TextStyle(fontSize: 12.5, color: TemaAplikasi.redup, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 136,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, h) in hari.indexed)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              h.jemputSelesai == 0 ? '' : '${h.jemputSelesai}',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat),
                            ),
                            const SizedBox(height: 3),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 400),
                              curve: Curves.easeOutCubic,
                              height: 4 + 76 * (h.jemputSelesai / maks),
                              decoration: BoxDecoration(
                                color: i == hari.length - 1
                                    ? TemaAplikasi.hijauPekat
                                    : (h.jemputSelesai == 0 ? TemaAplikasi.garis : TemaAplikasi.hijau.withValues(alpha: .55)),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              i == hari.length - 1 ? 'Hari ini' : DateFormat('E', 'id_ID').format(h.tanggal),
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: i == hari.length - 1 ? FontWeight.w800 : FontWeight.w500,
                                color: i == hari.length - 1 ? TemaAplikasi.hijauPekat : TemaAplikasi.redup,
                              ),
                            ),
                          ],
                        ),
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

class _Bintang extends StatelessWidget {
  const _Bintang({required this.nilai, this.ukuran = 16});

  final int nilai;
  final double ukuran;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Nilai $nilai dari 5',
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 1; i <= 5; i++)
              Icon(
                i <= nilai ? Icons.star_rounded : Icons.star_outline_rounded,
                size: ukuran,
                color: const Color(0xFFF59E0B),
              ),
          ],
        ),
      );
}

class _KartuUlasan extends StatelessWidget {
  const _KartuUlasan({required this.ulasan});

  final UlasanWarga ulasan;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: TemaAplikasi.garis),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _Bintang(nilai: ulasan.rating),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    [ulasan.warga, if (ulasan.at != null) waktuRamah(ulasan.at)].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                  ),
                ),
              ],
            ),
            if (ulasan.ulasan != null && ulasan.ulasan!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('“${ulasan.ulasan}”', style: const TextStyle(fontSize: 13.5)),
            ],
          ],
        ),
      );
}

class _KartuRiwayat extends StatelessWidget {
  const _KartuRiwayat({required this.tugas, required this.onTap});

  final Penjemputan tugas;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = tugas;
    final waktu = t.selesaiAt ?? t.jadwalAt;
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: const CircleAvatar(
          backgroundColor: TemaAplikasi.hijauLembut,
          child: Icon(Icons.check_rounded, color: TemaAplikasi.hijau),
        ),
        title: Text(t.warga?.name ?? 'Warga', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        subtitle: Text(
          [if (waktu != null) waktuRamah(waktu), if (t.setoranKg != null) kg(t.setoranKg), t.alamat].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12),
        ),
        trailing: t.rating == null
            ? const Icon(Icons.chevron_right)
            : Semantics(
                label: 'Nilai ${t.rating} dari 5',
                excludeSemantics: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.star_rounded, size: 18, color: Color(0xFFF59E0B)),
                    Text('${t.rating}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Rincian satu penjemputan selesai: linimasa, hasil timbang, nilai dari warga, dan foto bukti.
class _DetailRiwayat extends StatelessWidget {
  const _DetailRiwayat({required this.tugas});

  final Penjemputan tugas;

  @override
  Widget build(BuildContext context) {
    final t = tugas;
    final linimasa = [
      ('Dijadwalkan', t.dijadwalkanAt),
      ('Diterima', t.diterimaAt),
      ('Sampah diambil', t.diambilAt),
      ('Selesai ditimbang', t.selesaiAt),
    ].where((e) => e.$2 != null).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.warga?.name ?? 'Warga', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          _Baris(ikon: Icons.location_on_outlined, teks: t.alamat),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _AngkaTawaran(label: 'Berat ditimbang', nilai: t.setoranKg == null ? '—' : kg(t.setoranKg))),
              Expanded(
                child: _AngkaTawaran(
                  label: t.setoranDonasi ? 'Donasi' : 'Nilai setoran',
                  nilai: t.setoranDonasi ? 'Donasi' : (t.setoranNilai == null ? '—' : rupiah(t.setoranNilai!)),
                ),
              ),
            ],
          ),
          if (linimasa.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Linimasa', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            for (final (i, (label, waktu)) in linimasa.indexed)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: const BoxDecoration(color: TemaAplikasi.hijau, shape: BoxShape.circle),
                      ),
                      if (i < linimasa.length - 1) Container(width: 2, height: 26, color: TemaAplikasi.hijauPucat),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '$label  ', style: const TextStyle(fontWeight: FontWeight.w700)),
                            TextSpan(text: waktuRamah(waktu), style: const TextStyle(color: TemaAplikasi.redup)),
                          ],
                        ),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
          ],
          if (t.rating != null) ...[
            const SizedBox(height: 12),
            const Text('Nilai dari warga', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            _Bintang(nilai: t.rating!, ukuran: 22),
            if (t.ulasan != null && t.ulasan!.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('“${t.ulasan}”')),
          ],
          if (t.fotoBuktiUrl != null) ...[
            const SizedBox(height: 12),
            _FotoBukti(url: t.fotoBuktiUrl!),
          ],
        ],
      ),
    );
  }
}

/// Profil bentor: header kain, ringkasan armada, dan menu akun seperti peran lain.
class _ProfilBentor extends ConsumerWidget {
  const _ProfilBentor({required this.armada, required this.selesai, required this.bulanIni});

  final Armada? armada;
  final int? selesai;
  final RekapKerja? bulanIni;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    final a = armada;
    return ListView(
      padding: paddingAman(context, dasar: const EdgeInsets.only(bottom: 24)),
      children: [
        KepalaProfil(
          nama: user?.name ?? 'Bentor',
          keterangan: user?.bankSampah?.nama ?? 'Bank sampah',
          label: ['Bentor', ?a?.platNomor, if (a?.kapasitasKg != null) 'Muat ${kg(a!.kapasitasKg)}'],
          fotoUrl: user?.fotoUrl,
          onUbahFoto: () => ubahFotoProfil(context, ref),
          onUbah: () => context.push('/akun'),
          kartu: Row(
            children: [
              Expanded(child: AngkaProfil(label: 'Total jemput', nilai: angka(selesai ?? 0))),
              Expanded(child: AngkaProfil(label: 'Sampah bulan ini', nilai: kg(bulanIni?.totalKg ?? 0))),
              Expanded(
                child: AngkaProfil(
                  label: 'Nilai bulan ini',
                  nilai: bulanIni?.rata2Rating == null ? '—' : '★ ${bulanIni!.rata2Rating!.toStringAsFixed(1).replaceAll('.', ',')}',
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GrupPengaturan('Akun', [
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
                  Icons.help_outline,
                  'Pusat bantuan',
                  keterangan: 'Cara menerima tugas, berbagi lokasi, dan kendala di jalan',
                  onTap: () => context.push('/bentor/bantuan'),
                ),
                ButirPengaturan(Icons.info_outline, 'Tentang aplikasi', onTap: () => context.push('/akun/tentang')),
              ]),
              GrupPengaturan('Privasi', [
                ButirPengaturan(
                  Icons.share_location_outlined,
                  'Berbagi lokasi',
                  keterangan: 'Bank sampah melihatnya selama kamu online; warga hanya saat kamu menuju. Berhenti saat istirahat',
                ),
                ButirPengaturan(Icons.privacy_tip_outlined, 'Kebijakan privasi', onTap: () => context.push('/akun/privasi')),
              ]),
              KakiProfil(onKeluar: () => ref.read(authProvider.notifier).logout()),
            ],
          ),
        ),
      ],
    );
  }
}

/// Mode perjalanan: peta di atas, panel tetap di bawah dengan tahapan, kontak, dan satu aksi utama.
class DetailTugasPage extends ConsumerStatefulWidget {
  const DetailTugasPage({super.key, required this.tugas});

  final Penjemputan tugas;

  @override
  ConsumerState<DetailTugasPage> createState() => _DetailTugasPageState();
}

class _DetailTugasPageState extends ConsumerState<DetailTugasPage> {
  late Penjemputan _t = widget.tugas;
  bool _mengubah = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_t.status == 'menuju') ref.read(berbagiLokasiProvider.notifier).mulai();
    });
  }

  Future<void> _buka(Uri uri, String gagal) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && mounted) tampilPesan(context, gagal, gagal: true);
  }

  Future<void> _ubahStatus(String status) async {
    XFile? foto;
    if (status == 'diambil') {
      // Konfirmasi diambil sekaligus foto bukti opsional
      final hasil = await tampilkanSheet<({XFile? foto})>(context, (_) => const _FormDiambil());
      if (hasil == null) return;
      foto = hasil.foto;
    }
    if (!mounted) return;
    setState(() => _mengubah = true);
    final ok = await jalankan(
      context,
      () async {
        final baru = await ref.read(bentorRepositoryProvider).ubahStatusTugas(_t.id, status, fotoBukti: foto);
        setState(() => _t = baru);
        // Pastikan lokasi terkirim selama menuju; pencarian GPS tidak menahan perubahan status
        if (baru.status == 'menuju') unawaited(ref.read(berbagiLokasiProvider.notifier).mulai());
      },
      sukses: status == 'menuju' ? 'Selamat jalan! Status: menuju.' : 'Tercatat diambil. Lanjut timbang sampahnya.',
    );
    if (mounted) setState(() => _mengubah = false);
    if (ok) ref.invalidate(armadaBentorProvider);
    if (ok && status == 'diambil' && mounted) await _timbang();
  }

  /// Seperti "Saya sudah sampai" di aplikasi driver: warga dikabari dan timer tunggu
  /// memakai waktu server, jadi tetap berjalan walau aplikasi sempat tertutup.
  Future<void> _tandaiSampai() async {
    setState(() => _mengubah = true);
    await jalankan(
      context,
      () async {
        final baru = await ref.read(bentorRepositoryProvider).tandaiSampai(_t.id);
        if (mounted) setState(() => _t = baru);
      },
      sukses: 'Warga sudah dikabari kamu sampai.',
    );
    if (mounted) setState(() => _mengubah = false);
  }

  /// Menerima tugas yang ditugaskan bank sampah; warga dan pengelola melihatnya.
  Future<void> _terima() async {
    setState(() => _mengubah = true);
    await jalankan(
      context,
      () async {
        final baru = await ref.read(bentorRepositoryProvider).terimaTugas(_t.id);
        if (mounted) setState(() => _t = baru);
      },
      sukses: 'Tugas diterima. Warga sudah dikabari.',
    );
    if (mounted) setState(() => _mengubah = false);
  }

  Future<void> _laporKendala() async {
    final hasil = await tampilkanSheet<(String, String?)>(context, (_) => const _FormKendala());
    if (hasil == null || !mounted) return;
    setState(() => _mengubah = true);
    final ok = await jalankan(
      context,
      () => ref.read(bentorRepositoryProvider).laporKendala(_t.id, hasil.$1, hasil.$2),
      sukses: 'Kendala dilaporkan. Bank sampah akan menjadwalkan ulang.',
    );
    if (!mounted) return;
    setState(() => _mengubah = false);
    if (ok) {
      // Bentor tetap online: lokasi tetap untuk bank sampah, warga tidak lagi melihatnya
      ref.invalidate(armadaBentorProvider);
      context.pop();
    }
  }

  /// Hasil timbang menutup halaman ini dan dibawa beranda ke layar "Penjemputan selesai".
  Future<void> _timbang() async {
    final hasil = await context.push<Object?>('/bentor/tugas/${_t.id}/timbang', extra: _t);
    if (hasil is Setoran && mounted) context.pop(hasil);
  }

  /// Langkah yang sedang dikerjakan (0-4, 5 = selesai), sama dengan urutan [_TahapJemput].
  int get _langkah => switch (_t.status) {
        'dijadwalkan' => _t.belumDiterima ? 0 : 1,
        'menuju' => _t.sudahSampai ? 3 : 2,
        'diambil' => 4,
        _ => 5,
      };

  /// Judul dan petunjuk tiap langkah, seperti panduan di aplikasi driver.
  (String, String) get _panduan => switch (_langkah) {
        0 => ('Terima tugas', 'Periksa lokasi dan jadwal, lalu geser untuk menerima. Warga dan bank sampah langsung tahu.'),
        1 => ('Berangkat menjemput', 'Geser saat mulai berangkat. Lokasimu dibagikan ke warga selama perjalanan.'),
        2 => ('Menuju rumah ${_t.warga?.name ?? 'warga'}', 'Ikuti navigasi. Geser "sudah sampai" saat tiba agar warga dikabari.'),
        3 => ('Ambil sampah', 'Warga sudah dikabari kamu sampai. Geser setelah sampahnya kamu terima.'),
        4 => ('Timbang sampah', 'Timbang per jenis sampah. Hasilnya langsung masuk ke saldo warga.'),
        _ => ('Penjemputan selesai', 'Terima kasih sudah menjemput.'),
      };

  /// Satu aksi utama untuk langkah saat ini, selalu di dasar panel dalam jangkauan jempol.
  Widget _aksiUtama() => switch (_langkah) {
        0 => GeserKonfirmasi(
            label: 'Geser untuk terima tugas',
            ikon: Icons.check_rounded,
            sibuk: _mengubah,
            onSelesai: _terima,
          ),
        1 => GeserKonfirmasi(
            label: 'Geser untuk mulai menuju',
            sibuk: _mengubah,
            onSelesai: () => _ubahStatus('menuju'),
          ),
        2 => GeserKonfirmasi(
            label: 'Geser jika sudah sampai',
            ikon: Icons.where_to_vote_outlined,
            sibuk: _mengubah,
            onSelesai: _tandaiSampai,
          ),
        3 => GeserKonfirmasi(
            label: 'Geser jika sampah sudah diambil',
            ikon: Icons.inventory_2_outlined,
            sibuk: _mengubah,
            onSelesai: () => _ubahStatus('diambil'),
          ),
        4 => FilledButton.icon(
            onPressed: _mengubah ? null : _timbang,
            style: FilledButton.styleFrom(
              backgroundColor: TemaAplikasi.hijauPekat,
              minimumSize: const Size.fromHeight(58),
            ),
            icon: const Icon(Icons.scale_outlined),
            label: const Text('Timbang sampah'),
          ),
        _ => const SizedBox.shrink(),
      };

  @override
  Widget build(BuildContext context) {
    final titik = LatLng(_t.lat, _t.lng);
    final hp = _t.warga?.phone;
    final berbagi = ref.watch(berbagiLokasiProvider);
    final posisi = berbagi.posisi;
    final menuju = _t.status == 'menuju';
    final sebelumDiambil = _t.status == 'dijadwalkan' || menuju;
    // Rute, jarak, dan navigasi hanya selama di jalan; setelah sampai tidak dibutuhkan lagi
    final diJalan = sebelumDiambil && !_t.sudahSampai;
    final (judul, petunjuk) = _panduan;
    final adaCatatan = _t.catatan != null && _t.catatan!.isNotEmpty;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(6),
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            elevation: 3,
            child: BackButton(onPressed: () => context.pop()),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: PetaOsm(
                    key: ValueKey(posisi != null),
                    pusat: titik,
                    zoom: 15,
                    kontrolZoom: true,
                    batas: [titik, ?posisi],
                    paddingBatas: const EdgeInsets.fromLTRB(56, 100, 56, 70),
                    // Garis putus-putus bentor → rumah warga selama menuju
                    garis: [if (posisi != null && diJalan) _garisRute(posisi, titik)],
                    penanda: [
                      penandaPin(titik, warna: TemaAplikasi.hijau, ikon: Icons.home_rounded),
                      if (posisi != null) _penandaBentor(posisi),
                    ],
                  ),
                ),
                // Jarak dan perkiraan tiba di atas peta, seperti aplikasi driver
                if (posisi != null && diJalan)
                  Positioned(
                    top: MediaQuery.paddingOf(context).top + 12,
                    left: 70,
                    right: 70,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: TemaAplikasi.hijauPekat,
                          borderRadius: BorderRadius.circular(99),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 10, offset: const Offset(0, 3))],
                        ),
                        child: Text(
                          _jarakEta(_meterDari(posisi, _t)),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                      ),
                    ),
                  ),
                // Navigasi menempel di peta seperti aplikasi driver; panel bawah tetap ringkas
                if (diJalan)
                  Positioned(
                    right: 14,
                    bottom: 14,
                    child: FilledButton.icon(
                      onPressed: () => _bukaNavigasi(context, _t),
                      style: FilledButton.styleFrom(
                        backgroundColor: TemaAplikasi.hijauPekat,
                        foregroundColor: Colors.white,
                        elevation: 4,
                        minimumSize: const Size(0, 46),
                      ),
                      icon: const Icon(Icons.navigation_rounded, size: 18),
                      label: const Text('Navigasi'),
                    ),
                  ),
              ],
            ),
          ),
          Material(
            color: Colors.white,
            elevation: 12,
            shadowColor: Colors.black38,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 5,
                        decoration: BoxDecoration(color: TemaAplikasi.garis, borderRadius: BorderRadius.circular(9)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Langkah berganti dengan geser-pudar, seperti kartu instruksi aplikasi driver
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 360),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (anak, gerak) => FadeTransition(
                        opacity: gerak,
                        child: SlideTransition(
                          position: Tween(begin: const Offset(.08, 0), end: Offset.zero).animate(gerak),
                          child: anak,
                        ),
                      ),
                      layoutBuilder: (kini, lama) => Stack(alignment: Alignment.topLeft, children: [...lama, ?kini]),
                      child: _PanduanLangkah(key: ValueKey(_langkah), nomor: _langkah + 1, judul: judul, petunjuk: petunjuk),
                    ),
                    const SizedBox(height: 12),
                    _TahapJemput(kini: _langkah),
                    const SizedBox(height: 14),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .34),
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _BarisWarga(
                              tugas: _t,
                              onChat: () => context.push('/bentor/tugas/${_t.id}/chat'),
                              onTelepon: hp == null
                                  ? null
                                  : () => _buka(Uri(scheme: 'tel', path: hp), 'Tidak bisa membuka aplikasi telepon.'),
                            ),
                            if (_t.status == 'dijadwalkan' && _t.jadwalAt != null) ...[
                              const SizedBox(height: 10),
                              _PengingatJadwal(jadwal: _t.jadwalAt!, meter: _meterDari(posisi, _t)),
                            ] else if (_t.jadwalAt != null)
                              _Baris(ikon: Icons.schedule, teks: 'Jadwal ${waktuRamah(_t.jadwalAt)}'),
                            if (_t.perkiraanKg != null) _Baris(ikon: Icons.scale_outlined, teks: 'Perkiraan ${kg(_t.perkiraanKg)}'),
                            // Timer tunggu sejak sampai, seperti waktu tunggu penumpang
                            if (_t.sudahSampai) ...[
                              const SizedBox(height: 12),
                              _TimerTunggu(mulai: _t.sampaiAt!),
                            ],
                            // Catatan dan foto warga dilipat agar panel tetap ringkas
                            if (adaCatatan || _t.fotoUrl != null)
                              Theme(
                                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                                child: ExpansionTile(
                                  tilePadding: EdgeInsets.zero,
                                  childrenPadding: const EdgeInsets.only(bottom: 8),
                                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                                  leading: const Icon(Icons.sticky_note_2_outlined, color: TemaAplikasi.hijau),
                                  title: Text(
                                    adaCatatan && _t.fotoUrl != null
                                        ? 'Catatan dan foto dari warga'
                                        : (adaCatatan ? 'Catatan dari warga' : 'Foto sampah dari warga'),
                                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                                  ),
                                  children: [
                                    if (adaCatatan) Text('“${_t.catatan}”', style: const TextStyle(fontSize: 13.5, height: 1.4)),
                                    if (_t.fotoUrl != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(12),
                                          child: Image.network(
                                            _t.fotoUrl!,
                                            height: 140,
                                            width: double.infinity,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            if (berbagi.aktif && menuju) ...[
                              const SizedBox(height: 12),
                              const _Pemberitahuan(
                                ikon: Icons.share_location,
                                teks: 'Lokasimu sedang dibagikan ke warga dan bank sampah selama aplikasi ini terbuka. '
                                    'Berhenti otomatis saat sampah diambil.',
                                hijau: true,
                              ),
                            ],
                            if (berbagi.masalah != null && menuju)
                              Container(
                                margin: const EdgeInsets.only(top: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(12)),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Lokasi belum bisa dibagikan. ${berbagi.masalah!.pesan}',
                                      style: const TextStyle(fontSize: 12.5, height: 1.35, color: TemaAplikasi.kuningTua),
                                    ),
                                    TextButton(
                                      onPressed: () => ref.read(berbagiLokasiProvider.notifier).mulai(),
                                      child: const Text('Coba lagi'),
                                    ),
                                  ],
                                ),
                              ),
                            if (_t.status == 'diambil') ...[
                              if (_t.fotoBuktiUrl != null) ...[
                                const SizedBox(height: 12),
                                _FotoBukti(url: _t.fotoBuktiUrl!),
                              ],
                              const SizedBox(height: 10),
                              const Text(
                                'Hasil timbang langsung menambah saldo warga. Kalau tidak bisa menimbang di lokasi, operator dapat mencatatnya di bank sampah.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                              ),
                            ],
                            if (sebelumDiambil)
                              TextButton.icon(
                                style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                                onPressed: _mengubah ? null : _laporKendala,
                                icon: const Icon(Icons.report_problem_outlined, size: 18),
                                label: const Text('Tidak bisa menjemput? Lapor kendala'),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Aksi utama langkah berikutnya muncul segar (pegangan geser kembali ke awal)
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 320),
                      switchInCurve: Curves.easeOutBack,
                      transitionBuilder: (anak, gerak) => FadeTransition(
                        opacity: gerak,
                        child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(gerak), child: anak),
                      ),
                      child: KeyedSubtree(key: ValueKey(_langkah), child: _aksiUtama()),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Panduan di puncak panel perjalanan: langkah ke berapa, apa yang dikerjakan, dan petunjuknya.
class _PanduanLangkah extends StatelessWidget {
  const _PanduanLangkah({super.key, required this.nomor, required this.judul, required this.petunjuk});

  /// 1 sampai [_TahapJemput.jumlah]; lebih dari itu berarti selesai.
  final int nomor;
  final String judul;
  final String petunjuk;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            nomor > _TahapJemput.jumlah ? 'SELESAI' : 'LANGKAH $nomor DARI ${_TahapJemput.jumlah}',
            style: const TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: TemaAplikasi.hijau),
          ),
          const SizedBox(height: 2),
          Text(judul, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, height: 1.2)),
          const SizedBox(height: 3),
          Text(petunjuk, style: const TextStyle(fontSize: 12.5, height: 1.35, color: TemaAplikasi.redup)),
        ],
      );
}

/// Lima langkah bentor: Terima → Berangkat → Sampai → Ambil → Timbang.
/// Tiap tahap berbagi lebar rata; garis penghubung digambar dari tengah ke tengah.
class _TahapJemput extends StatelessWidget {
  const _TahapJemput({required this.kini});

  /// Langkah yang sedang dikerjakan (0-4); [jumlah] berarti semua selesai.
  final int kini;

  static const jumlah = 5;
  static const _tahap = ['Terima', 'Berangkat', 'Sampai', 'Ambil', 'Timbang'];

  @override
  Widget build(BuildContext context) {
    Widget garis(bool tampil, bool lewat) => Expanded(
          child: Container(
            height: 3,
            color: !tampil ? Colors.transparent : (lewat ? TemaAplikasi.hijau : TemaAplikasi.garis),
          ),
        );
    final aktif = kini.clamp(0, jumlah - 1);
    return Semantics(
      label: kini >= jumlah ? 'Semua langkah selesai' : 'Langkah ${aktif + 1} dari $jumlah: ${_tahap[aktif]}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _tahap.length; i++)
            Expanded(
              child: Column(
                children: [
                  Row(
                    children: [
                      garis(i > 0, i <= kini),
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < kini ? TemaAplikasi.hijau : (i == kini ? TemaAplikasi.hijauPekat : TemaAplikasi.latar),
                          border: Border.all(color: i <= kini ? TemaAplikasi.hijauPekat : TemaAplikasi.garis, width: 1.5),
                        ),
                        child: i < kini
                            ? const Icon(Icons.check, size: 14, color: Colors.white)
                            : Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: i == kini ? TemaAplikasi.limau : TemaAplikasi.redup,
                                ),
                              ),
                      ),
                      garis(i < _tahap.length - 1, i < kini),
                    ],
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _tahap[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: i == kini ? FontWeight.w800 : FontWeight.w500,
                        color: i <= kini ? TemaAplikasi.hijauPekat : TemaAplikasi.redup,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Baris extends StatelessWidget {
  const _Baris({required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(ikon, size: 16, color: TemaAplikasi.redup),
            const SizedBox(width: 8),
            Expanded(child: Text(teks, style: const TextStyle(fontSize: 13.5))),
          ],
        ),
      );
}

/// Warga yang dijemput: nama dan alamat, dengan tombol chat dan telepon seperti aplikasi driver.
class _BarisWarga extends StatelessWidget {
  const _BarisWarga({required this.tugas, required this.onChat, required this.onTelepon});

  final Penjemputan tugas;
  final VoidCallback onChat;
  final VoidCallback? onTelepon;

  @override
  Widget build(BuildContext context) {
    final nama = tugas.warga?.name ?? '-';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FotoProfil(nama: nama, url: tugas.warga?.fotoUrl, ukuran: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(nama, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(tugas.alamat, style: const TextStyle(fontSize: 12.5, height: 1.35, color: TemaAplikasi.redup)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _TombolKontak(ikon: Icons.chat_bubble_outline, label: 'Chat warga', angka: tugas.pesanBelumDibaca, onTap: onChat),
        const SizedBox(width: 8),
        _TombolKontak(ikon: Icons.phone_outlined, label: 'Telepon warga', onTap: onTelepon),
      ],
    );
  }
}

/// Tombol bulat chat atau telepon di samping nama warga, dengan angka pesan belum dibaca.
class _TombolKontak extends StatelessWidget {
  const _TombolKontak({required this.ikon, required this.label, required this.onTap, this.angka = 0});

  final IconData ikon;
  final String label;
  final VoidCallback? onTap;
  final int angka;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        child: Semantics(
          button: true,
          enabled: onTap != null,
          label: angka > 0 ? '$label, $angka belum dibaca' : label,
          excludeSemantics: true,
          child: Material(
            color: TemaAplikasi.hijauLembut,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: Badge(
                    isLabelVisible: angka > 0,
                    label: Text('$angka'),
                    backgroundColor: const Color(0xFFDC2626),
                    child: Icon(ikon, color: onTap == null ? TemaAplikasi.redup : TemaAplikasi.hijauPekat),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Pilihan alasan kendala; "Kendala lain" wajib dijelaskan.
class _FormKendala extends StatefulWidget {
  const _FormKendala({this.sebelumBerangkat = false});

  /// Menolak tawaran tugas: hanya alasan yang masuk akal sebelum berangkat.
  final bool sebelumBerangkat;

  @override
  State<_FormKendala> createState() => _FormKendalaState();
}

class _FormKendalaState extends State<_FormKendala> {
  static const _semua = [
    ('warga_tidak_ada', 'Warga tidak ada di tempat'),
    ('alamat_tidak_ditemukan', 'Alamat tidak ditemukan'),
    ('sampah_tidak_ada', 'Sampah tidak tersedia'),
    ('kendaraan_bermasalah', 'Kendaraan bermasalah'),
    ('lainnya', 'Kendala lain'),
  ];

  static const _sebelumBerangkat = [
    ('kendaraan_bermasalah', 'Kendaraan bermasalah'),
    ('lainnya', 'Alasan lain (mis. sedang di luar area)'),
  ];

  List<(String, String)> get _pilihan => widget.sebelumBerangkat ? _sebelumBerangkat : _semua;

  String? _alasan;
  final _catatan = TextEditingController();

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  bool get _sah => _alasan != null && (_alasan != 'lainnya' || _catatan.text.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.sebelumBerangkat ? 'Tidak bisa ambil tugas ini?' : 'Lapor kendala',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              widget.sebelumBerangkat
                  ? 'Tugas kembali ke bank sampah agar bisa diberikan ke bentor lain. Warga dikabari.'
                  : 'Tugas akan kembali ke bank sampah untuk dijadwalkan ulang, dan warga dikabari.',
              style: const TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
            ),
            RadioGroup<String>(
              groupValue: _alasan,
              onChanged: (v) => setState(() => _alasan = v),
              child: Column(
                children: [for (final (nilai, label) in _pilihan) RadioListTile<String>(value: nilai, title: Text(label))],
              ),
            ),
            TextField(
              controller: _catatan,
              maxLength: 255,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: _alasan == 'lainnya' ? 'Jelaskan kendalanya' : 'Catatan (opsional)',
                hintText: 'Misalnya rumah dikunci, sudah ditelepon',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _sah
                  ? () => Navigator.pop(context, (_alasan!, _catatan.text.trim().isEmpty ? null : _catatan.text.trim()))
                  : null,
              child: Text(widget.sebelumBerangkat ? 'Kembalikan ke bank sampah' : 'Kirim laporan'),
            ),
          ],
        ),
      );
}

class _FotoBukti extends StatelessWidget {
  const _FotoBukti({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Foto bukti diambil', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              url,
              height: 140,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox(height: 40, child: Center(child: Text('Foto tidak dapat dimuat.'))),
            ),
          ),
        ],
      );
}

/// Konfirmasi sampah diambil dengan foto bukti opsional untuk bank sampah.
class _FormDiambil extends StatefulWidget {
  const _FormDiambil();

  @override
  State<_FormDiambil> createState() => _FormDiambilState();
}

class _FormDiambilState extends State<_FormDiambil> {
  static const _maksByte = 2 * 1024 * 1024;

  XFile? _foto;
  Uint8List? _isi;

  Future<void> _pilih(ImageSource sumber) async {
    final foto = await ImagePicker().pickImage(source: sumber, maxWidth: 1600, imageQuality: 75);
    if (foto == null) return;
    final isi = await foto.readAsBytes();
    if (!mounted) return;
    if (isi.length > _maksByte) {
      tampilPesan(context, 'Foto lebih dari 2 MB. Pilih foto lain.', gagal: true);
      return;
    }
    setState(() {
      _foto = foto;
      _isi = isi;
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Sampah sudah diambil?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text(
              'Foto bukti tidak wajib, tetapi membantu bank sampah bila ada pertanyaan dari warga.',
              style: TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
            ),
            const SizedBox(height: 14),
            if (_isi != null)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(_isi!, height: 160, width: double.infinity, fit: BoxFit.cover),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: IconButton.filledTonal(
                      tooltip: 'Hapus foto',
                      onPressed: () => setState(() {
                        _foto = null;
                        _isi = null;
                      }),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pilih(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Foto bukti'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pilih(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galeri'),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, (foto: _foto)),
              icon: const Icon(Icons.inventory_2),
              label: Text(_foto == null ? 'Ya, tanpa foto' : 'Ya, sudah diambil'),
            ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          ],
        ),
      );
}

/// Timer tunggu sejak bentor menandai sudah sampai (waktu server); diperbarui tiap detik.
class _TimerTunggu extends StatefulWidget {
  const _TimerTunggu({required this.mulai});

  final DateTime mulai;

  @override
  State<_TimerTunggu> createState() => _TimerTungguState();
}

class _TimerTungguState extends State<_TimerTunggu> {
  late final Timer _detak = Timer.periodic(const Duration(seconds: 1), (_) {
    if (mounted) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    _detak;
  }

  @override
  void dispose() {
    _detak.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lama = DateTime.now().difference(widget.mulai);
    final menit = lama.inMinutes.toString().padLeft(2, '0');
    final detik = (lama.inSeconds % 60).toString().padLeft(2, '0');
    return Semantics(
      liveRegion: false,
      label: 'Menunggu warga ${lama.inMinutes} menit',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            const Icon(Icons.timer_outlined, color: TemaAplikasi.hijau),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Menunggu warga', style: TextStyle(fontWeight: FontWeight.w700, color: TemaAplikasi.hijauPekat)),
            ),
            Text(
              '$menit:$detik',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: TemaAplikasi.hijauPekat,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Layar "Penjemputan selesai" seperti ringkasan setelah order selesai di aplikasi driver:
/// hasil timbang, total hari ini, lalu langsung diarahkan ke tugas berikutnya bila ada.
/// Mengembalikan true bila bentor memilih lanjut ke tugas berikutnya.
class _SelesaiTugasPage extends ConsumerWidget {
  const _SelesaiTugasPage({required this.tugas, required this.setoran, required this.berikut, required this.posisi});

  final Penjemputan tugas;
  final Setoran setoran;
  final Penjemputan? berikut;
  final LatLng? posisi;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hariIni = ref.watch(_rekapBentorProvider).value?.hariIni;
    final nama = tugas.warga?.name ?? 'warga';
    final lanjut = berikut;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: TemaAplikasi.hijauPekat,
        body: DecoratedBox(
          decoration: kainTubaba,
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, batas) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: (batas.maxHeight - 42).clamp(0, double.infinity)),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Spacer(),
                        const Center(child: _CentangBerhasil()),
                        const SizedBox(height: 18),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            'Penjemputan selesai!',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          setoran.donasi
                              ? 'Donasi sampah dari $nama sudah tercatat.'
                              : 'Hasil timbang sudah masuk ke saldo $nama.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.4),
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                          child: Row(
                            children: [
                              Expanded(child: AngkaProfil(label: 'Berat ditimbang', nilai: kg(setoran.totalKg))),
                              Expanded(
                                child: AngkaProfil(
                                  label: setoran.donasi ? 'Jenis setoran' : 'Masuk saldo warga',
                                  nilai: setoran.donasi ? 'Donasi' : rupiah(setoran.totalNilai),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (hariIni != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Hari ini: ${angka(hariIni.jemputSelesai)} jemput selesai, total ${kg(hariIni.totalKg)}.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                        ],
                        const Spacer(),
                        const SizedBox(height: 20),
                        if (lanjut != null) ...[
                          _KartuBerikut(tugas: lanjut, meter: _meterDari(posisi, lanjut)),
                          const SizedBox(height: 12),
                        ],
                        FilledButton.icon(
                          onPressed: () => Navigator.pop(context, lanjut != null),
                          style: FilledButton.styleFrom(
                            backgroundColor: TemaAplikasi.limau,
                            foregroundColor: TemaAplikasi.hijauPekat,
                            minimumSize: const Size.fromHeight(56),
                          ),
                          icon: Icon(lanjut != null ? Icons.arrow_forward_rounded : Icons.wifi_tethering),
                          label: Text(lanjut != null ? 'Lanjut ke tugas berikutnya' : 'Kembali menunggu tugas'),
                        ),
                        if (lanjut != null)
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            style: TextButton.styleFrom(foregroundColor: Colors.white),
                            child: const Text('Kembali ke beranda'),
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
}

/// Centang perayaan: lingkaran limau memantul masuk, lalu dua gelombang melebar
/// dan memudar sekali (bukan animasi berulang).
class _CentangBerhasil extends StatelessWidget {
  const _CentangBerhasil();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 150,
        height: 150,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 1300),
          builder: (_, t, _) {
            // 0–0,45: lingkaran memantul; 0,25–1: gelombang melebar
            final pantul = Curves.elasticOut.transform((t / .45).clamp(0, 1));
            final gelombang = Curves.easeOut.transform(((t - .25) / .75).clamp(0, 1));
            return Stack(
              alignment: Alignment.center,
              children: [
                for (final jeda in const [0.0, .25])
                  Opacity(
                    opacity: ((1 - (gelombang - jeda).clamp(0, 1)) * (gelombang > jeda ? .45 : 0)).toDouble(),
                    child: Container(
                      width: 88 + 62 * (gelombang - jeda).clamp(0, 1).toDouble(),
                      height: 88 + 62 * (gelombang - jeda).clamp(0, 1).toDouble(),
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: TemaAplikasi.limau, width: 3)),
                    ),
                  ),
                Transform.scale(
                  scale: pantul,
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: TemaAplikasi.limau,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: TemaAplikasi.limau.withValues(alpha: .45), blurRadius: 24)],
                    ),
                    child: const Icon(Icons.check_rounded, size: 52, color: TemaAplikasi.hijauPekat),
                  ),
                ),
              ],
            );
          },
        ),
      );
}

/// Tugas berikutnya di layar selesai: siapa, kapan, dan seberapa jauh.
class _KartuBerikut extends StatelessWidget {
  const _KartuBerikut({required this.tugas, required this.meter});

  final Penjemputan tugas;
  final double? meter;

  @override
  Widget build(BuildContext context) {
    final t = tugas;
    final jarak = _jarakEta(meter);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        children: [
          const Icon(Icons.flag_outlined, color: TemaAplikasi.limau),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TUGAS BERIKUTNYA',
                  style: TextStyle(color: TemaAplikasi.limau, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .8),
                ),
                const SizedBox(height: 2),
                Text(t.warga?.name ?? 'Warga', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                Text(
                  [
                    if (t.jadwalAt != null) jadwalRamah(t.jadwalAt!),
                    if (jarak.isNotEmpty) jarak,
                    if (t.belumDiterima) 'belum diterima',
                  ].join(' · '),
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pusat bantuan bentor: jawaban singkat untuk pertanyaan yang sering muncul di jalan.
class BantuanBentorPage extends StatelessWidget {
  const BantuanBentorPage({super.key});

  static const _tanya = [
    (
      'Bagaimana cara menerima tugas?',
      'Selama online, beranda menampilkan "Menunggu tugas…". Saat bank sampah menugaskanmu, HP bergetar dan layar '
          '"Tugas baru!" muncul. Geser tombol hijau untuk menerima. Kalau terlewat, tugas tetap ada di beranda dengan '
          'tanda "Belum diterima". Tidak bisa mengambilnya? Ketuk "Tidak bisa ambil" agar tugas kembali ke bank sampah.',
    ),
    (
      'Apa arti langkah 1 sampai 5?',
      'Setiap tugas berjalan lima langkah: Terima, Berangkat, Sampai, Ambil, lalu Timbang. Panel bawah selalu '
          'menunjukkan langkah yang sedang kamu kerjakan dan satu tombol geser untuk lanjut ke langkah berikutnya.',
    ),
    (
      'Kenapa harus menerima tugas dulu?',
      'Agar bank sampah dan warga tahu kamu sudah melihat tugasnya dan akan datang sesuai jadwal. '
          'Berangkat menjemput juga otomatis dianggap menerima.',
    ),
    (
      'Kapan lokasiku dibagikan?',
      'Selama kamu online, lokasimu terlihat oleh bank sampah untuk peta armada dan penugasan. Warga hanya '
          'melihatnya saat kamu menuju rumahnya. Saat istirahat, lokasi berhenti dibagikan dan dihapus. '
          'Di Android ada notifikasi "Berbagi lokasi" selama aplikasi berjalan di latar.',
    ),
    (
      'Perkiraan waktu tiba dihitung dari mana?',
      'Dari jarak garis lurus ke rumah warga dengan kecepatan rata-rata 25 km/jam. Itu perkiraan; '
          'rute sebenarnya bisa lebih jauh. Ketuk Navigasi untuk membuka Google Maps.',
    ),
    (
      'Warga tidak ada di rumah. Apa yang harus kulakukan?',
      'Geser "sudah sampai" agar warga dikabari dan timer tunggu berjalan. Hubungi lewat tombol chat atau telepon '
          'di samping nama warga. Kalau tetap tidak bisa, pilih "Lapor kendala" supaya bank sampah menjadwalkan ulang.',
    ),
    (
      'Bagaimana jika timbangan di lokasi tidak ada?',
      'Geser "sampah sudah diambil", bawa sampahnya ke bank sampah, lalu pengelola mencatat setorannya.',
    ),
    (
      'Kapan sebaiknya memilih Istirahat?',
      'Saat kamu tidak bisa menerima tugas baru. Selama bertugas status tidak bisa diubah; selesaikan tugas dulu.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pusat bantuan')),
        body: ListView(
          padding: paddingAman(context, dasar: const EdgeInsets.fromLTRB(16, 8, 16, 24)),
          children: [
            for (final (tanya, jawab) in _tanya)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  shape: const Border(),
                  title: Text(tanya, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text(jawab, style: const TextStyle(height: 1.45))],
                ),
              ),
          ],
        ),
      );
}
