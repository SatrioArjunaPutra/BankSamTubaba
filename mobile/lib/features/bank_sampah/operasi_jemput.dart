import '../../core/foto_profil.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_map/flutter_map.dart' show Marker;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/komponen_ui.dart';
import '../../core/models/operasional.dart';
import '../../core/models/transaksi.dart';
import '../../core/peta.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_controller.dart';
import 'bs_providers.dart';
import 'kelola_bentor_page.dart' show labelStatusArmada;

/// Operasi jemput pengelola bergaya dasbor dispatcher: permintaan masuk, penugasan
/// pintar, kabar lewat WhatsApp, peta armada, dan kinerja tiap bentor.

const _oranye = Color(0xFFEA580C);

/// Tugas berjalan (dijadwalkan dan menuju) untuk peta armada.
final _tugasBerjalanBsProvider = FutureProvider.autoDispose<List<Penjemputan>>(
  (ref) async => (await ref.watch(bankSampahRepositoryProvider).penjemputan('dijadwalkan,menuju')).items,
);

/// Lama menunggu sejak [sejak], seperti penghitung waktu pesanan di aplikasi mitra:
/// hijau di awal, kuning setelah [kuning], merah setelah [merah].
class ChipTunggu extends StatelessWidget {
  const ChipTunggu({
    super.key,
    required this.sejak,
    required this.label,
    this.kuning = const Duration(minutes: 15),
    this.merah = const Duration(minutes: 30),
  });

  final DateTime sejak;
  final String label;
  final Duration kuning;
  final Duration merah;

  /// "baru saja", "12 mnt", "1 jam 5 mnt", "2 hari".
  static String durasi(Duration d) {
    if (d.inMinutes < 1) return 'baru saja';
    if (d.inMinutes < 60) return '${d.inMinutes} mnt';
    if (d.inHours < 24) return d.inMinutes % 60 == 0 ? '${d.inHours} jam' : '${d.inHours} jam ${d.inMinutes % 60} mnt';
    return '${d.inDays} hari';
  }

  @override
  Widget build(BuildContext context) {
    final lama = DateTime.now().difference(sejak);
    final (latar, warna) = lama >= merah
        ? (const Color(0xFFFEE2E2), const Color(0xFFB91C1C))
        : lama >= kuning
            ? (const Color(0xFFFEF3C7), TemaAplikasi.kuningTua)
            : (TemaAplikasi.hijauLembut, TemaAplikasi.hijau);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: latar, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 14, color: warna),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              '$label ${durasi(lama)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: warna),
            ),
          ),
        ],
      ),
    );
  }
}

typedef HasilPenugasan = ({Armada armada, DateTime jadwal});

/// Tugaskan bentor lewat lembar penugasan pintar, lalu tawarkan mengabari bentor
/// lewat WhatsApp (pengganti notifikasi push yang belum ada). True bila tersimpan.
Future<bool> tugaskanJemput(BuildContext context, WidgetRef ref, Penjemputan p, {bool ulang = false}) async {
  final hasil = await tampilkanSheet<HasilPenugasan>(context, (_) => FormJadwalJemput(penjemputan: p, ulang: ulang));
  if (hasil == null) return false;
  ref
    ..invalidate(permintaanBaruBsProvider)
    ..invalidate(jumlahJemputBsProvider)
    ..invalidate(dashboardBsProvider)
    ..invalidate(armadaBsProvider);
  final hp = hasil.armada.driver?.phone;
  if (context.mounted && hp != null && hp.trim().isNotEmpty) {
    await tampilkanSheet<void>(context, (_) => _KabariBentor(penjemputan: p, hasil: hasil));
  }
  return true;
}

/// Bentor yang bisa ditugaskan, paling cocok lebih dulu. Skor dalam "km setara":
/// jarak posisi terakhir ke rumah warga (tanpa posisi dianggap 5 km, posisi basi +2 km),
/// tiap tugas berjalan +1,5 km, dan bentor yang sedang bertugas +3 km.
List<({Armada armada, double? meter})> urutkanCalon(List<Armada> armada, LatLng rumah) {
  final calon = [
    for (final a in armada)
      if (a.driverAktif && a.status != 'nonaktif')
        (
          armada: a,
          meter: a.lokasi == null ? null : const Distance().as(LengthUnit.Meter, LatLng(a.lokasi!.lat, a.lokasi!.lng), rumah),
        ),
  ];
  double skor(({Armada armada, double? meter}) c) =>
      (c.meter == null ? 5 : c.meter! / 1000) +
      (c.armada.lokasiBasi ? 2 : 0) +
      c.armada.tugasAktif * 1.5 +
      (c.armada.status == 'bertugas' ? 3 : 0);
  calon.sort((a, b) => skor(a).compareTo(skor(b)));
  return calon;
}

/// Lembar penugasan pintar: setiap bentor tampil dengan jarak ke rumah warga, beban
/// hari ini, dan nilainya; yang paling cocok diberi label "Disarankan" dan dipilih
/// lebih dulu. Waktu bisa dipilih cepat (1 jam lagi, besok pagi) atau manual.
class FormJadwalJemput extends ConsumerStatefulWidget {
  const FormJadwalJemput({super.key, required this.penjemputan, this.ulang = false});

  final Penjemputan penjemputan;

  /// Ganti bentor atau waktu untuk penjemputan yang sudah dijadwalkan.
  final bool ulang;

  @override
  ConsumerState<FormJadwalJemput> createState() => _FormJadwalJemputState();
}

class _FormJadwalJemputState extends ConsumerState<FormJadwalJemput> {
  int? _armadaId;
  bool _pilihanAwal = false;
  DateTime _jadwal = DateTime.now().add(const Duration(hours: 1));
  bool _menyimpan = false;

  static DateTime _besokPagi() {
    final kini = DateTime.now();
    return DateTime(kini.year, kini.month, kini.day + 1, 8);
  }

  Future<void> _pilihWaktu() async {
    final tgl = await showDatePicker(
      context: context,
      initialDate: _jadwal,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (tgl == null || !mounted) return;
    final jam = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_jadwal));
    if (jam == null) return;
    setState(() => _jadwal = DateTime(tgl.year, tgl.month, tgl.day, jam.hour, jam.minute));
  }

  Future<void> _simpan(Armada armada) async {
    setState(() => _menyimpan = true);
    final repo = ref.read(bankSampahRepositoryProvider);
    final ok = await jalankan(
      context,
      () => widget.ulang
          ? repo.jadwalUlang(widget.penjemputan.id, armada.id, _jadwal)
          : repo.jadwalkan(widget.penjemputan.id, armada.id, _jadwal),
      sukses: widget.ulang ? 'Jadwal diperbarui. Warga dan bentor sudah dikabari.' : 'Penjemputan dijadwalkan.',
    );
    if (!mounted) return;
    setState(() => _menyimpan = false);
    if (ok) Navigator.pop<HasilPenugasan>(context, (armada: armada, jadwal: _jadwal));
  }

  @override
  Widget build(BuildContext context) {
    final armada = ref.watch(armadaBsProvider);
    final p = widget.penjemputan;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: TampilanAsync(
        nilai: armada,
        onUlang: () => ref.invalidate(armadaBsProvider),
        data: (data) {
          final calon = urutkanCalon(data.$1, LatLng(p.lat, p.lng));
          if (!_pilihanAwal && calon.isNotEmpty) {
            _pilihanAwal = true;
            _armadaId = calon.first.armada.id;
          }
          final dipilih = calon.where((c) => c.armada.id == _armadaId).firstOrNull?.armada;
          final besok = _besokPagi();
          final sejam = DateTime.now().add(const Duration(hours: 1));
          bool sama(DateTime a, DateTime b) => a.difference(b).inMinutes.abs() < 2;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.ulang ? 'Jadwal ulang atau ganti bentor' : 'Jadwalkan penjemputan',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              Text(
                '${p.warga?.name ?? 'Warga'} · ${p.alamat}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: TemaAplikasi.redup),
              ),
              const SizedBox(height: 14),
              const Row(
                children: [
                  Text('Pilih bentor', style: TextStyle(fontWeight: FontWeight.w800)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'urut dari yang paling dekat dan longgar',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: TemaAplikasi.redup),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (calon.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('Belum ada bentor yang online. Aktifkan armada di Kelola bentor.'),
                ),
              for (final (i, c) in calon.indexed)
                MunculBertahap(
                  urutan: i < 5 ? i : 0,
                  child: _KartuCalon(
                    calon: c,
                    disarankan: i == 0,
                    dipilih: c.armada.id == _armadaId,
                    onTap: () => setState(() => _armadaId = c.armada.id),
                  ),
                ),
              const SizedBox(height: 8),
              const Text('Waktu jemput', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('1 jam lagi'),
                    selected: sama(_jadwal, sejam),
                    onSelected: (_) => setState(() => _jadwal = DateTime.now().add(const Duration(hours: 1))),
                  ),
                  ChoiceChip(
                    label: const Text('Besok 08.00'),
                    selected: sama(_jadwal, besok),
                    onSelected: (_) => setState(() => _jadwal = _besokPagi()),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.event, size: 18),
                    label: Text(waktuRamah(_jadwal)),
                    onPressed: _pilihWaktu,
                    tooltip: 'Pilih tanggal dan jam',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: dipilih == null || _menyimpan ? null : () => _simpan(dipilih),
                child: const Text('Simpan jadwal'),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Satu calon bentor: nama, status, jarak ke warga, beban hari ini, dan nilai.
class _KartuCalon extends StatelessWidget {
  const _KartuCalon({required this.calon, required this.disarankan, required this.dipilih, required this.onTap});

  final ({Armada armada, double? meter}) calon;
  final bool disarankan;
  final bool dipilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = calon.armada;
    final meter = calon.meter;
    final nama = a.driver?.name ?? '-';
    final warna = a.status == 'siaga' ? TemaAplikasi.hijau : TemaAplikasi.kuningTua;
    final bentuk = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: dipilih ? TemaAplikasi.hijau : TemaAplikasi.garis, width: dipilih ? 2 : 1),
    );
    final jarak = meter == null ? 'Lokasi belum ada' : '${jarakKm(meter / 1000)}${a.lokasiBasi ? ' (posisi lama)' : ''}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: dipilih,
        label: '$nama · ${a.platNomor}${disarankan ? ', disarankan' : ''}',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          decoration: ShapeDecoration(color: dipilih ? TemaAplikasi.hijauLembut : Colors.white, shape: bentuk),
          child: Material(
            type: MaterialType.transparency,
            shape: bentuk,
            child: InkWell(
              customBorder: bentuk,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            FotoProfil(nama: nama, url: a.driver?.fotoUrl),
                            Positioned(
                              right: -1,
                              bottom: -1,
                              child: Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: warna,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('$nama · ${a.platNomor}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(labelStatusArmada(a.status), style: TextStyle(fontSize: 12, color: warna, fontWeight: FontWeight.w700)),
                                  if (disarankan)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(color: TemaAplikasi.limau, borderRadius: BorderRadius.circular(99)),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.auto_awesome, size: 13, color: TemaAplikasi.hijauPekat),
                                          SizedBox(width: 3),
                                          Text(
                                            'Disarankan',
                                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          transitionBuilder: (anak, gerak) => ScaleTransition(scale: gerak, child: anak),
                          child: Icon(
                            dipilih ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                            key: ValueKey(dipilih),
                            color: dipilih ? TemaAplikasi.hijau : TemaAplikasi.garis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _Info(ikon: Icons.near_me_outlined, teks: jarak),
                        _Info(ikon: Icons.assignment_outlined, teks: '${a.tugasAktif} tugas berjalan'),
                        _Info(
                          ikon: Icons.scale_outlined,
                          teks: a.kapasitasKg == null ? '${kg(a.kgHariIni)} hari ini' : '${kg(a.kgHariIni)} / ${kg(a.kapasitasKg)} hari ini',
                        ),
                        if (a.rata2Rating != null)
                          _Info(ikon: Icons.star_rounded, teks: a.rata2Rating!.toStringAsFixed(1).replaceAll('.', ',')),
                      ],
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
}

class _Info extends StatelessWidget {
  const _Info({required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: TemaAplikasi.latar, borderRadius: BorderRadius.circular(99)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ikon, size: 14, color: TemaAplikasi.redup),
            const SizedBox(width: 4),
            Text(teks, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

/// Isi pesan WhatsApp untuk bentor yang baru ditugaskan.
String pesanTugasWhatsApp({required String namaBentor, required String namaBank, required Penjemputan p, required DateTime jadwal}) {
  final sapaan = namaBentor.trim().split(' ').first;
  return [
    'Halo $sapaan, ada tugas jemput baru dari $namaBank:',
    '• Warga: ${p.warga?.name ?? '-'}',
    '• Alamat: ${p.alamat}',
    '• Jadwal: ${jadwalRamah(jadwal)}',
    if (p.perkiraanKg != null) '• Perkiraan: ${kg(p.perkiraanKg)}',
    'Buka aplikasi Bank Sampah Tubaba lalu geser untuk menerima tugasnya.',
  ].join('\n');
}

/// Setelah menugaskan: bentor melihat tugas di aplikasinya; kalau aplikasinya sedang
/// ditutup, pengelola bisa langsung mengabarinya lewat WhatsApp.
class _KabariBentor extends ConsumerWidget {
  const _KabariBentor({required this.penjemputan, required this.hasil});

  final Penjemputan penjemputan;
  final HasilPenugasan hasil;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = hasil.armada;
    final nama = a.driver?.name ?? 'Bentor';
    final bank = ref.watch(authProvider).value?.bankSampah?.nama ?? 'bank sampah';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: .4, end: 1),
              duration: const Duration(milliseconds: 520),
              curve: Curves.elasticOut,
              builder: (_, s, anak) => Transform.scale(scale: s, child: anak),
              child: Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(color: TemaAplikasi.limau, shape: BoxShape.circle),
                child: const Icon(Icons.send_rounded, color: TemaAplikasi.hijauPekat, size: 30),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Tugas terkirim ke $nama',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Bentor melihatnya di aplikasi. Kalau aplikasinya sedang ditutup, kabari lewat WhatsApp agar tugas segera diterima.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.4, color: TemaAplikasi.redup),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () async {
              final pesan = pesanTugasWhatsApp(namaBentor: nama, namaBank: bank, p: penjemputan, jadwal: hasil.jadwal);
              final ok = await launchUrl(
                Uri.parse('https://wa.me/${nomorWhatsApp(a.driver!.phone!)}?text=${Uri.encodeComponent(pesan)}'),
                mode: LaunchMode.externalApplication,
              ).catchError((_) => false);
              if (!context.mounted) return;
              if (!ok) {
                tampilPesan(context, 'Tidak bisa membuka WhatsApp.', gagal: true);
                return;
              }
              Navigator.pop(context);
            },
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.chat_rounded),
            label: const Text('Kabari lewat WhatsApp'),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Selesai')),
        ],
      ),
    );
  }
}

/// Layar penuh saat permintaan jemput baru masuk, seperti pesanan masuk di aplikasi
/// mitra: lokasi warga di peta, perkiraan, catatan, dan foto, lalu langsung tugaskan.
/// Mengembalikan true bila pengelola memilih menugaskan sekarang.
class PermintaanMasukPage extends ConsumerStatefulWidget {
  const PermintaanMasukPage({super.key, required this.permintaan, this.jumlah = 1});

  final Penjemputan permintaan;
  final int jumlah;

  @override
  ConsumerState<PermintaanMasukPage> createState() => _PermintaanMasukPageState();
}

class _PermintaanMasukPageState extends ConsumerState<PermintaanMasukPage> {
  Timer? _getar;

  @override
  void initState() {
    super.initState();
    // Tiga getaran seperti pesanan masuk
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

  @override
  Widget build(BuildContext context) {
    final p = widget.permintaan;
    final rumah = LatLng(p.lat, p.lng);
    final bank = ref.watch(titikBankBsProvider).value;
    final atas = MediaQuery.paddingOf(context).top;
    final meter = bank == null ? null : const Distance().as(LengthUnit.Meter, bank, rumah);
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
                    batas: [rumah, ?bank],
                    paddingBatas: EdgeInsets.fromLTRB(56, atas + 90, 56, 48),
                    penanda: [
                      if (bank != null) penandaPin(bank, warna: TemaAplikasi.kuningTua, ikon: Icons.warehouse_rounded),
                      penandaPin(rumah, warna: _oranye, ikon: Icons.inventory_2_rounded),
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
                          widget.jumlah > 1 ? '${widget.jumlah} PERMINTAAN BARU' : 'PERMINTAAN BARU',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat, letterSpacing: .6),
                        ),
                      ),
                      const Spacer(),
                      Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: 'Tutup',
                          onPressed: () => Navigator.pop(context, false),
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
                      child: Text(
                        'Permintaan jemput baru!',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (p.createdAt != null) ...[
                      const SizedBox(height: 8),
                      Align(alignment: Alignment.centerLeft, child: ChipTunggu(sejak: p.createdAt!, label: 'Masuk')),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: _Angka(label: 'Dari bank sampah', nilai: meter == null ? '—' : jarakKm(meter / 1000))),
                        Expanded(child: _Angka(label: 'Perkiraan berat', nilai: p.perkiraanKg == null ? '—' : kg(p.perkiraanKg))),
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
                              Text(p.warga?.name ?? 'Warga', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text(p.alamat, style: const TextStyle(fontSize: 13.5, height: 1.35)),
                              if (p.catatan != null && p.catatan!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text('“${p.catatan}”', style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic, color: TemaAplikasi.redup)),
                              ],
                            ],
                          ),
                        ),
                        if (p.fotoUrl != null) ...[
                          const SizedBox(width: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              p.fotoUrl!,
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
                    FilledButton.icon(
                      onPressed: () => Navigator.pop(context, true),
                      style: FilledButton.styleFrom(
                        backgroundColor: TemaAplikasi.hijauPekat,
                        foregroundColor: TemaAplikasi.limau,
                        minimumSize: const Size.fromHeight(56),
                      ),
                      icon: const Icon(Icons.two_wheeler),
                      label: const Text('Tugaskan bentor'),
                    ),
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Nanti saja')),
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

class _Angka extends StatelessWidget {
  const _Angka({required this.label, required this.nilai});

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(nilai, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat)),
          Text(label, style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup)),
        ],
      );
}

/// Warna penanda bentor menurut status; posisi basi dipudarkan.
Color _warnaArmada(Armada a) => !a.online || a.lokasiBasi
    ? TemaAplikasi.redup
    : (a.status == 'bertugas' ? TemaAplikasi.kuningTua : TemaAplikasi.hijau);

/// Peta armada seperti dasbor dispatcher: posisi bentor yang online (warna sesuai
/// status), permintaan jemput yang menunggu, dan tugas berjalan. Diperbarui tiap 15 detik.
class PetaArmadaPage extends ConsumerStatefulWidget {
  const PetaArmadaPage({super.key});

  @override
  ConsumerState<PetaArmadaPage> createState() => _PetaArmadaPageState();
}

class _PetaArmadaPageState extends ConsumerState<PetaArmadaPage> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _segarkan());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _segarkan() => ref
    ..invalidate(armadaBsProvider)
    ..invalidate(permintaanBaruBsProvider)
    ..invalidate(_tugasBerjalanBsProvider);

  Future<void> _tugaskan(Penjemputan p) async {
    if (await tugaskanJemput(context, ref, p)) _segarkan();
  }

  void _rincianArmada(Armada a) => tampilkanSheet<void>(context, (_) => _RincianArmada(armada: a));

  void _rincianPermintaan(Penjemputan p) => tampilkanSheet<void>(
        context,
        (c) => _RincianPermintaan(
          permintaan: p,
          onTugaskan: () {
            Navigator.pop(c);
            _tugaskan(p);
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final armadaAsync = ref.watch(armadaBsProvider);
    final permintaanAsync = ref.watch(permintaanBaruBsProvider);
    final armada = armadaAsync.value?.$1 ?? const <Armada>[];
    final permintaan = permintaanAsync.value ?? const <Penjemputan>[];
    final berjalan = ref.watch(_tugasBerjalanBsProvider).value ?? const <Penjemputan>[];
    final bank = ref.watch(titikBankBsProvider).value;
    final atas = MediaQuery.paddingOf(context).top;
    final berposisi = armada.where((a) => a.lokasi != null).toList();
    // Kamera dipaskan sekali setelah data pertama datang, tidak setiap pembaruan
    final siap = armadaAsync.hasValue && permintaanAsync.hasValue;
    int jumlah(String s) => armada.where((a) => a.driverAktif && a.status == s).length;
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
            child: BackButton(onPressed: () => Navigator.of(context).maybePop()),
          ),
        ),
        title: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: TemaAplikasi.hijauPekat,
            borderRadius: BorderRadius.circular(99),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .2), blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: const Text('Peta armada', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: PetaOsm(
              key: ValueKey(siap),
              pusat: bank ?? pusatTubaba,
              zoom: bank == null ? 10 : 13,
              kontrolZoom: true,
              batas: [
                ?bank,
                for (final a in berposisi) LatLng(a.lokasi!.lat, a.lokasi!.lng),
                for (final p in permintaan) LatLng(p.lat, p.lng),
                for (final p in berjalan) LatLng(p.lat, p.lng),
              ],
              // Kanan lebih lebar: tombol zoom tidak menutupi titik
              paddingBatas: EdgeInsets.fromLTRB(56, atas + 80, 84, 250),
              penanda: [
                if (bank != null) penandaPin(bank, warna: TemaAplikasi.kuningTua, ikon: Icons.warehouse_rounded),
                for (final p in berjalan) penandaPin(LatLng(p.lat, p.lng), warna: TemaAplikasi.hijau, ikon: Icons.home_rounded),
                for (final p in permintaan)
                  penandaPin(LatLng(p.lat, p.lng), warna: _oranye, ikon: Icons.inventory_2_rounded, onTap: () => _rincianPermintaan(p)),
                for (final a in berposisi) _penandaArmada(a, () => _rincianArmada(a)),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                boxShadow: [BoxShadow(color: TemaAplikasi.hijauPekat.withValues(alpha: .18), blurRadius: 24, offset: const Offset(0, -6))],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _Legenda(warna: TemaAplikasi.hijau, teks: '${jumlah('siaga')} siaga'),
                          _Legenda(warna: TemaAplikasi.kuningTua, teks: '${jumlah('bertugas')} bertugas'),
                          _Legenda(warna: TemaAplikasi.redup, teks: '${jumlah('nonaktif')} istirahat'),
                          _Legenda(warna: _oranye, teks: '${permintaan.length} permintaan', ikon: Icons.inventory_2_rounded),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (permintaan.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Tidak ada permintaan yang menunggu. Ketuk bentor di peta untuk melihat rinciannya.',
                            style: TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
                          ),
                        )
                      else
                        SizedBox(
                          height: 132,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: permintaan.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 10),
                            itemBuilder: (_, i) => _KartuPermintaanPeta(
                              permintaan: permintaan[i],
                              onTap: () => _rincianPermintaan(permintaan[i]),
                              onTugaskan: () => _tugaskan(permintaan[i]),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Marker _penandaArmada(Armada a, VoidCallback onTap) {
    final nama = a.driver?.name ?? 'Bentor';
    final warna = _warnaArmada(a);
    return Marker(
      point: LatLng(a.lokasi!.lat, a.lokasi!.lng),
      width: 44,
      height: 44,
      child: Semantics(
        button: true,
        label: 'Bentor $nama, ${labelStatusArmada(a.status)}',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              color: warna,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 6, offset: const Offset(0, 2))],
            ),
            child: const Icon(Icons.two_wheeler, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}

class _Legenda extends StatelessWidget {
  const _Legenda({required this.warna, required this.teks, this.ikon});

  final Color warna;
  final String teks;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: warna.withValues(alpha: .1), borderRadius: BorderRadius.circular(99)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ikon != null)
              Icon(ikon, size: 13, color: warna)
            else
              Container(width: 9, height: 9, decoration: BoxDecoration(color: warna, shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text(teks, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: warna)),
          ],
        ),
      );
}

class _KartuPermintaanPeta extends StatelessWidget {
  const _KartuPermintaanPeta({required this.permintaan, required this.onTap, required this.onTugaskan});

  final Penjemputan permintaan;
  final VoidCallback onTap;
  final VoidCallback onTugaskan;

  @override
  Widget build(BuildContext context) {
    final p = permintaan;
    return SizedBox(
      width: 250,
      child: Material(
        color: TemaAplikasi.latar,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    FotoProfil(nama: p.warga?.name ?? 'Warga', url: p.warga?.fotoUrl, ukuran: 34),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        p.warga?.name ?? 'Warga',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (p.createdAt != null) Flexible(child: ChipTunggu(sejak: p.createdAt!, label: 'Tunggu')),
                  ],
                ),
                const SizedBox(height: 2),
                Text(p.alamat, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup)),
                const Spacer(),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: onTugaskan,
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14)),
                    child: const Text('Tugaskan'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "baru saja" atau "12 mnt lalu".
String _sejak(DateTime t) {
  final lama = DateTime.now().difference(t);
  return lama.inMinutes < 1 ? 'baru saja' : '${ChipTunggu.durasi(lama)} lalu';
}

/// Rincian bentor dari peta: status, posisi terakhir, beban hari ini, dan kontak.
class _RincianArmada extends StatelessWidget {
  const _RincianArmada({required this.armada});

  final Armada armada;

  @override
  Widget build(BuildContext context) {
    final a = armada;
    final hp = a.driver?.phone;
    final diperbarui = a.lokasiDiperbarui;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FotoProfil(nama: a.driver?.name ?? 'Bentor', url: a.driver?.fotoUrl, ukuran: 48, bingkai: _warnaArmada(a), tebalBingkai: 2.5),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${a.driver?.name ?? 'Bentor'} · ${a.platNomor}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            [
              labelStatusArmada(a.status),
              if (diperbarui != null) 'posisi diperbarui ${_sejak(diperbarui)}',
              if (a.lokasiBasi) 'sinyal mungkin hilang',
            ].join(' · '),
            style: TextStyle(color: _warnaArmada(a), fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _Angka(label: 'Tugas berjalan', nilai: '${a.tugasAktif}')),
              Expanded(child: _Angka(label: 'Jemput hari ini', nilai: '${a.selesaiHariIni}')),
              Expanded(child: _Angka(label: 'Sampah hari ini', nilai: kg(a.kgHariIni))),
            ],
          ),
          if (hp != null && hp.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri(scheme: 'tel', path: hp), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.phone_outlined),
                    label: const Text('Telepon'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => launchUrl(Uri.parse('https://wa.me/${nomorWhatsApp(hp)}'), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.chat_rounded),
                    label: const Text('WhatsApp'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _RincianPermintaan extends StatelessWidget {
  const _RincianPermintaan({required this.permintaan, required this.onTugaskan});

  final Penjemputan permintaan;
  final VoidCallback onTugaskan;

  @override
  Widget build(BuildContext context) {
    final p = permintaan;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FotoProfil(nama: p.warga?.name ?? 'Warga', url: p.warga?.fotoUrl, ukuran: 44),
              const SizedBox(width: 12),
              Expanded(child: Text(p.warga?.name ?? 'Warga', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
              if (p.createdAt != null) Flexible(child: ChipTunggu(sejak: p.createdAt!, label: 'Tunggu')),
            ],
          ),
          const SizedBox(height: 4),
          Text(p.alamat, style: const TextStyle(height: 1.35)),
          if (p.perkiraanKg != null) Text('Perkiraan ${kg(p.perkiraanKg)}', style: const TextStyle(color: TemaAplikasi.redup)),
          if (p.catatan != null && p.catatan!.isNotEmpty)
            Text('“${p.catatan}”', style: const TextStyle(fontStyle: FontStyle.italic, color: TemaAplikasi.redup)),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onTugaskan,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.two_wheeler),
            label: const Text('Tugaskan bentor'),
          ),
        ],
      ),
    );
  }
}

final _kinerjaBentorProvider = FutureProvider.autoDispose.family<List<KinerjaArmada>, String>(
  (ref, bulan) => ref.watch(bankSampahRepositoryProvider).kinerjaBentor(bulan: bulan),
);

/// Kinerja tiap bentor per bulan seperti dasbor armada: peringkat jemput selesai,
/// berat, ketepatan tiba, kecepatan menerima tugas, dan nilai warga.
class KinerjaBentorPage extends ConsumerStatefulWidget {
  const KinerjaBentorPage({super.key});

  @override
  ConsumerState<KinerjaBentorPage> createState() => _KinerjaBentorPageState();
}

class _KinerjaBentorPageState extends ConsumerState<KinerjaBentorPage> {
  late DateTime _bulan = DateTime(DateTime.now().year, DateTime.now().month);

  String get _kunci => DateFormat('yyyy-MM').format(_bulan);

  bool get _bulanIni {
    final kini = DateTime.now();
    return _bulan.year == kini.year && _bulan.month == kini.month;
  }

  void _geser(int arah) => setState(() => _bulan = DateTime(_bulan.year, _bulan.month + arah));

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(_kinerjaBentorProvider(_kunci));
    return Scaffold(
      appBar: AppBar(title: const Text('Kinerja bentor')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(_kinerjaBentorProvider(_kunci).future),
        child: ListView(
          padding: paddingAman(context, dasar: const EdgeInsets.fromLTRB(16, 8, 16, 24)),
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
              decoration: kainTubaba.copyWith(borderRadius: BorderRadius.circular(22)),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Bulan sebelumnya',
                        onPressed: () => _geser(-1),
                        icon: const Icon(Icons.chevron_left, color: Colors.white),
                      ),
                      Expanded(
                        child: Text(
                          DateFormat('MMMM yyyy', 'id_ID').format(_bulan),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Bulan berikutnya',
                        onPressed: _bulanIni ? null : () => _geser(1),
                        icon: Icon(Icons.chevron_right, color: _bulanIni ? Colors.white30 : Colors.white),
                      ),
                    ],
                  ),
                  if (data.value case final daftar?) _RingkasArmada(daftar: daftar),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TampilanAsync(
              nilai: data,
              onUlang: () => ref.invalidate(_kinerjaBentorProvider(_kunci)),
              data: (daftar) => daftar.isEmpty
                  ? const Kosong(pesan: 'Belum ada bentor di bank sampah ini.', ikon: Icons.two_wheeler)
                  : Column(
                      children: [
                        for (final (i, k) in daftar.indexed)
                          MunculBertahap(urutan: i < 6 ? i : 0, child: _KartuKinerja(peringkat: i + 1, kinerja: k)),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingkasArmada extends StatelessWidget {
  const _RingkasArmada({required this.daftar});

  final List<KinerjaArmada> daftar;

  @override
  Widget build(BuildContext context) {
    final selesai = daftar.fold<int>(0, (n, k) => n + k.jemputSelesai);
    final berat = daftar.fold<double>(0, (n, k) => n + k.totalKg);
    final terukur = daftar.where((k) => k.tepatWaktuPersen != null).toList();
    final tepat = terukur.isEmpty ? null : terukur.fold<int>(0, (n, k) => n + k.tepatWaktuPersen!) ~/ terukur.length;
    Widget kolom(String label, String nilai) => Expanded(
          child: Column(
            children: [
              Text(nilai, style: const TextStyle(color: TemaAplikasi.limau, fontSize: 20, fontWeight: FontWeight.w800)),
              Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
            ],
          ),
        );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        kolom('Jemput selesai', angka(selesai)),
        kolom('Sampah terkumpul', kg(berat)),
        kolom('Rata-rata tepat waktu', tepat == null ? '—' : '$tepat%'),
      ],
    );
  }
}

class _KartuKinerja extends StatelessWidget {
  const _KartuKinerja({required this.peringkat, required this.kinerja});

  final int peringkat;
  final KinerjaArmada kinerja;

  @override
  Widget build(BuildContext context) {
    final k = kinerja;
    final medali = switch (peringkat) {
      1 => const Color(0xFFCA8A04),
      2 => const Color(0xFF64748B),
      3 => const Color(0xFFB45309),
      _ => TemaAplikasi.hijau,
    };
    final aktif = k.jemputSelesai > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: TemaAplikasi.garis),
        boxShadow: [BoxShadow(color: TemaAplikasi.hijauPekat.withValues(alpha: .05), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox.square(
                dimension: 46,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    FotoProfil(nama: k.namaBentor, url: k.fotoBentor, ukuran: 46),
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: aktif ? medali : TemaAplikasi.redup,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: Text(
                          '$peringkat',
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(k.namaBentor, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    Text('${k.platNomor} · ${labelStatusArmada(k.status)}', style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup)),
                  ],
                ),
              ),
              if (k.rata2Rating != null)
                Row(
                  children: [
                    const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 18),
                    Text(
                      '${k.rata2Rating!.toStringAsFixed(1).replaceAll('.', ',')} (${k.jumlahRating})',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _Angka(label: 'Jemput', nilai: angka(k.jemputSelesai))),
              Expanded(child: _Angka(label: 'Berat', nilai: kg(k.totalKg))),
              Expanded(child: _Angka(label: 'Terima tugas', nilai: k.responsMenit == null ? '—' : '± ${k.responsMenit} mnt')),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text('Tepat waktu', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: (k.tepatWaktuPersen ?? 0) / 100),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 7,
                      backgroundColor: TemaAplikasi.garis,
                      valueColor: const AlwaysStoppedAnimation(TemaAplikasi.hijau),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                k.tepatWaktuPersen == null ? '—' : '${k.tepatWaktuPersen}%',
                style: const TextStyle(fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
