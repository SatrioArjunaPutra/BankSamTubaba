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
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';

const _posisiBentor = LatLng(-4.486, 105.066);

/// Masuk lewat UI. [posisi] menggantikan GPS (aliran posisi dibuat kosong di test).
Future<void> _masuk(WidgetTester tester, MockBackend mock, String email, String peran, {LatLng? posisi}) async {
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
          (ref) => ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock),
        ),
        lokasiSaatIniProvider.overrideWithValue(
          () async => posisi == null ? const HasilLokasi.gagal(MasalahLokasi.izinDitolak) : HasilLokasi.dapat(posisi),
        ),
        aliranPosisiProvider.overrideWithValue(() => const Stream<LatLng>.empty()),
      ],
      child: const AplikasiBankSampah(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(SegmenReferensi<bool>), matching: find.text('Bank Sampah')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(peran));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
  await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'password');
  final masuk = find.widgetWithText(FilledButton, 'Masuk');
  await tester.ensureVisible(masuk);
  await tester.tap(masuk);
  await tester.pumpAndSettle();
}

Future<void> _tunggu(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pumpAndSettle();
}

/// Ketuk lalu beri waktu untuk jawaban backend palsu.
Future<void> _ketuk(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await _tunggu(tester);
}

/// Jalankan [aksi] lewat API sebagai [email] di backend palsu yang sama, di luar jam palsu test.
Future<T?> _sebagai<T>(WidgetTester tester, MockBackend mock, String email, Future<T> Function(ApiClient api) aksi) =>
    tester.runAsync(() async {
      final storage = MemoryTokenStorage();
      final api = ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock);
      final login = await api.post('/auth/login', data: {'email': email, 'password': 'password'});
      await storage.simpan(login['data']['token'] as String);
      return aksi(api);
    });

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    // Cache ubin peta meminta folder cache; di test diarahkan ke folder sementara
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
  });

  testWidgets('penugasan pintar menyarankan bentor lalu menawarkan kabar lewat WhatsApp', (tester) async {
    final mock = MockBackend();
    // Bentor online membagikan posisinya, jadi jaraknya ke rumah warga terlihat
    await _sebagai(tester, mock, 'bentor@demo.id', (api) => api.post('/bentor/lokasi', data: {'lat': -4.486, 'lng': 105.066}));
    await _masuk(tester, mock, 'operator@demo.id', 'Pengelola');
    await _ketuk(tester, find.byTooltip(RegExp(r'^Jemput')));
    expect(find.textContaining('Menunggu'), findsWidgets, reason: 'penghitung waktu tunggu di kartu permintaan');

    await _ketuk(tester, find.widgetWithText(FilledButton, 'Jadwalkan').first);
    expect(find.text('Jadwalkan penjemputan'), findsOneWidget);
    expect(find.text('Disarankan'), findsOneWidget);
    expect(find.textContaining('tugas berjalan'), findsWidgets);
    expect(find.textContaining(' km'), findsWidgets, reason: 'jarak dari posisi bentor ke rumah warga');

    await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan jadwal'));
    expect(find.text('Tugas terkirim ke Pak Bentor'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Kabari lewat WhatsApp'), findsOneWidget);
    await _ketuk(tester, find.widgetWithText(TextButton, 'Selesai'));
    expect(find.text('Tugas terkirim ke Pak Bentor'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('permintaan jemput baru tampil layar penuh dan bisa langsung ditugaskan', (tester) async {
    final mock = MockBackend();
    await _masuk(tester, mock, 'operator@demo.id', 'Pengelola');
    expect(find.text('Permintaan jemput baru!'), findsNothing);

    // Warga mengajukan permintaan saat pengelola sedang membuka aplikasi
    await _sebagai(
      tester,
      mock,
      'warga@demo.id',
      (api) => api.post('/warga/penjemputan', data: {
        'bank_sampah_id': 1,
        'alamat': 'Jl. Kenanga 7, Panaragan',
        'lat': -4.49,
        'lng': 105.07,
        'perkiraan_kg': 6,
      }),
    );
    // Aplikasi pengelola memeriksa tiap 20 detik
    await tester.pump(const Duration(seconds: 21));
    await _tunggu(tester);

    expect(find.text('Permintaan jemput baru!'), findsOneWidget);
    expect(find.text('Jl. Kenanga 7, Panaragan'), findsOneWidget);
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Tugaskan bentor'));
    expect(find.text('Jadwalkan penjemputan'), findsOneWidget);
    expect(find.text('Disarankan'), findsOneWidget);
  });

  testWidgets('peta armada dan kinerja bentor terbuka dari tab Kelola', (tester) async {
    final mock = MockBackend();
    await _masuk(tester, mock, 'operator@demo.id', 'Pengelola');
    await _ketuk(tester, find.byTooltip('Kelola'));

    await _ketuk(tester, find.text('Peta armada'));
    expect(find.textContaining('siaga'), findsWidgets);
    expect(find.textContaining('permintaan'), findsWidgets);
    expect(find.widgetWithText(FilledButton, 'Tugaskan'), findsWidgets);
    await _ketuk(tester, find.byType(BackButton));

    await _ketuk(tester, find.text('Kinerja bentor'));
    expect(find.text('Pak Bentor'), findsOneWidget);
    expect(find.text('Tepat waktu'), findsWidgets);
    expect(find.text('Jemput selesai'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bentor yang online membagikan posisinya ke bank sampah, istirahat menghapusnya', (tester) async {
    final mock = MockBackend();
    await _masuk(tester, mock, 'bentor@demo.id', 'Bentor', posisi: _posisiBentor);
    await _tunggu(tester);

    Future<Map?> lokasi() async {
      final data = await _sebagai(tester, mock, 'operator@demo.id', (api) async => (await api.get('/bs/armada'))['data'] as Map);
      return ((data!['armada'] as List).first as Map)['lokasi'] as Map?;
    }

    expect((await lokasi())?['lat'], _posisiBentor.latitude);

    await _ketuk(tester, find.widgetWithText(OutlinedButton, 'Istirahat'));
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Istirahat'));
    expect(await lokasi(), isNull);
  });
}
