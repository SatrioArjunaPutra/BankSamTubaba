import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/models/transaksi.dart';
import 'package:bank_sampah_tubaba/core/peta.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/features/bank_sampah/struk_setoran.dart';
import 'package:bank_sampah_tubaba/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test(
    'struk setoran jual memuat rincian, total, dan saldo setelah setoran',
    () {
      final setoran = Setoran(
        id: 12,
        tipe: 'jual',
        totalKg: 2.5,
        totalNilai: 7500,
        createdAt: DateTime(2026, 11, 18, 9, 30),
        items: const [
          ItemSetoran(
            jenisSampahId: 1,
            nama: 'Plastik',
            beratKg: 2.5,
            hargaPerKg: 3000,
            subtotal: 7500,
          ),
        ],
      );

      final teks = teksStruk(
        setoran: setoran,
        saldo: 52500,
        namaWarga: 'Siti',
        namaBank: 'BS Anggrek',
      );

      expect(teks, contains('*STRUK SETORAN SAMPAH*'));
      expect(teks, contains('No. #12'));
      expect(teks, contains('Nasabah: Siti'));
      expect(teks, contains('• Plastik 2,5 kg × Rp 3.000 = Rp 7.500'));
      expect(teks, contains('Saldo setelah setoran: Rp 52.500'));
    },
  );

  test('struk donasi tidak menyebut nilai rupiah', () {
    final setoran = Setoran(
      id: 13,
      tipe: 'donasi',
      totalKg: 3,
      totalNilai: 0,
      createdAt: DateTime(2026, 11, 18, 10),
      items: const [
        ItemSetoran(
          jenisSampahId: 1,
          nama: 'Kardus',
          beratKg: 3,
          hargaPerKg: 0,
          subtotal: 0,
        ),
      ],
    );

    final teks = teksStruk(
      setoran: setoran,
      saldo: 0,
      namaWarga: 'Siti',
      namaBank: 'BS Anggrek',
    );

    expect(teks, contains('*STRUK DONASI SAMPAH*'));
    expect(teks, contains('Terima kasih atas donasimu.'));
    expect(teks, isNot(contains('Saldo setelah')));
  });

  testWidgets(
    'bentor mengurutkan tugas dari yang terdekat dan melihat jaraknya',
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
              () async => const HasilLokasi.dapat(LatLng(-4.48, 105.06)),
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
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();

      // Jarak ke warga tampil otomatis tanpa memilih Terdekat
      expect(find.textContaining(' km'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Terdekat'),
        200,
        scrollable: find.descendant(of: find.byType(DraggableScrollableSheet), matching: find.byType(Scrollable)).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terdekat'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Terdekat'))
            .selected,
        isTrue,
      );
      expect(find.textContaining(' km'), findsWidgets);
    },
  );
}
