import 'package:latlong2/latlong.dart';

/// Posisi bentor untuk satu penjemputan. [dibagikan] false bila bentor belum
/// menuju atau belum mengirim lokasi; [basi] bila posisi lebih tua dari 5 menit.
class LokasiBentor {
  const LokasiBentor({
    required this.dibagikan,
    required this.status,
    required this.tujuan,
    this.posisi,
    this.diperbarui,
    this.basi = false,
    this.bentor,
    this.fotoBentor,
    this.platNomor,
    this.sampaiAt,
  });

  final bool dibagikan;
  final String status;
  final LatLng tujuan;
  final LatLng? posisi;
  final DateTime? diperbarui;
  final bool basi;
  final String? bentor;
  final String? fotoBentor;
  final String? platNomor;

  /// Waktu bentor menandai sudah sampai di lokasi warga; null bila belum.
  final DateTime? sampaiAt;

  factory LokasiBentor.dariJson(Map<String, dynamic> json) {
    final tujuan = (json['tujuan'] as Map?) ?? const {};
    final lat = (json['lat'] as num?)?.toDouble();
    final lng = (json['lng'] as num?)?.toDouble();
    return LokasiBentor(
      dibagikan: json['dibagikan'] == true && lat != null && lng != null,
      status: '${json['status'] ?? ''}',
      tujuan: LatLng((tujuan['lat'] as num? ?? 0).toDouble(), (tujuan['lng'] as num? ?? 0).toDouble()),
      posisi: lat == null || lng == null ? null : LatLng(lat, lng),
      diperbarui: DateTime.tryParse('${json['diperbarui_at']}')?.toLocal(),
      basi: json['basi'] == true,
      bentor: json['bentor'] as String?,
      fotoBentor: json['bentor_foto_url'] as String?,
      platNomor: json['plat_nomor'] as String?,
      sampaiAt: DateTime.tryParse('${json['sampai_at']}')?.toLocal(),
    );
  }
}
