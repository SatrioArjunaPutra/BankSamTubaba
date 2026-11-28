import '../format.dart';
import 'user.dart';

class Saldo {
  const Saldo({required this.bankSampahId, required this.bankSampah, required this.saldo});

  final int bankSampahId;
  final RingkasBank? bankSampah;
  final double saldo;

  factory Saldo.dariJson(Map<String, dynamic> json) => Saldo(
        bankSampahId: json['bank_sampah_id'] as int,
        bankSampah: RingkasBank.dariJson(json['bank_sampah']),
        saldo: keDouble(json['saldo']),
      );
}

class RingkasanSaldo {
  const RingkasanSaldo({required this.total, required this.daftar});

  final double total;
  final List<Saldo> daftar;

  factory RingkasanSaldo.dariJson(Map<String, dynamic> json) => RingkasanSaldo(
        total: keDouble(json['total_saldo']),
        daftar: (json['daftar'] as List).map((e) => Saldo.dariJson((e as Map).cast())).toList(),
      );
}

class ItemSetoran {
  const ItemSetoran({required this.jenisSampahId, required this.nama, required this.beratKg, required this.hargaPerKg, required this.subtotal});

  final int jenisSampahId;
  final String nama;
  final double beratKg;
  final double hargaPerKg;
  final double subtotal;

  factory ItemSetoran.dariJson(Map<String, dynamic> json) => ItemSetoran(
        jenisSampahId: json['jenis_sampah_id'] as int,
        nama: '${json['nama'] ?? ''}',
        beratKg: keDouble(json['berat_kg']),
        hargaPerKg: keDouble(json['harga_per_kg']),
        subtotal: keDouble(json['subtotal']),
      );
}

class Setoran {
  const Setoran({
    required this.id,
    required this.tipe,
    required this.totalKg,
    required this.totalNilai,
    required this.createdAt,
    this.bankSampah,
    this.namaWarga,
    this.fotoWarga,
    this.penjemputanId,
    this.items = const [],
    this.dibatalkanAt,
    this.alasanBatal,
  });

  final int id;

  /// 'jual' | 'donasi'
  final String tipe;
  final double totalKg;
  final double totalNilai;
  final DateTime? createdAt;
  final RingkasBank? bankSampah;
  final String? namaWarga;
  final String? fotoWarga;
  final int? penjemputanId;
  final List<ItemSetoran> items;
  final DateTime? dibatalkanAt;
  final String? alasanBatal;

  bool get donasi => tipe == 'donasi';
  bool get dibatalkan => dibatalkanAt != null;

  factory Setoran.dariJson(Map<String, dynamic> json) => Setoran(
        id: json['id'] as int,
        tipe: '${json['tipe']}',
        totalKg: keDouble(json['total_kg']),
        totalNilai: keDouble(json['total_nilai']),
        createdAt: keTanggal(json['created_at']),
        bankSampah: RingkasBank.dariJson(json['bank_sampah']),
        namaWarga: (json['warga'] as Map?)?['name'] as String?,
        fotoWarga: (json['warga'] as Map?)?['foto_url'] as String?,
        penjemputanId: json['penjemputan_id'] as int?,
        dibatalkanAt: keTanggal(json['dibatalkan_at']),
        alasanBatal: json['alasan_batal'] as String?,
        items: (json['items'] as List? ?? const []).map((e) => ItemSetoran.dariJson((e as Map).cast())).toList(),
      );
}

class Kontak {
  const Kontak({required this.id, required this.name, this.phone, this.fotoUrl});

  final int id;
  final String name;
  final String? phone;

  /// Foto profil; null bila belum diunggah.
  final String? fotoUrl;

  static Kontak? dariJson(Object? json) => json is Map
      ? Kontak(
          id: json['id'] as int,
          name: '${json['name']}',
          phone: json['phone'] as String?,
          fotoUrl: json['foto_url'] as String?,
        )
      : null;
}

class Penjemputan {
  const Penjemputan({
    required this.id,
    required this.status,
    required this.alamat,
    required this.lat,
    required this.lng,
    this.bankSampahId,
    this.bankSampah,
    this.warga,
    this.armadaId,
    this.platNomor,
    this.driver,
    this.perkiraanKg,
    this.catatan,
    this.fotoUrl,
    this.fotoBuktiUrl,
    this.alasanTolak,
    this.jadwalAt,
    this.selesaiAt,
    this.dijadwalkanAt,
    this.diterimaAt,
    this.sampaiAt,
    this.diambilAt,
    this.setoranKg,
    this.setoranNilai,
    this.setoranDonasi = false,
    this.createdAt,
    this.noHpBank,
    this.kendala,
    this.rating,
    this.ulasan,
    this.pesanBelumDibaca = 0,
    this.pesanTerakhir,
  });

  final int id;
  final String status;
  final String alamat;
  final double lat;
  final double lng;
  final int? bankSampahId;
  final RingkasBank? bankSampah;
  final Kontak? warga;
  final int? armadaId;
  final String? platNomor;
  final Kontak? driver;
  final double? perkiraanKg;
  final String? catatan;
  final String? fotoUrl;

  /// Foto dari bentor saat sampah diambil (opsional).
  final String? fotoBuktiUrl;
  final String? alasanTolak;
  final DateTime? jadwalAt;

  /// Waktu sampah selesai ditimbang; untuk riwayat per hari.
  final DateTime? selesaiAt;

  /// Waktu tiap tahap, untuk linimasa riwayat bentor.
  final DateTime? dijadwalkanAt;

  /// Waktu bentor menerima tugas; null bila belum diterima.
  final DateTime? diterimaAt;

  /// Waktu bentor sampai di lokasi warga (status tetap menuju sampai sampah diambil).
  final DateTime? sampaiAt;
  final DateTime? diambilAt;

  /// Hasil timbang (riwayat bentor); null bila belum ditimbang.
  final double? setoranKg;
  final double? setoranNilai;
  final bool setoranDonasi;

  /// Tugas dijadwalkan yang belum diterima bentor.
  bool get belumDiterima => status == 'dijadwalkan' && diterimaAt == null;

  /// Bentor sudah tiba di lokasi warga dan sedang menunggu sampah diserahkan.
  bool get sudahSampai => status == 'menuju' && sampaiAt != null;
  final DateTime? createdAt;

  /// Nomor publik bank sampah; nomor pribadi bentor tidak dikirim ke warga.
  final String? noHpBank;

  /// Kendala terakhir yang dilaporkan bentor, mis. "Warga tidak ada di tempat (rumah dikunci)".
  final String? kendala;

  /// Penilaian warga (1–5) setelah selesai; null bila belum dinilai.
  final int? rating;
  final String? ulasan;

  /// Pesan bentor yang belum dibaca warga (hanya di daftar penjemputan warga).
  final int pesanBelumDibaca;

  /// Pesan chat paling akhir (daftar penjemputan warga dan tugas bentor).
  final PratinjauPesan? pesanTerakhir;

  /// Chat dengan bentor bisa dipakai: bentor sudah ditugaskan dan sampah belum selesai ditimbang.
  bool get chatTerbuka => armadaId != null && const {'dijadwalkan', 'menuju', 'diambil'}.contains(status);

  factory Penjemputan.dariJson(Map<String, dynamic> json) {
    final armada = json['armada'] as Map?;
    return Penjemputan(
      id: json['id'] as int,
      status: '${json['status']}',
      alamat: '${json['alamat'] ?? ''}',
      lat: keDouble(json['lat']),
      lng: keDouble(json['lng']),
      bankSampahId: json['bank_sampah_id'] as int?,
      bankSampah: RingkasBank.dariJson(json['bank_sampah']),
      warga: Kontak.dariJson(json['warga']),
      armadaId: json['armada_id'] as int?,
      platNomor: armada?['plat_nomor'] as String?,
      driver: Kontak.dariJson(armada?['driver']),
      perkiraanKg: keDoubleAtauNull(json['perkiraan_kg']),
      catatan: json['catatan'] as String?,
      fotoUrl: json['foto_url'] as String?,
      fotoBuktiUrl: json['foto_bukti_url'] as String?,
      alasanTolak: json['alasan_tolak'] as String?,
      jadwalAt: keTanggal(json['jadwal_at']),
      selesaiAt: keTanggal(json['selesai_at']),
      dijadwalkanAt: keTanggal(json['dijadwalkan_at']),
      diterimaAt: keTanggal(json['diterima_at']),
      sampaiAt: keTanggal(json['sampai_at']),
      diambilAt: keTanggal(json['diambil_at']),
      setoranKg: keDoubleAtauNull((json['setoran'] as Map?)?['total_kg']),
      setoranNilai: keDoubleAtauNull((json['setoran'] as Map?)?['total_nilai']),
      setoranDonasi: (json['setoran'] as Map?)?['tipe'] == 'donasi',
      createdAt: keTanggal(json['created_at']),
      noHpBank: (json['bank_sampah'] as Map?)?['no_hp_publik'] as String?,
      kendala: switch (json['kendala']) {
        {'label': final String label, 'catatan': final String catatan} when catatan.isNotEmpty => '$label ($catatan)',
        {'label': final String label} => label,
        _ => null,
      },
      rating: ((json['penilaian'] as Map?)?['rating'] as num?)?.toInt(),
      ulasan: (json['penilaian'] as Map?)?['ulasan'] as String?,
      pesanBelumDibaca: (json['pesan_belum_dibaca'] as num?)?.toInt() ?? 0,
      pesanTerakhir: PratinjauPesan.dariJson(json['pesan_terakhir']),
    );
  }
}

/// Isi singkat pesan terakhir untuk daftar chat.
class PratinjauPesan {
  const PratinjauPesan({required this.isi, required this.milikSaya, this.dikirimAt});

  final String isi;
  final bool milikSaya;
  final DateTime? dikirimAt;

  /// "Kamu: Baik, saya ke sana" untuk pesan sendiri.
  String get teks => milikSaya ? 'Kamu: $isi' : isi;

  static PratinjauPesan? dariJson(Object? json) => json is Map
      ? PratinjauPesan(
          isi: '${json['isi'] ?? ''}',
          milikSaya: json['milik_saya'] == true,
          dikirimAt: keTanggal(json['dikirim_at']),
        )
      : null;
}

class Penarikan {
  const Penarikan({required this.id, required this.jumlah, required this.status, this.bankSampah, this.warga, this.catatan, this.createdAt, this.saldoNasabah});

  final int id;
  final double jumlah;
  final String status;
  final RingkasBank? bankSampah;
  final Kontak? warga;
  final String? catatan;
  final DateTime? createdAt;

  /// Saldo nasabah saat ini di bank itu (hanya di daftar pengelola).
  final double? saldoNasabah;

  /// Saldo tidak cukup untuk disetujui; null bila saldo tidak diketahui.
  bool get saldoKurang => saldoNasabah != null && jumlah > saldoNasabah!;

  factory Penarikan.dariJson(Map<String, dynamic> json) => Penarikan(
        id: json['id'] as int,
        jumlah: keDouble(json['jumlah']),
        status: '${json['status']}',
        bankSampah: RingkasBank.dariJson(json['bank_sampah']),
        warga: Kontak.dariJson(json['warga']),
        catatan: json['catatan'] as String?,
        createdAt: keTanggal(json['created_at']),
        saldoNasabah: keDoubleAtauNull(json['saldo_nasabah']),
      );
}

/// Label status penjemputan untuk ditampilkan.
const labelStatusJemput = {
  'diajukan': 'Diajukan',
  'dijadwalkan': 'Dijadwalkan',
  'menuju': 'Bentor menuju',
  'diambil': 'Sudah diambil',
  'selesai': 'Selesai',
  'ditolak': 'Ditolak',
  'dibatalkan': 'Dibatalkan',
};

/// Label status penarikan; "diajukan" ditampilkan "Menunggu" seperti tab operator.
const labelStatusPenarikan = {'diajukan': 'Menunggu', 'disetujui': 'Disetujui', 'ditolak': 'Ditolak'};

/// Rekap kerja bentor untuk satu periode: jemputan selesai dan berat sampahnya.
class RekapKerja {
  const RekapKerja({required this.jemputSelesai, required this.totalKg, this.rata2Rating, this.jumlahRating = 0});

  final int jemputSelesai;
  final double totalKg;

  /// Rata-rata nilai dari warga; null bila belum ada yang menilai.
  final double? rata2Rating;
  final int jumlahRating;

  factory RekapKerja.dariJson(Map<String, dynamic> json) => RekapKerja(
        jemputSelesai: json['jemput_selesai'] as int? ?? 0,
        totalKg: keDouble(json['total_kg']),
        rata2Rating: keDoubleAtauNull(json['rata2_rating']),
        jumlahRating: json['jumlah_rating'] as int? ?? 0,
      );
}

/// Satu hari dalam grafik mingguan bentor.
class RekapHarian {
  const RekapHarian({required this.tanggal, required this.jemputSelesai, required this.totalKg});

  final DateTime tanggal;
  final int jemputSelesai;
  final double totalKg;

  factory RekapHarian.dariJson(Map<String, dynamic> json) => RekapHarian(
        tanggal: DateTime.parse('${json['tanggal']}'),
        jemputSelesai: json['jemput_selesai'] as int? ?? 0,
        totalKg: keDouble(json['total_kg']),
      );
}

/// Penilaian warga untuk bentor; nama warga hanya nama depan.
class UlasanWarga {
  const UlasanWarga({required this.rating, required this.warga, this.ulasan, this.at});

  final int rating;
  final String warga;
  final String? ulasan;
  final DateTime? at;

  factory UlasanWarga.dariJson(Map<String, dynamic> json) => UlasanWarga(
        rating: (json['rating'] as num?)?.toInt() ?? 0,
        warga: '${json['warga'] ?? 'Warga'}',
        ulasan: json['ulasan'] as String?,
        at: keTanggal(json['at']),
      );
}

/// Rekap kerja bentor: hari ini, bulan ini, tujuh hari terakhir, dan ulasan terbaru.
class RekapBentor {
  const RekapBentor({
    required this.hariIni,
    required this.bulanIni,
    this.tujuhHari = const [],
    this.ulasanTerbaru = const [],
    this.tepatWaktuPersen,
    this.responsMenit,
    this.toleransiMenit = 15,
  });

  final RekapKerja hariIni;
  final RekapKerja bulanIni;
  final List<RekapHarian> tujuhHari;
  final List<UlasanWarga> ulasanTerbaru;

  /// Performa bulan ini: persen tiba tepat waktu dan rata-rata menit menerima tugas.
  final int? tepatWaktuPersen;
  final int? responsMenit;
  final int toleransiMenit;

  factory RekapBentor.dariJson(Map<String, dynamic> json) => RekapBentor(
        tepatWaktuPersen: ((json['performa_bulan_ini'] as Map?)?['tepat_waktu_persen'] as num?)?.toInt(),
        responsMenit: ((json['performa_bulan_ini'] as Map?)?['respons_menit'] as num?)?.toInt(),
        toleransiMenit: ((json['performa_bulan_ini'] as Map?)?['toleransi_tepat_waktu_menit'] as num?)?.toInt() ?? 15,
        hariIni: RekapKerja.dariJson((json['hari_ini'] as Map).cast()),
        bulanIni: RekapKerja.dariJson((json['bulan_ini'] as Map).cast()),
        tujuhHari: [
          for (final h in (json['tujuh_hari'] as List? ?? const [])) RekapHarian.dariJson((h as Map).cast()),
        ],
        ulasanTerbaru: [
          for (final u in (json['ulasan_terbaru'] as List? ?? const [])) UlasanWarga.dariJson((u as Map).cast()),
        ],
      );
}
