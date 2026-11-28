double _angka(Object? v) => (v as num?)?.toDouble() ?? 0;

/// Satu lencana pencapaian warga beserta kemajuannya (0–1).
class Lencana {
  const Lencana({required this.kode, required this.judul, required this.keterangan, required this.tercapai, required this.progres});

  final String kode;
  final String judul;
  final String keterangan;
  final bool tercapai;
  final double progres;

  factory Lencana.dariJson(Map<String, dynamic> json) => Lencana(
        kode: '${json['kode']}',
        judul: '${json['judul']}',
        keterangan: '${json['keterangan']}',
        tercapai: json['tercapai'] == true,
        progres: _angka(json['progres']),
      );
}

/// Angka setoran warga dari semua bank sampah dan lencananya.
class Pencapaian {
  const Pencapaian({
    required this.jumlahSetor,
    required this.totalKg,
    required this.kgBulanIni,
    required this.jumlahDonasi,
    required this.kgDonasi,
    required this.jemputSelesai,
    required this.lencana,
  });

  final int jumlahSetor;
  final double totalKg;
  final double kgBulanIni;
  final int jumlahDonasi;
  final double kgDonasi;
  final int jemputSelesai;
  final List<Lencana> lencana;

  int get jumlahTercapai => lencana.where((l) => l.tercapai).length;

  factory Pencapaian.dariJson(Map<String, dynamic> json) => Pencapaian(
        jumlahSetor: (json['jumlah_setor'] as num?)?.toInt() ?? 0,
        totalKg: _angka(json['total_kg']),
        kgBulanIni: _angka(json['kg_bulan_ini']),
        jumlahDonasi: (json['jumlah_donasi'] as num?)?.toInt() ?? 0,
        kgDonasi: _angka(json['kg_donasi']),
        jemputSelesai: (json['jemput_selesai'] as num?)?.toInt() ?? 0,
        lencana: [for (final l in (json['lencana'] as List? ?? const [])) Lencana.dariJson((l as Map).cast())],
      );
}
