import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Geser tombol [GeserKonfirmasi] sampai ujung, lalu beri waktu jawaban backend palsu.
Future<void> geserKonfirmasi(WidgetTester tester) async {
  final pegangan = find.descendant(
    of: find.byType(GeserKonfirmasi),
    matching: find.byKey(const ValueKey('pegangan-geser')),
  );
  await tester.ensureVisible(pegangan);
  await tester.pumpAndSettle();
  await tester.drag(pegangan, const Offset(800, 0));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pumpAndSettle();
}

/// Ketuk tombol di panel tugas bentor walau masih di luar layar (mis. terdorong
/// banner GPS): cari termasuk yang di luar layar, gulir ke layar, lalu ketuk.
Future<void> ketukDiPanel(WidgetTester tester, Finder Function({bool skipOffstage}) cari) async {
  await tester.ensureVisible(cari(skipOffstage: false));
  await tester.pumpAndSettle();
  await tester.tap(cari(skipOffstage: true));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pumpAndSettle();
}

/// Tombol utama "Mulai jemput" di kartu tugas beranda bentor.
Finder tombolMulaiJemput({bool skipOffstage = true}) =>
    find.widgetWithText(FilledButton, 'Mulai jemput', skipOffstage: skipOffstage);
