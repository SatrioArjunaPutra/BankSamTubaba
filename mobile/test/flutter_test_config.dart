import 'dart:async';

import 'package:bank_sampah_tubaba/core/gerak.dart';

/// Berlaku untuk semua test: animasi yang berulang terus (radar menunggu tugas
/// bentor) dimatikan agar pumpAndSettle bisa selesai.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  animasiBerulang = false;
  await testMain();
}
