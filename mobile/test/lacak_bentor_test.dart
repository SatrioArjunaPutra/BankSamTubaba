import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/peta.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/main.dart';

import 'dart:io';
import 'bantu_geser.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';

const _posisiPalsu = LatLng(-4.486, 105.066);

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
        // GPS palsu: bentor seolah bergerak ke satu titik
        aliranPosisiProvider.overrideWithValue(
          () => Stream.value(_posisiPalsu),
        ),
        lokasiSaatIniProvider.overrideWithValue(
          () async => const HasilLokasi.dapat(_posisiPalsu),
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
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pumpAndSettle();
}

/// Klien API terpisah di luar jam palsu test.
Future<ApiClient> _klien(
  WidgetTester tester,
  MockBackend mock,
  String email,
) async {
  return (await tester.runAsync(() async {
    final api = ApiClient(
      baseUrl: 'http://mock/api/v1',
      tokenStorage: MemoryTokenStorage(),
      adapter: mock,
    );
    final body = await api.post(
      '/auth/login',
      data: {'email': email, 'password': 'password'},
    );
    await api.tokenStorage.simpan('${(body['data'] as Map)['token']}');
    return api;
  }))!;
}

/// Penjemputan terjadwal milik Budi di mock, untuk armada Pak Bentor.
Future<int> _idJemputBudi(WidgetTester tester, ApiClient bentor) async {
  final body = (await tester.runAsync(() => bentor.get('/bentor/tugas')))!;
  return ((body['data'] as List).first as Map)['id'] as int;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    TestWidgetsFlutterBinding.ensureInitialized();
    // Cache ubin peta butuh folder aplikasi; di test pakai folder sementara
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  testWidgets('bentor yang menuju membagikan lokasinya', (tester) async {
    final mock = MockBackend();
    await _masuk(tester, mock, 'bentor@demo.id', peran: 'Bentor');

    await ketukDiPanel(tester, tombolMulaiJemput);
    // Ketukan biasa tidak mengubah status; harus digeser seperti di aplikasi driver
    await _ketuk(tester, find.text('Geser untuk mulai menuju'));
    expect(find.textContaining('Lokasimu sedang dibagikan'), findsNothing);
    await geserKonfirmasi(tester);

    expect(find.textContaining('Lokasimu sedang dibagikan'), findsOneWidget);
    // Langkah berikutnya menandai sudah sampai, baru kemudian mengambil sampah
    expect(find.text('LANGKAH 3 DARI 5'), findsOneWidget);
    expect(find.text('Geser jika sudah sampai'), findsOneWidget);
    expect(find.text('Geser jika sampah sudah diambil'), findsNothing);

    // Beri waktu pengiriman posisi pertama (backend palsu menjawab setelah 250 ms)
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    final budi = await _klien(tester, mock, 'budi@demo.id');
    final bentor = await _klien(tester, mock, 'bentor@demo.id');
    final id = await _idJemputBudi(tester, bentor);
    final lokasi = (await tester.runAsync(
      () => budi.get('/penjemputan/$id/lokasi-bentor'),
    ))!;
    expect((lokasi['data'] as Map)['dibagikan'], isTrue);
    expect((lokasi['data'] as Map)['lat'], _posisiPalsu.latitude);

    // Kembali ke beranda: berbagi lokasi tetap berjalan selama masih menuju
    Navigator.of(tester.element(find.text('Geser jika sudah sampai'))).pop();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.drag(find.text('Lanjut jemput'), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('Lokasimu sedang dibagikan ke warga yang kamu tuju.'), findsOneWidget);
    expect(find.text('Sedang berjalan'), findsOneWidget);
  });

  testWidgets('bentor menandai sudah sampai: warga dikabari dan melihatnya di pelacak', (tester) async {
    final mock = MockBackend();
    await _masuk(tester, mock, 'bentor@demo.id', peran: 'Bentor');
    await ketukDiPanel(tester, tombolMulaiJemput);
    await geserKonfirmasi(tester);
    // Tunggu pesan "Selamat jalan!" hilang agar tidak menutupi tombol geser
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await geserKonfirmasi(tester);
    expect(find.text('Warga sudah dikabari kamu sampai.'), findsOneWidget);
    expect(find.text('Menunggu warga'), findsOneWidget);
    expect(find.text('Geser jika sampah sudah diambil'), findsOneWidget);

    final budi = await _klien(tester, mock, 'budi@demo.id');
    final bentor = await _klien(tester, mock, 'bentor@demo.id');
    final id = await _idJemputBudi(tester, bentor);
    final kabar = (await tester.runAsync(() => budi.get('/pemberitahuan')))!;
    expect((kabar['data'] as List).map((p) => (p as Map)['judul']), contains('Bentor sudah sampai'));
    final lacak = (await tester.runAsync(() => budi.get('/penjemputan/$id/lokasi-bentor')))!;
    expect((lacak['data'] as Map)['sampai_at'], isNotNull);
  });

  testWidgets('warga melacak bentor yang sedang menuju', (tester) async {
    final mock = MockBackend();
    final bentor = await _klien(tester, mock, 'bentor@demo.id');
    final id = await _idJemputBudi(tester, bentor);
    await tester.runAsync(() async {
      await bentor.patch(
        '/bentor/tugas/$id/status',
        data: {'status': 'menuju'},
      );
      await bentor.post(
        '/bentor/lokasi',
        data: {'lat': _posisiPalsu.latitude, 'lng': _posisiPalsu.longitude},
      );
    });

    await _masuk(tester, mock, 'budi@demo.id');
    await _ketuk(tester, find.text('Jemputan'));
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Lacak bentor'));

    expect(find.text('Pak Bentor sedang menuju'), findsOneWidget);
    expect(find.textContaining('lagi (garis lurus)'), findsOneWidget);
    expect(find.textContaining('Plat '), findsOneWidget);
  });

  testWidgets('warga yang bentornya belum menuju belum bisa melacak', (
    tester,
  ) async {
    await _masuk(tester, MockBackend(), 'budi@demo.id');
    await _ketuk(tester, find.text('Jemputan'));

    expect(find.byTooltip('Chat bentor'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Lacak bentor'), findsNothing);
  });
}
