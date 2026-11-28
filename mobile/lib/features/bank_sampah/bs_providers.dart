import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/models/bank_sampah.dart';
import '../../core/models/operasional.dart';
import '../../core/models/transaksi.dart';
import '../../core/models/user.dart';
import '../../core/repositories.dart';
import '../auth/auth_controller.dart';

final dashboardBsProvider = FutureProvider.autoDispose<DashboardBank>(
  (ref) => ref.watch(bankSampahRepositoryProvider).dashboard(),
);

/// Permintaan jemput yang masih diajukan (halaman pertama), termasuk yang gagal
/// dijemput dan perlu dijadwalkan ulang. Beranda menampilkan tiga teratas.
final permintaanBaruBsProvider = FutureProvider.autoDispose<List<Penjemputan>>(
  (ref) async => (await ref.watch(bankSampahRepositoryProvider).penjemputan('diajukan')).items,
);

final hargaBsProvider = FutureProvider.autoDispose<List<Harga>>(
  (ref) => ref.watch(bankSampahRepositoryProvider).harga(),
);

/// Harga bank tempat bentor bertugas; bentor tidak memakai endpoint /bs/harga.
final hargaBankProvider = FutureProvider.autoDispose.family<List<Harga>, int>(
  (ref, bankId) async =>
      (await ref.watch(umumRepositoryProvider).detailBankSampah(bankId)).harga,
);

final armadaBsProvider = FutureProvider.autoDispose<(List<Armada>, List<User>)>(
  (ref) => ref.watch(bankSampahRepositoryProvider).armada(),
);

/// Titik bank sampah milik pengelola, untuk jarak ke rumah warga. Null bila belum ada koordinat.
final titikBankBsProvider = FutureProvider.autoDispose<LatLng?>((ref) async {
  final id = ref.watch(authProvider).value?.bankSampah?.id;
  if (id == null) return null;
  final bank = await ref.watch(umumRepositoryProvider).detailBankSampah(id);
  return bank.lat == null || bank.lng == null ? null : LatLng(bank.lat!, bank.lng!);
});

/// Penarikan yang menunggu persetujuan, per warga: warga_id → jumlah.
final penarikanMenungguBsProvider = FutureProvider.autoDispose<Map<int, double>>((ref) async {
  final h = await ref.watch(bankSampahRepositoryProvider).penarikan('diajukan');
  return {for (final p in h.items) if (p.warga != null) p.warga!.id: p.jumlah};
});

/// Jumlah penjemputan per tab Jemput (dari total halaman), untuk angka di tab.
final jumlahJemputBsProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  final repo = ref.watch(bankSampahRepositoryProvider);
  const status = ['diajukan', 'dijadwalkan,menuju', 'diambil'];
  final hasil = await Future.wait([for (final s in status) repo.penjemputan(s)]);
  return {for (var i = 0; i < status.length; i++) status[i]: hasil[i].total};
});
