import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/komponen_ui.dart' show corakTapis;
import '../../core/models/pencapaian.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

final _pencapaianProvider = FutureProvider.autoDispose<Pencapaian>(
  (ref) => ref.watch(wargaRepositoryProvider).pencapaian(),
);

/// Total sampah yang sudah disetor warga di semua bank sampah, dan lencananya.
class PencapaianPage extends ConsumerWidget {
  const PencapaianPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(_pencapaianProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pencapaianku')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(pesanDari(e), textAlign: TextAlign.center),
                TextButton(onPressed: () => ref.invalidate(_pencapaianProvider), child: const Text('Coba lagi')),
              ],
            ),
          ),
        ),
        data: (p) => RefreshIndicator(
          onRefresh: () => ref.refresh(_pencapaianProvider.future),
          child: ListView(
            padding: paddingAman(context),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: TemaAplikasi.hijauPekat,
                  image: corakTapis,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Sampah yang sudah kamu setor', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 4),
                    Text(kg(p.totalKg), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                    Text('Bulan ini ${kg(p.kgBulanIni)}', style: const TextStyle(color: Colors.white, fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _Angka(label: 'Kali setor', nilai: angka(p.jumlahSetor))),
                  const SizedBox(width: 8),
                  Expanded(child: _Angka(label: 'Donasi', nilai: kg(p.kgDonasi))),
                  const SizedBox(width: 8),
                  Expanded(child: _Angka(label: 'Dijemput', nilai: angka(p.jemputSelesai))),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Lencana · ${p.jumlahTercapai} dari ${p.lencana.length}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final l in p.lencana) _KartuLencana(lencana: l),
            ],
          ),
        ),
      ),
    );
  }
}

class _Angka extends StatelessWidget {
  const _Angka({required this.label, required this.nilai});

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: TemaAplikasi.hijauLembut,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            FittedBox(child: Text(nilai, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat))),
            Text(label, style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup)),
          ],
        ),
      );
}

/// Ilustrasi 3D tiap lencana; jenis yang tidak dikenal memakai ikon setor.
String _gambarLencana(String kode) => switch (kode) {
      final k when k.startsWith('kg_') => 'dompet',
      final k when k.startsWith('donasi') => 'donasi',
      final k when k.startsWith('jemput') => 'jemput',
      _ => 'setor',
    };

/// Matriks abu-abu untuk lencana yang belum terbuka.
const _abuAbu = ColorFilter.matrix([
  .33, .33, .33, 0, 0, //
  .33, .33, .33, 0, 0,
  .33, .33, .33, 0, 0,
  0, 0, 0, 1, 0,
]);

class _KartuLencana extends StatelessWidget {
  const _KartuLencana({required this.lencana});

  final Lencana lencana;

  @override
  Widget build(BuildContext context) {
    final l = lencana;
    final persen = (l.progres.clamp(0, 1) * 100).round();
    final ilustrasi = Image.asset('assets/illustrations/ikon/${_gambarLencana(l.kode)}.png', width: 40, height: 40, excludeFromSemantics: true);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: l.tercapai ? TemaAplikasi.hijauPucat : TemaAplikasi.garis, width: l.tercapai ? 1.5 : 1),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: l.tercapai ? const Color(0xFFF2FAE1) : TemaAplikasi.latar,
              borderRadius: BorderRadius.circular(16),
            ),
            child: l.tercapai ? ilustrasi : Opacity(opacity: .55, child: ColorFiltered(colorFilter: _abuAbu, child: ilustrasi)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(l.judul, style: TextStyle(fontWeight: FontWeight.w800, color: l.tercapai ? TemaAplikasi.teks : TemaAplikasi.redup)),
                    ),
                    if (l.tercapai)
                      const Icon(Icons.verified_rounded, color: TemaAplikasi.hijau, size: 20)
                    else
                      Text('$persen%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: TemaAplikasi.redup)),
                  ],
                ),
                Text(l.keterangan, style: const TextStyle(fontSize: 12.5, color: TemaAplikasi.redup)),
                if (!l.tercapai) ...[
                  const SizedBox(height: 8),
                  // Jalur abu-abu, isi hijau: kemajuan 0 terlihat kosong, bukan penuh
                  LinearProgressIndicator(
                    value: l.progres.clamp(0, 1).toDouble(),
                    minHeight: 6,
                    color: TemaAplikasi.hijau,
                    backgroundColor: TemaAplikasi.garis,
                    borderRadius: BorderRadius.circular(6),
                    semanticsLabel: 'Kemajuan ${l.judul}',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
