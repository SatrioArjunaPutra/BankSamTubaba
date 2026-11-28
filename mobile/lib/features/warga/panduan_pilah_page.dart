import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/bank_sampah.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

final _jenisPanduanProvider = FutureProvider.autoDispose<List<JenisSampah>>(
  (ref) => ref.watch(umumRepositoryProvider).jenisSampah(),
);

/// Panduan pilah per jenis sampah dari DLH, agar sampah tidak ditolak saat ditimbang.
class PanduanPilahPage extends ConsumerWidget {
  const PanduanPilahPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jenis = ref.watch(_jenisPanduanProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Panduan pilah sampah')),
      body: jenis.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(pesanDari(e), textAlign: TextAlign.center),
                TextButton(onPressed: () => ref.invalidate(_jenisPanduanProvider), child: const Text('Coba lagi')),
              ],
            ),
          ),
        ),
        data: (daftar) => ListView(
          padding: paddingAman(context),
          children: [
            const Text(
              'Sampah yang bersih dan terpilah dihargai lebih baik dan tidak ditolak petugas.',
              style: TextStyle(fontSize: 13, color: TemaAplikasi.redup),
            ),
            const SizedBox(height: 12),
            for (final j in daftar)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ExpansionTile(
                  shape: const Border(),
                  leading: const Icon(Icons.recycling, color: TemaAplikasi.hijau),
                  title: Text(j.nama, style: const TextStyle(fontWeight: FontWeight.w800)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      j.panduan ?? 'Belum ada panduan khusus. Pastikan sampah bersih, kering, dan terpisah dari jenis lain.',
                      style: TextStyle(height: 1.4, color: j.panduan == null ? TemaAplikasi.redup : null),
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
