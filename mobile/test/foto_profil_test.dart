import 'dart:convert';
import 'dart:io';

import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/foto_profil.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/repositories.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/features/auth/auth_controller.dart';
import 'package:bank_sampah_tubaba/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';

/// PNG 1×1 yang sah, agar pratinjau bisa didekode.
final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

Future<ApiClient> _api(MockBackend mock, String email) async {
  final storage = MemoryTokenStorage();
  final api = ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock);
  final login = await api.post('/auth/login', data: {'email': email, 'password': 'password'});
  await storage.simpan(login['data']['token'] as String);
  return api;
}

Future<void> _masukWarga(WidgetTester tester) async {
  final storage = MemoryTokenStorage();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        apiClientProvider.overrideWith(
          (ref) => ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: MockBackend()),
        ),
      ],
      child: const AplikasiBankSampah(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Warga'));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'warga@demo.id');
  await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'password');
  await tester.ensureVisible(find.widgetWithText(FilledButton, 'Masuk'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    final loader = FontLoader('Plus Jakarta Sans')
      ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/PlusJakartaSans.ttf').readAsBytesSync())));
    await loader.load();
  });

  tearDown(() => ambilFoto = (_, {required depan}) async => null);

  test('inisial memakai huruf depan dua kata pertama', () {
    expect(inisialNama('Siti Aminah Lestari'), 'SA');
    expect(inisialNama('  budi  '), 'B');
    expect(inisialNama(''), '?');
    expect(inisialNama(null), '?');
  });

  test('foto profil dan foto bank sampah bisa diganti lalu dihapus', () async {
    final mock = MockBackend();
    final foto = XFile.fromData(_png, name: 'wajah.png', mimeType: 'image/png');

    final warga = UmumRepository(await _api(mock, 'warga@demo.id'));
    final baru = await warga.unggahFotoProfil(foto);
    expect(baru.fotoUrl, isNotNull);
    expect((await warga.saya()).fotoUrl, baru.fotoUrl);
    expect((await warga.hapusFotoProfil()).fotoUrl, isNull);

    final apiPengelola = await _api(mock, 'operator@demo.id');
    final bank = await BankSampahRepository(apiPengelola).unggahFotoBank(foto);
    expect(bank.fotoUrl, isNotNull);
    // Beranda pengelola membaca foto bank dari data akun
    expect((await UmumRepository(apiPengelola).saya()).bankSampah?.fotoUrl, bank.fotoUrl);
    expect((await BankSampahRepository(apiPengelola).hapusFotoBank()).fotoUrl, isNull);
  });

  testWidgets('warga mengganti foto profil dari profil lewat pratinjau', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    var kameraDepan = false;
    ambilFoto = (_, {required depan}) async {
      kameraDepan = depan;
      return XFile.fromData(_png, name: 'wajah.png', mimeType: 'image/png');
    };

    await _masukWarga(tester);
    await tester.tap(find.descendant(of: find.byType(NavigasiPill), matching: find.text('Profil')));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FotoProfilUbah));
    await tester.pumpAndSettle();
    expect(find.text('Foto profil'), findsOneWidget);
    expect(find.text('Hapus foto'), findsNothing, reason: 'belum ada foto yang bisa dihapus');

    await tester.tap(find.text('Ambil foto'));
    await tester.pumpAndSettle();
    expect(find.text('Pratinjau foto'), findsOneWidget);
    expect(find.text('Begini fotomu akan terlihat.'), findsOneWidget);

    await tester.tap(find.text('Simpan foto'));
    await tester.pumpAndSettle();
    expect(find.text('Pratinjau foto'), findsNothing);
    expect(find.text('Foto profil diperbarui.'), findsOneWidget);

    final container = ProviderScope.containerOf(tester.element(find.byType(NavigasiPill)));
    expect(container.read(authProvider).value?.fotoUrl, isNotNull);

    // Sekarang ada foto: pilihan hapus muncul, dan menghapus mengembalikan inisial
    await tester.tap(find.byType(FotoProfilUbah));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await tester.pumpAndSettle();
    expect(container.read(authProvider).value?.fotoUrl, isNull);
    expect(kameraDepan, isTrue, reason: "foto profil memakai kamera depan");
  });

  testWidgets('foto di atas 2 MB ditolak sebelum pratinjau', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    ambilFoto = (_, {required depan}) async =>
        XFile.fromData(Uint8List(2 * 1024 * 1024 + 1), name: 'besar.jpg', mimeType: 'image/jpeg');

    await _masukWarga(tester);
    await tester.tap(find.descendant(of: find.byType(NavigasiPill), matching: find.text('Profil')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FotoProfilUbah));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih dari galeri'));
    await tester.pumpAndSettle();

    expect(find.text('Pratinjau foto'), findsNothing);
    expect(find.text('Foto lebih dari 2 MB. Pilih foto lain.'), findsOneWidget);
  });
}
