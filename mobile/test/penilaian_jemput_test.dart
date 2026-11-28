import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/api_exception.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/repositories.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/features/jemput/penilaian_jemput.dart';
import 'package:bank_sampah_tubaba/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Future<ApiClient> _api(MockBackend mock, String email) async {
  final storage = MemoryTokenStorage();
  final api = ApiClient(
    baseUrl: 'http://mock/api/v1',
    tokenStorage: storage,
    adapter: mock,
  );
  final login = await api.post(
    '/auth/login',
    data: {'email': email, 'password': 'password'},
  );
  await storage.simpan(login['data']['token'] as String);
  return api;
}

/// Bentor menjalankan tugas pertamanya sampai selesai; kembalikan id penjemputan.
Future<int> _selesaikanTugas(MockBackend mock) async {
  final bentor = BentorRepository(await _api(mock, 'bentor@demo.id'));
  var t = (await bentor.tugas()).items.first;
  if (t.status == 'dijadwalkan') {
    t = await bentor.ubahStatusTugas(t.id, 'menuju');
  }
  if (t.status == 'menuju') t = await bentor.ubahStatusTugas(t.id, 'diambil');
  await bentor.catatSetoranTugas(tugasId: t.id, tipe: 'jual', items: [(6, 1)]);
  return t.id;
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

  test('warga menilai sekali dan nilainya masuk rekap bentor', () async {
    final mock = MockBackend();
    final id = await _selesaikanTugas(mock);
    final warga = WargaRepository(await _api(mock, 'budi@demo.id'));

    final dinilai = await warga.nilaiJemput(id, 4, 'Ramah');
    expect(dinilai.rating, 4);
    expect(dinilai.ulasan, 'Ramah');
    await expectLater(
      warga.nilaiJemput(id, 1, null),
      throwsA(isA<ApiException>()),
    );

    final rekap = await BentorRepository(await _api(mock, 'bentor@demo.id'))
        .rekap();
    expect(rekap.bulanIni.rata2Rating, 4);
    expect(rekap.bulanIni.jumlahRating, 1);
  });

  testWidgets('warga memberi bintang dari kartu status jemput', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final mock = MockBackend();
    await tester.runAsync(() => _selesaikanTugas(mock));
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
              adapter: mock,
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
        matching: find.text('Warga'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'budi@demo.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'password',
    );
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Masuk'));
    await _ketuk(tester, find.text('Jemputan'));

    await _ketuk(tester, find.widgetWithText(TextButton, 'Beri nilai'));
    expect(find.text('Bagaimana penjemputannya?'), findsOneWidget);
    await _ketuk(tester, find.byTooltip('Nilai 4'));
    expect(find.text('Baik'), findsOneWidget);
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Kirim penilaian'));

    expect(find.byType(BintangNilai), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Beri nilai'), findsNothing);
  });
}
