import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/daftar_berhalaman.dart';
import '../../core/format.dart';
import '../../core/komponen_ui.dart' show kainTubaba;
import '../../core/models/operasional.dart';
import '../../core/models/transaksi.dart';
import '../../core/theme.dart';
import '../../core/repositories.dart';
import '../../core/widgets.dart';
import '../warga/warga_shell.dart' show KartuSetoran;
import 'bs_providers.dart';

/// Rentang waktu saringan riwayat setoran.
enum PeriodeSetoran {
  semua('Semua waktu'),
  hariIni('Hari ini'),
  tujuhHari('7 hari'),
  bulanIni('Bulan ini');

  const PeriodeSetoran(this.label);

  final String label;

  /// Rentang tanggal (yyyy-MM-dd) untuk API; null berarti tanpa batas.
  (String?, String?) rentang(DateTime kini) {
    String t(DateTime d) => d.toIso8601String().substring(0, 10);
    final hari = DateTime(kini.year, kini.month, kini.day);
    return switch (this) {
      PeriodeSetoran.semua => (null, null),
      PeriodeSetoran.hariIni => (t(hari), t(hari)),
      PeriodeSetoran.tujuhHari => (t(hari.subtract(const Duration(days: 6))), t(hari)),
      PeriodeSetoran.bulanIni => (t(DateTime(kini.year, kini.month)), t(hari)),
    };
  }
}

/// Riwayat setoran bank sampah dengan saringan tipe dan periode, serta pembatalan setoran yang salah.
class RiwayatSetoranBsPage extends ConsumerStatefulWidget {
  const RiwayatSetoranBsPage({super.key});

  @override
  ConsumerState<RiwayatSetoranBsPage> createState() => _RiwayatSetoranBsPageState();
}

class _RiwayatSetoranBsPageState extends ConsumerState<RiwayatSetoranBsPage> {
  final _daftar = GlobalKey<DaftarBerhalamanState<Setoran>>();
  String? _tipe;
  PeriodeSetoran _periode = PeriodeSetoran.semua;

  /// Jumlah, berat, dan nilai setoran berlaku sesuai saringan (dari server).
  RingkasSetoran? _ringkasan;

  void _saring({String? tipe, PeriodeSetoran? periode, bool ubahTipe = false}) {
    setState(() {
      if (ubahTipe) _tipe = tipe;
      if (periode != null) _periode = periode;
    });
    _daftar.currentState?.segarkan();
  }

  Future<void> _batalkan(Setoran s, VoidCallback segarkan) async {
    final alasan = await showDialog<String>(context: context, builder: (_) => _DialogBatalSetoran(setoran: s));
    if (alasan == null || !mounted) return;
    final ok = await jalankan(
      context,
      () => ref.read(bankSampahRepositoryProvider).batalkanSetoran(s.id, alasan),
      sukses: 'Setoran dibatalkan. Catat ulang setoran yang benar bila perlu.',
    );
    if (!ok) return;
    segarkan();
    ref.invalidate(dashboardBsProvider);
  }

  Future<void> _catat() async {
    if (await context.push<bool>('/bs/setoran/baru') == true) {
      _daftar.currentState?.segarkan();
      ref.invalidate(dashboardBsProvider);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Riwayat setoran')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _catat,
          icon: const Icon(Icons.add),
          label: const Text('Catat setoran'),
        ),
        body: DaftarBerhalaman<Setoran>(
          key: _daftar,
          muat: (hal) async {
            final (dari, sampai) = _periode.rentang(DateTime.now());
            final hasil = await ref.read(bankSampahRepositoryProvider).setoran(halaman: hal, tipe: _tipe, dari: dari, sampai: sampai);
            final ringkasan = hasil.tambahan['ringkasan'];
            if (hal == 1 && ringkasan is Map && mounted) {
              setState(() => _ringkasan = RingkasSetoran.dariJson(ringkasan.cast()));
            }
            return hasil;
          },
          kosong: _tipe == null && _periode == PeriodeSetoran.semua
              ? 'Belum ada setoran\nSetoran yang kamu catat akan tampil di sini.'
              : 'Tidak ada setoran yang cocok\nCoba ubah tipe atau periodenya.',
          kosongGambar: 'setor',
          adaFab: true,
          pemisah: 0,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SaringSetoran(
                tipe: _tipe,
                periode: _periode,
                onTipe: (t) => _saring(tipe: t, ubahTipe: true),
                onPeriode: (p) => _saring(periode: p),
              ),
              if (_ringkasan != null)
                _KartuRingkasRiwayat(ringkasan: _ringkasan!, judul: '${_periode.label}${_tipe == null ? '' : ' · ${_tipe == 'jual' ? 'jual' : 'donasi'}'}'),
            ],
          ),
          itemBuilder: (_, s, segarkan) => KartuSetoran(
            setoran: s,
            tampilkanWarga: true,
            onBatalkan: () => _batalkan(s, segarkan),
          ),
        ),
      );
}

/// Ringkasan setoran berlaku untuk saringan yang dipilih; setoran batal tidak dihitung.
class _KartuRingkasRiwayat extends StatelessWidget {
  const _KartuRingkasRiwayat({required this.ringkasan, required this.judul});

  final RingkasSetoran ringkasan;
  final String judul;

  @override
  Widget build(BuildContext context) {
    final r = ringkasan;
    Widget angkaRingkas(String label, String nilai, {String? catatan}) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(nilai, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
              ),
              Text(label, style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 11.5)),
              if (catatan != null) Text(catatan, style: const TextStyle(color: TemaAplikasi.limau, fontSize: 10.5, fontWeight: FontWeight.w700)),
            ],
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(4, 4, 4, 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: kainTubaba.copyWith(borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'RINGKASAN · ${judul.toUpperCase()}',
            style: const TextStyle(color: TemaAplikasi.limau, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .7),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              angkaRingkas('Setoran', angka(r.jumlah)),
              angkaRingkas('Berat', kg(r.totalKg), catatan: r.kgDonasi > 0 ? 'donasi ${kg(r.kgDonasi)}' : null),
              angkaRingkas('Nilai', rupiah(r.totalNilai)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Saringan riwayat setoran: tipe dan periode dalam satu baris yang bisa digeser.
class _SaringSetoran extends StatelessWidget {
  const _SaringSetoran({required this.tipe, required this.periode, required this.onTipe, required this.onPeriode});

  final String? tipe;
  final PeriodeSetoran periode;
  final ValueChanged<String?> onTipe;
  final ValueChanged<PeriodeSetoran> onPeriode;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (nilai, label) in const [(null, 'Semua'), ('jual', 'Jual'), ('donasi', 'Donasi')])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(label: Text(label), selected: tipe == nilai, onSelected: (_) => onTipe(nilai)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final p in PeriodeSetoran.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: p == PeriodeSetoran.semua ? null : const Icon(Icons.event_outlined, size: 16),
                        label: Text(p.label),
                        selected: periode == p,
                        onSelected: (_) => onPeriode(p),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _DialogBatalSetoran extends StatefulWidget {
  const _DialogBatalSetoran({required this.setoran});

  final Setoran setoran;

  @override
  State<_DialogBatalSetoran> createState() => _DialogBatalSetoranState();
}

class _DialogBatalSetoranState extends State<_DialogBatalSetoran> {
  final _alasan = TextEditingController();
  String? _galat;

  @override
  void dispose() {
    _alasan.dispose();
    super.dispose();
  }

  void _kirim() {
    final isi = _alasan.text.trim();
    if (isi.length < 3) {
      setState(() => _galat = 'Tulis alasan pembatalan.');
      return;
    }
    Navigator.pop(context, isi);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.setoran;
    return DialogAplikasi(
      judul: 'Batalkan setoran?',
      isi: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.donasi
                ? 'Donasi ${kg(s.totalKg)} dari ${s.namaWarga ?? '-'} dibatalkan. Saldo tidak berubah.'
                : 'Saldo ${s.namaWarga ?? '-'} berkurang ${rupiah(s.totalNilai)}.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _alasan,
            autofocus: true,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: 'Alasan',
              hintText: 'Misalnya salah timbang',
              errorText: _galat,
            ),
          ),
        ],
      ),
      aksi: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kembali')),
        FilledButton(onPressed: _kirim, child: const Text('Batalkan setoran')),
      ],
    );
  }
}
