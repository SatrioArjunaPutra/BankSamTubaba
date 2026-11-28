import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/repositories.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/features/warga/warga_shell.dart';
import 'package:bank_sampah_tubaba/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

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

  test(
    'riwayat setoran pengelola tersaring menurut tipe dan tanggal',
    () async {
      final storage = MemoryTokenStorage();
      final api = ApiClient(
        baseUrl: 'http://mock/api/v1',
        tokenStorage: storage,
        adapter: MockBackend(),
      );
      final login = await api.post(
        '/auth/login',
        data: {'email': 'operator@demo.id', 'password': 'password'},
      );
      await storage.simpan(login['data']['token'] as String);
      final repo = BankSampahRepository(api);
      final warga = (await repo.cariNasabah('Siti')).items.first;

      final (baru, _) = await repo.catatSetoran(
        wargaId: warga.id,
        tipe: 'donasi',
        items: [(6, 1)],
      );
      final hariIni = DateTime.now().toIso8601String().substring(0, 10);

      final donasiHariIni = await repo.setoran(
        tipe: 'donasi',
        dari: hariIni,
        sampai: hariIni,
      );
      expect(donasiHariIni.items.map((s) => s.id), contains(baru.id));
      expect(donasiHariIni.items.every((s) => s.tipe == 'donasi'), isTrue);
      expect(
        (await repo.setoran(tipe: 'jual')).items.map((s) => s.id),
        isNot(contains(baru.id)),
      );
      expect(
        (await repo.setoran(dari: '2000-01-01', sampai: '2000-01-31')).items,
        isEmpty,
      );
    },
  );

  testWidgets('pengelola memakai chip saringan di riwayat setoran', (
    tester,
  ) async {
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
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Masuk'));
    await _ketuk(tester, find.byTooltip('Kelola'));
    await _ketuk(tester, find.text('Riwayat setoran'));

    expect(find.widgetWithText(ChoiceChip, 'Hari ini'), findsOneWidget);
    await _ketuk(tester, find.widgetWithText(ChoiceChip, 'Jual'));
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Jual'))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widgetList<KartuSetoran>(find.byType(KartuSetoran))
          .every((k) => k.setoran.tipe == 'jual'),
      isTrue,
    );

    // Tipe dan periode digabung
    await _ketuk(tester, find.widgetWithText(ChoiceChip, 'Donasi'));
    await _ketuk(tester, find.widgetWithText(ChoiceChip, 'Hari ini'));
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Hari ini'))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widgetList<KartuSetoran>(find.byType(KartuSetoran))
          .every((k) => k.setoran.tipe == 'donasi'),
      isTrue,
    );
    expect(find.widgetWithText(ChoiceChip, 'Semua waktu'), findsOneWidget);
  });
}
