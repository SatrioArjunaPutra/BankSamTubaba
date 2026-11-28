/// Satu pesan chat penjemputan antara warga dan bentor.
class PesanJemput {
  const PesanJemput({required this.id, required this.isi, required this.milikSaya, required this.dibaca, this.waktu});

  final int id;
  final String isi;
  final bool milikSaya;
  final bool dibaca;
  final DateTime? waktu;

  factory PesanJemput.dariJson(Map<String, dynamic> json) => PesanJemput(
        id: json['id'] as int,
        isi: '${json['isi']}',
        milikSaya: json['milik_saya'] == true,
        dibaca: json['dibaca'] == true,
        waktu: DateTime.tryParse('${json['created_at']}')?.toLocal(),
      );
}

/// Isi percakapan satu penjemputan beserta lawan bicara dan apakah masih bisa membalas.
class PercakapanJemput {
  const PercakapanJemput({
    required this.pesan,
    required this.bisaKirim,
    this.namaLawan,
    this.peranLawan,
    this.fotoLawan,
    this.alamat,
    this.status,
  });

  final List<PesanJemput> pesan;
  final bool bisaKirim;
  final String? namaLawan;
  final String? peranLawan;

  /// Foto profil lawan bicara; null bila belum ada.
  final String? fotoLawan;

  /// Lokasi jemput dan status penjemputan, untuk kepala chat.
  final String? alamat;
  final String? status;

  factory PercakapanJemput.dariJson(Map<String, dynamic> json) {
    final lawan = json['lawan'] as Map?;
    final jemput = json['penjemputan'] as Map?;
    return PercakapanJemput(
      pesan: [for (final p in (json['pesan'] as List? ?? const [])) PesanJemput.dariJson((p as Map).cast())],
      bisaKirim: json['bisa_kirim'] == true,
      namaLawan: lawan?['name'] as String?,
      peranLawan: lawan?['peran'] as String?,
      fotoLawan: lawan?['foto_url'] as String?,
      alamat: jemput?['alamat'] as String?,
      status: jemput?['status'] as String?,
    );
  }
}
