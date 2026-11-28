double _angka(Object? v) => (v as num?)?.toDouble() ?? 0;

/// Stok satu jenis sampah di gudang bank sampah.
class StokJenis {
  const StokJenis({required this.nama, required this.masukKg, required this.keluarKg, required this.stokKg});

  final String nama;
  final double masukKg;
  final double keluarKg;
  final double stokKg;

  factory StokJenis.dariJson(Map<String, dynamic> json) => StokJenis(
        nama: '${json['nama']}',
        masukKg: _angka(json['masuk_kg']),
        keluarKg: _angka(json['keluar_kg']),
        stokKg: _angka(json['stok_kg']),
      );
}

/// Satu baris buku kas: pemasukan dari pengepul atau pengeluaran penarikan saldo.
class TransaksiKas {
  const TransaksiKas({required this.masuk, required this.tanggal, required this.keterangan, required this.jumlah});

  final bool masuk;
  final DateTime? tanggal;
  final String keterangan;
  final double jumlah;

  factory TransaksiKas.dariJson(Map<String, dynamic> json) => TransaksiKas(
        masuk: json['jenis'] == 'pemasukan',
        tanggal: DateTime.tryParse('${json['tanggal']}'),
        keterangan: '${json['keterangan']}',
        jumlah: _angka(json['jumlah']),
      );
}

/// Ringkasan kas satu bulan.
class BukuKas {
  const BukuKas({
    required this.bulan,
    required this.pemasukan,
    required this.pengeluaran,
    required this.selisih,
    required this.nilaiSetoran,
    required this.kgMasuk,
    required this.kgTerjual,
    required this.saldoNasabah,
    required this.transaksi,
  });

  final String bulan;
  final double pemasukan;
  final double pengeluaran;
  final double selisih;
  final double nilaiSetoran;
  final double kgMasuk;
  final double kgTerjual;
  final double saldoNasabah;
  final List<TransaksiKas> transaksi;

  factory BukuKas.dariJson(Map<String, dynamic> json) => BukuKas(
        bulan: '${json['bulan']}',
        pemasukan: _angka(json['pemasukan']),
        pengeluaran: _angka(json['pengeluaran']),
        selisih: _angka(json['selisih']),
        nilaiSetoran: _angka(json['nilai_setoran']),
        kgMasuk: _angka(json['kg_masuk']),
        kgTerjual: _angka(json['kg_terjual']),
        saldoNasabah: _angka(json['saldo_nasabah']),
        transaksi: [for (final t in (json['transaksi'] as List? ?? const [])) TransaksiKas.dariJson((t as Map).cast())],
      );
}

/// Laporan bulanan bank sampah: ringkasan, rincian per jenis, dan per nasabah.
class LaporanBulanan {
  const LaporanBulanan({
    required this.periode,
    required this.ringkasan,
    required this.perJenis,
    required this.perNasabah,
    required this.tautanUnduh,
  });

  final String periode;

  /// Kunci sama dengan API, mis. setoran_jual_kg, nilai_pengepul.
  final Map<String, double> ringkasan;
  final List<({String nama, double jualKg, double donasiKg, double nilaiBeli, double keluarKg, double nilaiJual})> perJenis;
  final List<({String nama, int jumlahSetor, double totalKg, double totalNilai, String? fotoUrl})> perNasabah;

  /// Jalur relatif bertanda tangan (berlaku singkat) untuk mengunduh CSV.
  final String tautanUnduh;

  double angka(String kunci) => ringkasan[kunci] ?? 0;

  factory LaporanBulanan.dariJson(Map<String, dynamic> json) => LaporanBulanan(
        periode: '${json['periode']}',
        ringkasan: {
          for (final e in ((json['ringkasan'] as Map?) ?? const {}).entries) '${e.key}': _angka(e.value),
        },
        perJenis: [
          for (final j in (json['per_jenis'] as List? ?? const []).cast<Map>())
            (
              nama: '${j['nama']}',
              jualKg: _angka(j['jual_kg']),
              donasiKg: _angka(j['donasi_kg']),
              nilaiBeli: _angka(j['nilai_beli']),
              keluarKg: _angka(j['keluar_kg']),
              nilaiJual: _angka(j['nilai_jual']),
            ),
        ],
        perNasabah: [
          for (final n in (json['per_nasabah'] as List? ?? const []).cast<Map>())
            (
              nama: '${n['nama']}',
              jumlahSetor: (n['jumlah_setor'] as num?)?.toInt() ?? 0,
              totalKg: _angka(n['total_kg']),
              totalNilai: _angka(n['total_nilai']),
              fotoUrl: n['foto_url'] as String?,
            ),
        ],
        tautanUnduh: '${json['tautan_unduh']}',
      );
}
