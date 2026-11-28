import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/models/transaksi.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/repositories.dart';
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
  await tester.tap(find.byTooltip('Kelola'));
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
  _ujiSaldoPenarikan();

  testWidgets('pengelola melihat stok gudang per jenis sampah', (tester) async {
    await _masukPengelola(tester);
    await _ketuk(tester, find.text('Stok gudang'));

    expect(find.text('Total stok di gudang'), findsOneWidget);
    expect(find.text('Plastik'), findsWidgets);
    expect(find.textContaining('dari stok'), findsWidgets);
    expect(
      find.widgetWithText(FilledButton, 'Catat penjualan ke pengepul'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('pengelola membuka buku kas bulan ini', (tester) async {
    await _masukPengelola(tester);
    await _ketuk(tester, find.text('Buku kas'));

    expect(find.text('Selisih kas'), findsOneWidget);
    expect(find.text('Pemasukan'), findsOneWidget);
    expect(find.text('Pengeluaran'), findsOneWidget);
    expect(find.text('Saldo nasabah saat ini'), findsOneWidget);
    // Bulan berikutnya belum bisa dibuka; bulan lalu bisa
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right),
          )
          .onPressed,
      isNull,
    );
    await _ketuk(tester, find.byTooltip('Bulan sebelumnya'));
    expect(find.text('Selisih kas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pengelola membuka laporan bulanan dan tombol unduhnya', (
    tester,
  ) async {
    await _masukPengelola(tester);
    await _ketuk(tester, find.text('Laporan bulanan'));

    expect(find.text('Sampah masuk'), findsOneWidget);
    expect(find.text('Nilai setoran'), findsOneWidget);
    expect(find.text('Nasabah teraktif'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Unduh laporan (Excel/CSV)'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Unduh laporan (Excel/CSV)'), findsOneWidget);
  });

  test('tautan unduh laporan memakai host API, bukan host aplikasi', () async {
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

    final laporan = await repo.laporan('2026-11');
    final alamat = repo.alamatUnduh(laporan);
    expect(alamat.origin, 'http://mock');
    expect(alamat.path, '/api/v1/bs/laporan/unduh');
    expect(alamat.queryParameters['bulan'], '2026-11');
  });
}

void _ujiSaldoPenarikan() {
  test('penarikan melebihi saldo nasabah ditandai kurang', () {
    final kurang = Penarikan.dariJson({'id': 1, 'jumlah': 8000, 'status': 'diajukan', 'saldo_nasabah': 5000});
    final cukup = Penarikan.dariJson({'id': 2, 'jumlah': 5000, 'status': 'diajukan', 'saldo_nasabah': 8000});
    final tanpaSaldo = Penarikan.dariJson({'id': 3, 'jumlah': 5000, 'status': 'diajukan'});
    expect(kurang.saldoKurang, isTrue);
    expect(cukup.saldoKurang, isFalse);
    expect(tanpaSaldo.saldoKurang, isFalse);
  });

  testWidgets('pengelola melihat saldo nasabah sebelum menyetujui penarikan', (tester) async {
    await _masukPengelola(tester);
    await _ketuk(tester, find.text('Penarikan saldo'));
    expect(find.text('Saldo Rp 8.000 · sisa Rp 3.000 setelah disetujui'), findsOneWidget);
    final setujui = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Setujui'));
    expect(setujui.onPressed, isNotNull);
  });
}
