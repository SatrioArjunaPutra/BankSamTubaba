import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../core/format.dart';
import '../../core/foto_profil.dart';
import '../../core/models/lokasi_bentor.dart';
import '../../core/peta.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

const _intervalLacak = Duration(seconds: 15);

/// Posisi bentor yang sedang menuju, untuk warga pemilik penjemputan dan
/// pengelola bank sampah. Diperbarui tiap 15 detik selama halaman terbuka.
class LacakBentorPage extends ConsumerStatefulWidget {
  const LacakBentorPage({super.key, required this.penjemputanId});

  final int penjemputanId;

  @override
  ConsumerState<LacakBentorPage> createState() => _LacakBentorPageState();
}

class _LacakBentorPageState extends ConsumerState<LacakBentorPage> with WidgetsBindingObserver {
  LokasiBentor? _lokasi;
  String? _galat;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mulai();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _mulai();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  void _mulai() {
    _timer?.cancel();
    _muat();
    _timer = Timer.periodic(_intervalLacak, (_) => _muat());
  }

  Future<void> _muat() async {
    try {
      final lokasi = await ref.read(umumRepositoryProvider).lokasiBentor(widget.penjemputanId);
      if (mounted) {
        setState(() {
          _lokasi = lokasi;
          _galat = null;
        });
      }
    } catch (e) {
      if (mounted && _lokasi == null) setState(() => _galat = pesanDari(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _lokasi;
    return Scaffold(
      appBar: AppBar(title: const Text('Lacak bentor')),
      body: l == null
          ? Center(
              child: _galat == null
                  ? const CircularProgressIndicator()
                  : Padding(padding: const EdgeInsets.all(24), child: Text(_galat!, textAlign: TextAlign.center)),
            )
          : Column(
              children: [
                Expanded(
                  child: PetaOsm(
                    // Peta menyesuaikan kedua titik sekali saat posisi pertama muncul; zoom pengguna tidak di-reset
                    key: ValueKey(l.posisi != null),
                    pusat: l.posisi ?? l.tujuan,
                    zoom: 15,
                    kontrolZoom: true,
                    batas: [l.tujuan, ?l.posisi],
                    paddingBatas: const EdgeInsets.all(72),
                    penanda: [
                      penandaPin(l.tujuan, warna: TemaAplikasi.hijau, ikon: Icons.home_rounded),
                      if (l.posisi != null) _penandaBentor(l.posisi!, redup: l.basi),
                    ],
                  ),
                ),
                _KartuLacak(lokasi: l),
              ],
            ),
    );
  }

  Marker _penandaBentor(LatLng titik, {required bool redup}) => Marker(
        point: titik,
        width: 46,
        height: 46,
        child: Container(
          decoration: BoxDecoration(
            color: redup ? TemaAplikasi.redup : TemaAplikasi.hijauPekat,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3))],
          ),
          child: const Icon(Icons.two_wheeler, color: TemaAplikasi.limau, size: 22),
        ),
      );
}

class _KartuLacak extends StatelessWidget {
  const _KartuLacak({required this.lokasi});

  final LokasiBentor lokasi;

  @override
  Widget build(BuildContext context) {
    final l = lokasi;
    final (judul, keterangan, ikon, warna) = switch (l) {
      _ when l.status != 'menuju' => (
          'Bentor belum menuju',
          'Posisi bentor tampil setelah ia menekan "Menuju lokasi".',
          Icons.schedule,
          TemaAplikasi.redup,
        ),
      _ when l.sampaiAt != null => (
          'Bentor sudah sampai',
          'Tiba di lokasi jemput pukul ${DateFormat('HH.mm').format(l.sampaiAt!)}. Bentor menunggu sampah diserahkan.',
          Icons.where_to_vote,
          TemaAplikasi.hijau,
        ),
      _ when !l.dibagikan => (
          'Menunggu lokasi bentor',
          'Lokasi muncul setelah aplikasi bentor mengirim posisi.',
          Icons.location_searching,
          TemaAplikasi.redup,
        ),
      _ when l.basi => (
          'Lokasi belum diperbarui',
          'Terakhir ${tanggalRingkas(l.diperbarui)}. Sinyal bentor mungkin hilang.',
          Icons.signal_cellular_connected_no_internet_4_bar,
          TemaAplikasi.kuningTua,
        ),
      _ => (
          '${l.bentor ?? 'Bentor'} sedang menuju',
          // Perkiraan tiba dihitung sama seperti di aplikasi bentor
          'Tiba ${perkiraanTiba(const Distance().as(LengthUnit.Meter, l.posisi!, l.tujuan))} · '
              'sekitar ${jarakKm(const Distance().as(LengthUnit.Meter, l.posisi!, l.tujuan) / 1000)} lagi (garis lurus) · '
              'diperbarui ${_sejak(l.diperbarui)}',
          Icons.two_wheeler,
          TemaAplikasi.hijau,
        ),
    };
    return Material(
      color: Colors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Row(
            children: [
              if (l.bentor != null)
                SizedBox.square(
                  dimension: 50,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      FotoProfil(nama: l.bentor, url: l.fotoBentor, ukuran: 48),
                      Positioned(
                        right: -4,
                        bottom: -4,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: warna,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: Icon(ikon, size: 13, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: warna.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
                  child: Icon(ikon, color: warna),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(judul, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(keterangan, style: const TextStyle(fontSize: 12.5, height: 1.35, color: TemaAplikasi.redup)),
                    if (l.platNomor != null)
                      Text('Plat ${l.platNomor}', style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// "12 detik lalu", "3 menit lalu".
  static String _sejak(DateTime? waktu) {
    if (waktu == null) return '-';
    final selisih = DateTime.now().difference(waktu);
    if (selisih.inSeconds < 60) return '${selisih.inSeconds.clamp(0, 59)} detik lalu';
    return '${selisih.inMinutes} menit lalu';
  }
}
