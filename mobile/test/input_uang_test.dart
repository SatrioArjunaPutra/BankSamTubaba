import 'package:bank_sampah_tubaba/core/format.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

TextEditingValue _ketik(String sebelum, String sesudah) => const FormatRibuan().formatEditUpdate(
      TextEditingValue(text: sebelum, selection: TextSelection.collapsed(offset: sebelum.length)),
      TextEditingValue(text: sesudah, selection: TextSelection.collapsed(offset: sesudah.length)),
    );

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('input uang diberi pemisah ribuan selagi mengetik', () {
    expect(_ketik('2.500', '2.5000').text, '25.000');
    expect(_ketik('', '1000000').text, '1.000.000');
    expect(_ketik('25.000', '25.00').text, '2.500');
    // Kursor tetap di ujung kanan setelah titik bertambah
    expect(_ketik('2.500', '2.5000').selection.baseOffset, '25.000'.length);
  });

  test('nol di depan dibuang, huruf diabaikan, dan lebih dari 12 digit ditolak', () {
    expect(_ketik('', '0005').text, '5');
    expect(_ketik('', '0').text, '0');
    expect(_ketik('', 'Rp 7a5').text, '75');
    expect(_ketik('1', '').text, '');
    expect(_ketik('999.999.999.999', '9999999999999').text, '999.999.999.999');
  });

  test('angka dibaca kembali dari teks berpemisah', () {
    expect(angkaDariRibuan('25.000'), 25000);
    expect(angkaDariRibuan(''), isNull);
    expect(teksRibuan(2500), '2.500');
    expect(teksRibuan(0), '');
    expect(teksRibuan(null), '');
  });

  test('waktu ramah dibaca untuk kartu', () {
    final kini = DateTime(2026, 11, 27, 10);
    expect(waktuRamah(DateTime(2026, 11, 27, 8, 5), sekarang: kini), 'Hari ini, 08.05');
    expect(waktuRamah(DateTime(2026, 11, 26, 19, 30), sekarang: kini), 'Kemarin, 19.30');
    expect(waktuRamah(null, sekarang: kini), '-');
  });
}
