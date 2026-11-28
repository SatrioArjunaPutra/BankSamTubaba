import 'dart:io';

import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/peta.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bantu_geser.dart';
import 'package:intl/date_symbol_data_local.dart';

Future<void> _masuk(
  WidgetTester tester,
  MockBackend mock,
  String email,
  String peran,
) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final storage = MemoryTokenStorage();
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        apiClientProvider.overrideWith(
          (ref) => ApiClient(
            baseUrl: 'http://mock/api/v1',
            tokenStorage: storage,
            adapter: mock,
          ),
        ),
        // GPS tidak tersedia di test: berbagi lokasi cukup dilewati
        lokasiSaatIniProvider.overrideWithValue(
          () async => const HasilLokasi.gagal(MasalahLokasi.izinDitolak),
        ),
      ],
      child: const AplikasiBankSampah(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(SegmenReferensi<bool>),
      matching: find.text('Bank Sampah'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(peran));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Password'),
    'password',
  );
  final masuk = find.widgetWithText(FilledButton, 'Masuk');
  await tester.ensureVisible(masuk);
  await tester.tap(masuk);
  await tester.pumpAndSettle();
}

/// Ketuk lalu beri waktu untuk jawaban backend palsu (250 ms per permintaan).
Future<void> _ketuk(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  testWidgets(
    'bentor melaporkan kendala dan pengelola melihatnya untuk dijadwalkan ulang',
    (tester) async {
      final mock = MockBackend();
      await _masuk(tester, mock, 'bentor@demo.id', 'Bentor');
      await ketukDiPanel(tester, tombolMulaiJemput);
      await _ketuk(tester, find.text('Tidak bisa menjemput? Lapor kendala'));

      expect(find.text('Lapor kendala'), findsOneWidget);
      await _ketuk(tester, find.text('Warga tidak ada di tempat'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Catatan (opsional)'),
        'Rumah dikunci',
      );
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Kirim laporan'));
      expect(find.text('Kirim laporan'), findsNothing);
      // Tugas kembali ke bank sampah: beranda kembali menunggu tugas
      expect(find.text('Menunggu tugas…'), findsOneWidget);

      await _masuk(tester, mock, 'operator@demo.id', 'Pengelola');
      await _ketuk(tester, find.byTooltip(RegExp(r'^Jemput')));
      expect(
        find.text(
          'Gagal dijemput: Warga tidak ada di tempat (Rumah dikunci). Jadwalkan ulang.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'pengelola bisa menjadwalkan ulang atau membatalkan yang sudah dijadwalkan',
    (tester) async {
      await _masuk(tester, MockBackend(), 'operator@demo.id', 'Pengelola');
      await _ketuk(tester, find.byTooltip(RegExp(r'^Jemput')));
      await _ketuk(tester, find.text('Dijadwalkan'));

      expect(find.widgetWithText(FilledButton, 'Jadwal ulang'), findsOneWidget);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Jadwal ulang'));
      expect(find.text('Jadwal ulang atau ganti bentor'), findsOneWidget);
      // Lembar penugasan kini memuat kartu calon bentor, jadi ditutup lewat navigator
      Navigator.of(tester.element(find.text('Jadwal ulang atau ganti bentor'))).pop();
      await tester.pumpAndSettle();

      await _ketuk(tester, find.widgetWithText(TextButton, 'Batalkan'));
      expect(find.text('Batalkan penjemputan'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Alasan'),
        'Armada rusak',
      );
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Batalkan'));
      expect(find.textContaining('Penjemputan dibatalkan'), findsOneWidget);
    },
  );
}
