import 'dart:io';

import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/repositories.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void _layar(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<ApiClient> _api(MockBackend mock, String email) async {
  final storage = MemoryTokenStorage();
  final api = ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock);
  final login = await api.post('/auth/login', data: {'email': email, 'password': 'password'});
  await storage.simpan(login['data']['token'] as String);
  return api;
}

/// Buka aplikasi dan masuk; [peran] "Warga", "Pengelola", atau "Bentor".
Future<void> _masuk(WidgetTester tester, MockBackend mock, String email, String peran) async {
  final storage = MemoryTokenStorage();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        apiClientProvider.overrideWith((ref) => ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock)),
      ],
      child: const AplikasiBankSampah(),
    ),
  );
  await tester.pumpAndSettle();
  if (peran != 'Warga') {
    await tester.tap(find.descendant(of: find.byType(SegmenReferensi<bool>), matching: find.text('Bank Sampah')));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text(peran));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
  await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'password');
  await tester.ensureVisible(find.widgetWithText(FilledButton, 'Masuk'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
  await tester.pumpAndSettle();
}

Future<void> _ketuk(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    final loader = FontLoader('Plus Jakarta Sans')
      ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/PlusJakartaSans.ttf').readAsBytesSync())));
    await loader.load();
  });

  testWidgets('tarik saldo hanya menawarkan nominal yang cukup dan menolak jumlah melebihi saldo', (tester) async {
    _layar(tester);
    await _masuk(tester, MockBackend(), 'warga@demo.id', 'Warga');
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Tarik saldo'));

    // Dua bank bersaldo: belum ada yang dipilih, sisa saldo belum ditampilkan
    expect(find.text('Pilih bank sampah dulu untuk melihat sisa saldo.'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);

    // Bank dengan saldo Rp 12.500: hanya Rp 10.000 dan Semua saldo
    await _ketuk(tester, find.text('Rp 12.500').first);
    expect(find.widgetWithText(ChoiceChip, 'Rp 10.000'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Rp 25.000'), findsNothing);
    await _ketuk(tester, find.widgetWithText(ChoiceChip, 'Semua saldo'));
    expect(find.widgetWithText(TextField, '12.500'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('jumlah-tarik')), '20000');
    await tester.pump();
    expect(find.widgetWithText(TextField, '20.000'), findsOneWidget);
    expect(find.text('Melebihi saldomu di bank ini (Rp 12.500)'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Ajukan')).onPressed, isNull);
  });

  testWidgets('riwayat setoran pengelola menampilkan ringkasan sesuai saringan', (tester) async {
    _layar(tester);
    await _masuk(tester, MockBackend(), 'operator@demo.id', 'Pengelola');
    await _ketuk(tester, find.descendant(of: find.byType(NavigasiPill), matching: find.text('Kelola')));
    await _ketuk(tester, find.text('Riwayat setoran'));

    expect(find.text('RINGKASAN · SEMUA WAKTU'), findsOneWidget);
    expect(find.text('Setoran'), findsOneWidget);
    await _ketuk(tester, find.widgetWithText(ChoiceChip, 'Donasi'));
    expect(find.text('RINGKASAN · SEMUA WAKTU · DONASI'), findsOneWidget);
  });

  testWidgets('warga membuka pusat bantuan dan tentang aplikasi dari profil', (tester) async {
    _layar(tester);
    await _masuk(tester, MockBackend(), 'warga@demo.id', 'Warga');
    await _ketuk(tester, find.descendant(of: find.byType(NavigasiPill), matching: find.text('Profil')));

    await _ketuk(tester, find.text('Pusat bantuan'));
    expect(find.text('Ada yang bisa dibantu?'), findsOneWidget);
    await _ketuk(tester, find.text('Bagaimana cara menarik saldo?'));
    expect(find.textContaining('Saldo baru dipotong saat disetujui'), findsOneWidget);
    await _ketuk(tester, find.byType(BackButton));

    await _ketuk(tester, find.text('Tentang aplikasi'));
    expect(find.text('Versi 1.0.0'), findsOneWidget);
    expect(find.text('Dinas Lingkungan Hidup Kabupaten Tulang Bawang Barat'), findsOneWidget);
  });

  testWidgets('daftar pesan warga menampilkan pesan terakhir dari bentor', (tester) async {
    _layar(tester);
    final mock = MockBackend();
    await tester.runAsync(() async {
      final api = await _api(mock, 'bentor@demo.id');
      // Penjemputan terjadwal milik budi@demo.id (id 2) yang ditugaskan ke bentor ini
      final tugas = (await BentorRepository(api).tugas()).items.firstWhere((t) => t.warga?.id == 2);
      await UmumRepository(api).kirimPesanJemput(tugas.id, 'Saya sudah di depan pagar');
    });

    await _masuk(tester, mock, 'budi@demo.id', 'Warga');
    await _ketuk(tester, find.descendant(of: find.byType(NavigasiPill), matching: find.text('Pesan')));

    expect(find.textContaining('Saya sudah di depan pagar'), findsOneWidget);
    expect(find.text('PRELOVED'), findsOneWidget);
  });

  testWidgets('lencana yang belum dimulai tidak tampil penuh', (tester) async {
    _layar(tester);
    await _masuk(tester, MockBackend(), 'budi@demo.id', 'Warga');
    await _ketuk(tester, find.descendant(of: find.byType(NavigasiPill), matching: find.text('Profil')));
    await _ketuk(tester, find.text('Pencapaianku'));

    final bilah = tester.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).toList();
    expect(bilah, isNotEmpty);
    // Belum ada setoran: semua bilah kosong, dengan jalur abu-abu yang berbeda dari isinya
    expect(bilah.every((b) => b.value == 0), isTrue);
    expect(bilah.first.backgroundColor, isNot(bilah.first.color));
    expect(find.text('0%'), findsWidgets);
  });

  testWidgets('detail bank sampah menawarkan WhatsApp, telepon, rute, dan minta jemput', (tester) async {
    _layar(tester);
    await _masuk(tester, MockBackend(), 'budi@demo.id', 'Warga');
    await _ketuk(tester, find.descendant(of: find.byType(NavigasiPill), matching: find.text('Profil')));
    await _ketuk(tester, find.text('Bank Sampah Demo Panaragan').first);

    for (final label in ['WhatsApp', 'Telepon', 'Rute']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Harga sampah per kg'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Minta jemput ke bank sampah ini'), findsOneWidget);
  });
}
