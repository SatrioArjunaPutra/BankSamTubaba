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

Future<void> _masuk(
  WidgetTester tester,
  MockBackend mock,
  String email, {
  String? peran,
}) async {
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
      ],
      child: const AplikasiBankSampah(),
    ),
  );
  await tester.pumpAndSettle();
  if (peran != null) {
    await tester.tap(
      find.descendant(
        of: find.byType(SegmenReferensi<bool>),
        matching: find.text('Bank Sampah'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(peran));
    await tester.pumpAndSettle();
  }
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
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('tab Pesan menggantikan Riwayat; chat tidak lagi di pojok Preloved', (
    tester,
  ) async {
    await _masuk(tester, MockBackend(), 'warga@demo.id');
    expect(find.byTooltip('Riwayat'), findsNothing);

    await tester.tap(find.byTooltip('Preloved'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Chat dan tawaran'), findsNothing);

    // Warga ini belum punya penjemputan berjalan: bagian bentor tidak muncul
    await _ketuk(tester, find.byTooltip('Pesan'));
    expect(find.text('PENJEMPUTAN BERJALAN'), findsNothing);
  });

  testWidgets(
    'pesan bentor muncul di tab Pesan dengan angka belum dibaca, lalu hilang setelah dibuka',
    (tester) async {
      final mock = MockBackend();
      await tester.runAsync(() async {
        final storage = MemoryTokenStorage();
        final api = ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock);
        final login = await api.post('/auth/login', data: {'email': 'bentor@demo.id', 'password': 'password'});
        await storage.simpan(login['data']['token'] as String);
        final tugas = await api.get('/bentor/tugas');
        final id = (tugas['data'] as List).first['id'] as int;
        await api.post('/penjemputan/$id/pesan', data: {'isi': 'Saya sudah di depan'});
      });

      await _masuk(tester, mock, 'budi@demo.id');
      await _ketuk(tester, find.byTooltip('Pesan, 1 belum dibaca'));

      expect(find.text('PENJEMPUTAN BERJALAN'), findsOneWidget);
      expect(find.text('Pak Bentor · BE 4011 DM'), findsOneWidget);
      expect(find.textContaining('Penjemputan sudah dijadwalkan'), findsOneWidget);

      await _ketuk(tester, find.text('Pak Bentor · BE 4011 DM'));
      expect(find.text('Saya sudah di depan'), findsOneWidget);

      Navigator.of(tester.element(find.text('Saya sudah di depan'))).pop();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pesan'), findsOneWidget);
      expect(find.byTooltip('Pesan, 1 belum dibaca'), findsNothing);
    },
  );

  testWidgets(
    'penjemputan terjadwal menawarkan chat bentor dan telepon bank, tanpa nomor bentor',
    (tester) async {
      await _masuk(tester, MockBackend(), 'budi@demo.id');
      await _ketuk(tester, find.text('Jemputan'));

      expect(find.text('Pak Bentor'), findsOneWidget);
      expect(find.byTooltip('Chat bentor'), findsOneWidget);
      expect(find.byTooltip('Telepon bank sampah'), findsOneWidget);
      expect(find.byTooltip('WhatsApp bentor'), findsNothing);
      expect(find.byTooltip('Telepon bentor'), findsNothing);
    },
  );

  testWidgets('penjemputan yang belum dijadwalkan belum punya chat bentor', (
    tester,
  ) async {
    await _masuk(tester, MockBackend(), 'warga@demo.id');
    await _ketuk(tester, find.text('Jemputan'));

    expect(find.text('Diajukan'), findsWidgets);
    expect(find.byTooltip('Chat bentor'), findsNothing);
  });

  testWidgets(
    'warga mengirim balasan cepat dan bentor membacanya lewat pemberitahuan',
    (tester) async {
      final mock = MockBackend();
      await _masuk(tester, mock, 'budi@demo.id');
      await _ketuk(tester, find.text('Jemputan'));
      await _ketuk(tester, find.byTooltip('Chat bentor'));

      expect(find.text('Pak Bentor'), findsOneWidget);
      await _ketuk(
        tester,
        find.widgetWithText(ActionChip, 'Sampah di depan pagar'),
      );
      expect(
        find.text('Sampah di depan pagar'),
        findsNWidgets(2),
        reason: 'gelembung pesan dan balasan cepat',
      );

      await _masuk(tester, mock, 'bentor@demo.id', peran: 'Bentor');
      await _ketuk(tester, find.byTooltip('Pemberitahuan, 2 belum dibaca'));
      await _ketuk(tester, find.text('Pesan dari Budi Warga'));

      expect(find.text('Budi Warga'), findsOneWidget);
      expect(find.text('Sampah di depan pagar'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField),
        'Saya 5 menit lagi sampai',
      );
      await _ketuk(tester, find.byTooltip('Kirim pesan'));
      expect(find.text('Saya 5 menit lagi sampai'), findsOneWidget);
    },
  );
}
