import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Future<void> _masukPengelola(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final storage = MemoryTokenStorage();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        apiClientProvider.overrideWith(
          (ref) => ApiClient(
            baseUrl: 'http://mock/api/v1',
            tokenStorage: storage,
            adapter: MockBackend(),
          ),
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
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Email'),
    'operator@demo.id',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Password'),
    'password',
  );
  await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
  await tester.pumpAndSettle();
}

/// Ketuk lalu beri waktu untuk jawaban backend palsu (250 ms per permintaan).
Future<void> _ketuk(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('mengetuk nasabah membuka buku tabungannya', (tester) async {
    await _masukPengelola(tester);
    await _ketuk(tester, find.byTooltip('Nasabah'));
    await _ketuk(tester, find.text('Siti Warga'));

    expect(find.text('Buku tabungan'), findsOneWidget);
    expect(find.text('Saldo di bank ini'), findsOneWidget);
    expect(find.text('Mutasi terakhir'), findsOneWidget);
    expect(find.textContaining('Setoran '), findsWidgets);
    expect(find.widgetWithText(TextButton, 'Reset password'), findsOneWidget);
  });

  testWidgets('pengelola mengisi jam buka dan nomor HP publik bank', (
    tester,
  ) async {
    await _masukPengelola(tester);
    await _ketuk(tester, find.byTooltip('Kelola'));
    await _ketuk(tester, find.text('Profil bank sampah'));

    await tester.enterText(
      find.widgetWithText(TextField, 'Jam buka'),
      'Senin–Sabtu 08.00–15.00',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nomor HP publik'),
      '12345',
    );
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
    expect(find.text('Profil bank sampah diperbarui.'), findsOneWidget);
  });
}
