import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/daftar_berhalaman.dart';
import '../../core/format.dart';
import '../../core/foto_profil.dart';
import '../../core/komponen_ui.dart';
import '../../core/models/operasional.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import 'bs_providers.dart';
import 'reset_password.dart';

/// Daftar nasabah bank sampah: ringkasan di kepala kain, pencarian, lalu baris ringkas.
/// Label "Minta tarik" hanya muncul pada nasabah yang benar-benar mengajukan penarikan.
class NasabahTab extends ConsumerStatefulWidget {
  const NasabahTab({super.key});
  @override
  ConsumerState<NasabahTab> createState() => _NasabahTabState();
}

class _NasabahTabState extends ConsumerState<NasabahTab> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dashboardBsProvider).value;
    final menunggu = ref.watch(penarikanMenungguBsProvider).value ?? const <int, double>{};
    return Column(
      children: [
        KepalaKain(
          judul: 'Nasabah',
          keterangan: 'Saldo dan riwayat setoran tiap warga',
          bawah: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: _Angka('Total', angka(d?.jumlahNasabah ?? 0))),
                  const SizedBox(width: 8),
                  Expanded(flex: 2, child: _Angka('Saldo nasabah', rupiah(d?.totalSaldoNasabah ?? 0))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Angka('Minta tarik', angka(d?.penarikanDiajukan ?? 0), penting: (d?.penarikanDiajukan ?? 0) > 0),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Cari nama, nomor HP, atau email',
                  prefixIcon: Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: (v) => setState(() => _q = v.trim()),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
        Expanded(
          child: DaftarBerhalaman<WargaNasabah>(
            key: ValueKey(_q),
            muat: (hal) => ref.read(bankSampahRepositoryProvider).cariNasabah(_q.isEmpty ? null : _q, halaman: hal),
            kosong: _q.isEmpty
                ? 'Belum ada nasabah\nWarga menjadi nasabah saat setoran pertamanya dicatat.'
                : 'Tidak ada warga yang cocok\nCoba nama, nomor HP, atau email lain.',
            pemisah: 0,
            itemBuilder: (context, w, segarkan) => _BarisNasabah(
              warga: w,
              mintaTarik: menunggu[w.id],
            ),
          ),
        ),
      ],
    );
  }
}

class _Angka extends StatelessWidget {
  const _Angka(this.label, this.nilai, {this.penting = false});

  final String label;
  final String nilai;
  final bool penting;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: TemaAplikasi.redup)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                nilai,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: penting ? TemaAplikasi.kuningTua : TemaAplikasi.hijauPekat,
                ),
              ),
            ),
          ],
        ),
      );
}

/// Satu nasabah: inisial, nama, kontak, saldo, dan penarikan yang menunggu bila ada.
class _BarisNasabah extends ConsumerWidget {
  const _BarisNasabah({required this.warga, required this.mintaTarik});

  final WargaNasabah warga;
  final double? mintaTarik;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = warga;
    final tarik = mintaTarik;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: w.sudahNasabah ? () => context.push('/bs/nasabah/${w.id}') : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Row(
            children: [
              FotoProfil(nama: w.name, url: w.fotoUrl, ukuran: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(w.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      w.phone ?? w.email ?? 'No. nasabah ${w.id}',
                      style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                    ),
                    if (tarik != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(99),
                          onTap: () async {
                            await context.push('/bs/penarikan');
                            ref.invalidate(penarikanMenungguBsProvider);
                            ref.invalidate(dashboardBsProvider);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'Minta tarik ${rupiah(tarik)}',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: TemaAplikasi.kuningTua),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(rupiah(w.saldo), style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                    w.sudahNasabah ? 'saldo' : 'belum nasabah',
                    style: const TextStyle(fontSize: 11, color: TemaAplikasi.redup),
                  ),
                ],
              ),
              if (w.sudahNasabah)
                PopupMenuButton<String>(
                  tooltip: 'Pilihan untuk ${w.name}',
                  onSelected: (_) => resetPasswordAkun(
                    context,
                    nama: w.name,
                    reset: () => ref.read(bankSampahRepositoryProvider).resetPasswordNasabah(w.id),
                  ),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'reset-password', child: Text('Reset password')),
                  ],
                )
              else
                const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}
