import 'dart:io';

import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/features/warga/warga_shell.dart';
import 'package:bank_sampah_tubaba/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Beranda tiap peran pada HP paling sempit yang didukung.
void _layar320(WidgetTester tester) {
  tester.view.physicalSize = const Size(640, 1280);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

Future<void> _masuk(WidgetTester tester, String email, String peran) async {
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
  if (peran != 'Warga') {
    // Pengelola dan Bentor berada di bawah pilihan "Bank Sampah".
    await tester.tap(find.descendant(
      of: find.byType(SegmenReferensi<bool>),
      matching: find.text('Bank Sampah'),
    ));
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

/// Keterangan di bawah saldo warga: jumlah bank tempat saldo tersimpan, atau ajakan menabung.
final _keteranganSaldo = find.byWidgetPredicate(
  (w) => w is Text && RegExp(r'^(Di \d+ bank sampah|Ayo mulai menabung)$').hasMatch(w.data ?? ''),
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    // Font asli agar lebar teks sama seperti di HP
    final loader = FontLoader('Plus Jakarta Sans')
      ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/PlusJakartaSans.ttf').readAsBytesSync())));
    await loader.load();
  });

  testWidgets('warga melihat saldo, keterangan saldo, dan navigasi berlabel', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'warga@demo.id', 'Warga');

    expect(find.text('Saldo tabungan'), findsOneWidget);
    expect(_keteranganSaldo, findsOneWidget);
    expect(find.text('1 poin = 1 rupiah'), findsNothing);
    // Alur di header berlabel, bukan deret ikon tanpa arti
    for (final langkah in ['Pilah', 'Timbang', 'Tabung']) {
      expect(find.text(langkah), findsOneWidget);
    }
    // Menu tidak mengulang tujuan yang sudah ada di kotak cari atau navigasi bawah
    for (final menu in ['Cara setor', 'Donasi', 'Jemputan', 'Cek harga']) {
      expect(find.text(menu), findsOneWidget);
    }
    expect(find.text('Setor'), findsNothing);
    expect(find.text('Tarik saldo'), findsOneWidget);
    expect(find.byTooltip('Pesan jemput sampah'), findsOneWidget);
    expect(find.text('Pesan'), findsOneWidget);
    expect(find.text('Riwayat'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keterangan saldo hanya untuk warga', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'operator@demo.id', 'Pengelola');

    expect(find.text('Sampah masuk hari ini'), findsOneWidget);
    expect(_keteranganSaldo, findsNothing);
    expect(find.byTooltip('Catat setoran'), findsOneWidget);
    expect(find.text('Catat'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bentor melihat ringkasan tugas tanpa meluap', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'bentor@demo.id', 'Bentor');

    expect(find.text('Jemput hari ini'), findsOneWidget);
    expect(find.text('Sampah hari ini'), findsOneWidget);
    expect(find.text('Nilai bulan ini'), findsOneWidget);
    // Ketersediaan dan tombol istirahat di puncak lembar tugas
    expect(find.text('Online. Tugas baru dari bank sampah tetap bisa masuk.'), findsOneWidget);
    expect(find.byTooltip('Ketersediaan menerima tugas'), findsOneWidget);
    expect(find.byTooltip('Pemberitahuan, 1 belum dibaca'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cara setor membuka panduan dengan jalan pintas', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'warga@demo.id', 'Warga');

    await tester.tap(find.text('Cara setor'));
    await tester.pumpAndSettle();
    expect(find.text('Cara menabung sampah'), findsOneWidget);
    for (final langkah in ['Pilah dari rumah', 'Bawa atau minta jemput', 'Ditimbang petugas', 'Tarik saldo']) {
      expect(find.text(langkah), findsWidgets);
    }
    expect(find.widgetWithText(OutlinedButton, 'Cari bank sampah terdekat'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Cari bank sampah terdekat'));
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cari bank sampah terdekat'));
    await tester.pumpAndSettle();
    expect(find.text('Cara menabung sampah'), findsNothing);
  });

  testWidgets('warga membuka pencapaian dan lencana dari profil', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'warga@demo.id', 'Warga');

    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    final menu = find.text('Pencapaianku');
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pumpAndSettle();

    expect(find.text('Sampah yang sudah kamu setor'), findsOneWidget);
    expect(find.textContaining('Lencana · '), findsOneWidget);
    expect(find.text('Langkah pertama'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cara setor menuju panduan pilah per jenis sampah', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'warga@demo.id', 'Warga');

    await tester.tap(find.text('Cara setor'));
    await tester.pumpAndSettle();
    final tautan = find.text('Lihat panduan pilah per jenis sampah');
    await tester.ensureVisible(tautan);
    await tester.tap(tautan);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pumpAndSettle();

    expect(find.text('Panduan pilah sampah'), findsOneWidget);
    await tester.tap(find.text('Plastik'));
    await tester.pumpAndSettle();
    expect(find.textContaining('botol minuman'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tiap menu beranda jadi tombol tersendiri bagi pembaca layar', (tester) async {
    final semantik = tester.ensureSemantics();
    _layar320(tester);
    await _masuk(tester, 'warga@demo.id', 'Warga');

    for (final menu in ['Cara setor', 'Donasi', 'Jemputan', 'Cek harga']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(menu)),
        isSemantics(label: menu, isButton: true, hasTapAction: true),
      );
    }
    semantik.dispose();
  });

  testWidgets('Harga sampah menggulir ke daftar harga di beranda', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'warga@demo.id', 'Warga');

    final judul = find.text('Harga sampah hari ini');
    final tinggiLayar = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(tester.getTopLeft(judul).dy, greaterThan(tinggiLayar));

    await tester.tap(find.text('Cek harga'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(judul).dy, inInclusiveRange(0, tinggiLayar / 2));
  });

  testWidgets('profil warga: header hijau, kartu saldo, menu, dan keluar tanpa meluap', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'warga@demo.id', 'Warga');
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();

    expect(find.text('Total saldo'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Tarik saldo'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Riwayat'), findsOneWidget);
    expect(find.text('SALDO PER BANK SAMPAH'), findsOneWidget);
    expect(find.byTooltip('Ubah profil'), findsOneWidget);
    final daftar = find.descendant(of: find.byType(ProfilWarga), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.textContaining('DLH Kabupaten Tulang Bawang Barat'), 300, scrollable: daftar);
    expect(find.text('Keluar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('beranda pengelola menampilkan hal yang perlu ditindak', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'operator@demo.id', 'Pengelola');

    expect(find.text('Perlu tindakan'), findsOneWidget);
    expect(find.text('1 permintaan jemput'), findsOneWidget);
    final daftar = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Penarikan menunggu'), 200, scrollable: daftar);
    expect(find.text('Penarikan menunggu'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Akses cepat'), 200, scrollable: daftar);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tab Kelola mengelompokkan menu dan menandai penarikan menunggu', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'operator@demo.id', 'Pengelola');
    await tester.tap(find.byTooltip('Kelola'));
    await tester.pumpAndSettle();

    expect(find.text('Pengelola'), findsWidgets);
    expect(find.text('Saldo nasabah'), findsOneWidget);
    expect(find.text('Minta tarik'), findsOneWidget);
    for (final kelompok in ['KEUANGAN', 'SETORAN DAN GUDANG', 'OPERASIONAL']) {
      await tester.scrollUntilVisible(find.text(kelompok), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text(kelompok), findsOneWidget);
    }
    expect(find.bySemanticsLabel('Penarikan saldo, 1 menunggu'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Perangkat aktif'), 300, scrollable: find.byType(Scrollable).last);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tab Jemput pengelola menampilkan status armada dan tab berangka', (tester) async {
    _layar320(tester);
    await _masuk(tester, 'operator@demo.id', 'Pengelola');
    await tester.tap(find.byTooltip('Jemput, 1 baru'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pumpAndSettle();

    expect(find.text('Penjemputan'), findsOneWidget);
    expect(find.textContaining('siaga'), findsWidgets);
    expect(find.text('Baru'), findsOneWidget);
    expect(find.textContaining('dari bank'), findsWidgets, reason: 'jarak rumah warga dari bank sampah');
    expect(tester.takeException(), isNull);
  });
}
