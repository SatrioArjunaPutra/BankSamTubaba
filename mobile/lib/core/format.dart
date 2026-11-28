import 'package:flutter/services.dart' show TextEditingValue, TextInputFormatter, TextSelection;
import 'package:intl/intl.dart';

final _rupiah = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
final _angka = NumberFormat.decimalPattern('id_ID');

/// Input uang dengan pemisah ribuan selagi mengetik: "25000" tampil "25.000".
/// Hanya angka bulat (rupiah tanpa sen); maksimal 12 digit.
class FormatRibuan extends TextInputFormatter {
  const FormatRibuan();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue lama, TextEditingValue baru) {
    final digit = baru.text.replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (digit.isEmpty) return const TextEditingValue();
    if (digit.length > 12) return lama;
    final teks = _angka.format(int.parse(digit));
    // Kursor dijaga jaraknya dari ujung kanan, karena titik bertambah di kiri
    final dariKanan = (baru.text.length - baru.selection.end).clamp(0, baru.text.length);
    return TextEditingValue(
      text: teks,
      selection: TextSelection.collapsed(offset: (teks.length - dariKanan).clamp(0, teks.length)),
    );
  }
}

/// Kebalikan [FormatRibuan]: "25.000" → 25000; null bila tidak ada angka.
int? angkaDariRibuan(String teks) => int.tryParse(teks.replaceAll(RegExp(r'[^0-9]'), ''));

/// Teks awal untuk input ber-[FormatRibuan]: 25000 → "25.000", 0 atau null → "".
String teksRibuan(num? n) => n == null || n <= 0 ? '' : _angka.format(n.round());

String rupiah(num? n) => _rupiah.format(n ?? 0);

String kg(num? n) => '${_angka.format(n ?? 0)} kg';

String angka(num? n) => _angka.format(n ?? 0);

final _jarak = NumberFormat('#,##0.0', 'id_ID');

/// "1,7 km"
String jarakKm(num n) => '${_jarak.format(n)} km';

/// "28 Okt 2026, 14.30"
String tanggalJam(DateTime? t) => t == null ? '-' : DateFormat('d MMM yyyy, HH.mm', 'id_ID').format(t.toLocal());

/// "28 Okt, 14.30"; tahun hanya ditulis bila berbeda dari tahun ini.
String tanggalRingkas(DateTime? t, {DateTime? sekarang}) {
  if (t == null) return '-';
  final lokal = t.toLocal();
  final tahunIni = (sekarang ?? DateTime.now()).toLocal().year == lokal.year;
  return DateFormat(tahunIni ? 'd MMM, HH.mm' : 'd MMM yyyy', 'id_ID').format(lokal);
}

/// Nama bank tanpa awalan "Bank Sampah", untuk baris yang sempit.
String namaBankRingkas(String nama) {
  final ringkas = nama.replaceFirst(RegExp(r'^bank\s+sampah\s+', caseSensitive: false), '').trim();
  return ringkas.isEmpty ? nama : ringkas;
}

/// "28 Okt 2026"
String tanggal(DateTime? t) => t == null ? '-' : DateFormat('d MMM yyyy', 'id_ID').format(t.toLocal());

/// "Hari ini", "Kemarin", "5 hari lalu", "2 minggu lalu"; sebulan lebih memakai tanggal.
String waktuLalu(DateTime? t, {DateTime? sekarang}) {
  if (t == null) return '-';
  final kini = (sekarang ?? DateTime.now()).toLocal();
  final lokal = t.toLocal();
  final selisih = DateTime(kini.year, kini.month, kini.day)
      .difference(DateTime(lokal.year, lokal.month, lokal.day))
      .inDays;
  if (selisih <= 0) return 'Hari ini';
  if (selisih == 1) return 'Kemarin';
  if (selisih < 7) return '$selisih hari lalu';
  if (selisih < 30) return '${selisih ~/ 7} minggu lalu';
  return tanggal(t);
}

/// Angka dari JSON (number) → double, aman untuk null/int.
double keDouble(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

double? keDoubleAtauNull(Object? v) => v == null ? null : keDouble(v);

DateTime? keTanggal(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// Nomor HP Indonesia untuk tautan wa.me: "0812-3456" → "628123456".
String nomorWhatsApp(String nomor) {
  final angka = nomor.replaceAll(RegExp(r'\D'), '');
  return angka.startsWith('0') ? '62${angka.substring(1)}' : angka;
}

/// Perkiraan waktu tempuh bentor dari jarak garis lurus (meter): jalan
/// dianggap 1,3 kali lebih panjang dengan kecepatan rata-rata 25 km/jam.
/// Tanpa layanan rute dari luar, jadi selalu ditampilkan sebagai perkiraan.
String perkiraanTiba(double meter) {
  final menit = menitTempuh(meter);
  if (menit <= 1) return '± 1 mnt';
  if (menit < 60) return '± $menit mnt';
  final jam = menit ~/ 60;
  final sisa = menit % 60;
  return sisa == 0 ? '± $jam jam' : '± $jam jam $sisa mnt';
}

/// Menit tempuh perkiraan dari jarak garis lurus; dasar [perkiraanTiba].
int menitTempuh(double meter) => (meter / 1000 * 1.3 / 25 * 60).ceil();

/// Sisa waktu menuju jadwal: "35 mnt lagi", "2 jam 5 mnt lagi", "lewat 10 mnt".
/// Lebih dari sehari ditulis sebagai tanggal dan jam.
String sisaWaktu(DateTime jadwal, {DateTime? sekarang}) {
  final selisih = jadwal.difference(sekarang ?? DateTime.now());
  final menit = selisih.inSeconds.abs() ~/ 60 + (selisih.inSeconds.abs() % 60 == 0 ? 0 : 1);
  // Selisih kurang dari semenit ke arah mana pun dianggap tepat waktunya
  if (menit <= 1) return 'sekarang';
  if (selisih.isNegative) {
    if (menit < 60) return 'lewat $menit mnt';
    return 'lewat ${menit ~/ 60} jam${menit % 60 == 0 ? '' : ' ${menit % 60} mnt'}';
  }
  if (menit < 60) return '$menit mnt lagi';
  if (selisih.inHours >= 24) return tanggalRingkas(jadwal, sekarang: sekarang);
  final jam = menit ~/ 60;
  final sisa = menit % 60;
  return sisa == 0 ? '$jam jam lagi' : '$jam jam $sisa mnt lagi';
}

/// Seperti [jadwalRamah] tetapi boleh kosong: "Kemarin, 09.30" atau "-".
String waktuRamah(DateTime? t, {DateTime? sekarang}) => t == null ? '-' : jadwalRamah(t, sekarang: sekarang);

/// Jadwal yang ramah dibaca driver: "Hari ini, 14.00", "Besok, 09.30", "28 Nov, 08.00".
String jadwalRamah(DateTime jadwal, {DateTime? sekarang}) {
  final lokal = jadwal.toLocal();
  final kini = (sekarang ?? DateTime.now()).toLocal();
  final hari = DateTime(lokal.year, lokal.month, lokal.day).difference(DateTime(kini.year, kini.month, kini.day)).inDays;
  final jam = DateFormat('HH.mm', 'id_ID').format(lokal);
  return switch (hari) {
    0 => 'Hari ini, $jam',
    1 => 'Besok, $jam',
    -1 => 'Kemarin, $jam',
    _ => tanggalRingkas(lokal, sekarang: kini),
  };
}
