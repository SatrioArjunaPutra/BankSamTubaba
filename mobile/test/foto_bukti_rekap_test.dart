import 'dart:io';

import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/peta.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/repositories.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bantu_geser.dart';
import 'package:image_picker/image_picker.dart';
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

  test('foto bukti terkirim saat diambil, terlihat pengelola, dan rekap bentor bertambah', () async {
    final mock = MockBackend();
    final bentor = BentorRepository(await _api(mock, 'bentor@demo.id'));
    final pengelola = BankSampahRepository(
      await _api(mock, 'operator@demo.id'),
    );

    final awal = await bentor.rekap();
    var t = (await bentor.tugas()).items.first;
    if (t.status == 'dijadwalkan') {
      t = await bentor.ubahStatusTugas(t.id, 'menuju');
    }
    final foto = XFile.fromData(
      Uint8List.fromList(List.filled(64, 1)),
      name: 'bukti.jpg',
      mimeType: 'image/jpeg',
    );
    t = await bentor.ubahStatusTugas(t.id, 'diambil', fotoBukti: foto);

    expect(t.status, 'diambil');
    expect(t.fotoBuktiUrl, isNotNull);
    final diLihatPengelola = (await pengelola.penjemputan('diambil')).items
        .firstWhere((p) => p.id == t.id);
    expect(diLihatPengelola.fotoBuktiUrl, t.fotoBuktiUrl);

    await bentor.catatSetoranTugas(
      tugasId: t.id,
      tipe: 'jual',
      items: [(6, 2.5)],
    );
    final akhir = await bentor.rekap();
    expect(akhir.hariIni.jemputSelesai, awal.hariIni.jemputSelesai + 1);
    expect(akhir.hariIni.totalKg, closeTo(awal.hariIni.totalKg + 2.5, 0.001));
    expect(akhir.bulanIni.jemputSelesai, awal.bulanIni.jemputSelesai + 1);
  });

  testWidgets(
    'bentor mengonfirmasi sampah diambil lewat lembar foto bukti yang tidak wajib',
    (tester) async {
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
      await tester.tap(find.text('Bentor'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'bentor@demo.id',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'password',
      );
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Masuk'));

      expect(find.text('Jemput hari ini'), findsOneWidget);
      expect(find.text('Sampah hari ini'), findsOneWidget);

      await ketukDiPanel(tester, tombolMulaiJemput);
      await geserKonfirmasi(tester);
      // Tunggu SnackBar "Selamat jalan!" hilang agar tidak menutupi tombol
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      // Tandai sudah sampai dulu, lalu sampah diambil
      expect(find.text('Geser jika sudah sampai'), findsOneWidget);
      await geserKonfirmasi(tester);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Geser jika sampah sudah diambil'), findsOneWidget);
      await geserKonfirmasi(tester);

      expect(find.text('Sampah sudah diambil?'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Foto bukti'), findsOneWidget);
      // Halaman timbang terbuka otomatis sesudahnya, jadi tidak menunggu settle
      await tester.tap(find.widgetWithText(FilledButton, 'Ya, tanpa foto'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }

      expect(find.text('Sampah sudah diambil?'), findsNothing);
      expect(
        find.text('Tercatat diambil. Lanjut timbang sampahnya.'),
        findsOneWidget,
      );
    },
  );
}
