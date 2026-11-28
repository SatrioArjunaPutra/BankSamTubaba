import 'package:bank_sampah_tubaba/core/format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  _ujiPerkiraanTiba();
  setUpAll(() => initializeDateFormatting('id_ID'));
  _ujiJadwalBentor();

  test('nama bank tanpa awalan, huruf apa pun', () {
    expect(namaBankRingkas('Bank Sampah Demo Panaragan'), 'Demo Panaragan');
    expect(namaBankRingkas('BANK SAMPAH MARGO DADI'), 'MARGO DADI');
    expect(namaBankRingkas('Berkah Jaya'), 'Berkah Jaya');
    expect(namaBankRingkas('Bank Sampah'), 'Bank Sampah');
  });

  test('tahun hanya ditulis bila berbeda dari tahun ini', () {
    final kini = DateTime(2026, 11, 3);
    expect(tanggalRingkas(DateTime(2026, 10, 29, 16, 50), sekarang: kini), '29 Okt, 16.50');
    expect(tanggalRingkas(DateTime(2025, 10, 29, 16, 50), sekarang: kini), '29 Okt 2025');
    expect(tanggalRingkas(null), '-');
  });
}

void _ujiPerkiraanTiba() {
  test('perkiraan tiba dari jarak garis lurus (1,3x jalan, 25 km/jam)', () {
    expect(perkiraanTiba(0), '± 1 mnt');
    expect(perkiraanTiba(2700), '± 9 mnt');
    expect(perkiraanTiba(20000), '± 1 jam 3 mnt');
    expect(perkiraanTiba(19230), '± 1 jam');
  });
}

void _ujiJadwalBentor() {
  final kini = DateTime(2026, 11, 26, 13, 0);

  test('hitung mundur jadwal tugas bentor', () {
    expect(sisaWaktu(kini.add(const Duration(seconds: 30)), sekarang: kini), 'sekarang');
    expect(sisaWaktu(kini.subtract(const Duration(milliseconds: 400)), sekarang: kini), 'sekarang');
    expect(sisaWaktu(kini.add(const Duration(minutes: 35)), sekarang: kini), '35 mnt lagi');
    expect(sisaWaktu(kini.add(const Duration(minutes: 34, seconds: 10)), sekarang: kini), '35 mnt lagi');
    expect(sisaWaktu(kini.add(const Duration(hours: 2)), sekarang: kini), '2 jam lagi');
    expect(sisaWaktu(kini.add(const Duration(hours: 1, minutes: 5)), sekarang: kini), '1 jam 5 mnt lagi');
    expect(sisaWaktu(kini.subtract(const Duration(minutes: 10)), sekarang: kini), 'lewat 10 mnt');
    expect(sisaWaktu(kini.subtract(const Duration(minutes: 90)), sekarang: kini), 'lewat 1 jam 30 mnt');
  });

  test('jadwal ramah dibaca: hari ini, besok, atau tanggal', () {
    expect(jadwalRamah(DateTime(2026, 11, 26, 14, 0), sekarang: kini), 'Hari ini, 14.00');
    expect(jadwalRamah(DateTime(2026, 11, 27, 9, 30), sekarang: kini), 'Besok, 09.30');
    expect(jadwalRamah(DateTime(2026, 11, 29, 8, 0), sekarang: kini), '29 Nov, 08.00');
  });

  test('menit tempuh sama dengan dasar perkiraan tiba', () {
    expect(menitTempuh(2700), 9);
    expect(menitTempuh(19230), 60);
  });
}
