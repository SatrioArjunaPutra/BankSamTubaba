import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/peta.dart';
import '../../core/repositories.dart';

/// Keadaan berbagi lokasi bentor ke warga dan bank sampah.
class KeadaanBerbagi {
  const KeadaanBerbagi({this.aktif = false, this.posisi, this.masalah});

  final bool aktif;
  final LatLng? posisi;
  final MasalahLokasi? masalah;
}

/// Berbagi lokasi selama bentor online (siaga atau bertugas), seperti aplikasi driver,
/// di halaman mana pun dalam aplikasi bentor. Bank sampah memakainya untuk peta armada
/// dan penugasan; warga hanya melihatnya saat bentor menuju rumahnya. Berhenti saat
/// istirahat atau keluar akun. Di Android tetap berjalan saat aplikasi di latar.
///
/// Dipertahankan oleh beranda bentor yang tetap terpasang di bawah halaman tugas.
class BerbagiLokasi extends Notifier<KeadaanBerbagi> {
  StreamSubscription<LatLng>? _aliran;
  Timer? _timer;
  DateTime? _terakhirKirim;
  bool _memulai = false;

  @override
  KeadaanBerbagi build() {
    ref.onDispose(_henti);
    return const KeadaanBerbagi();
  }

  /// Panggil setiap status armada berubah: online berbagi, istirahat berhenti.
  Future<void> sesuaikan({required bool online}) => online ? mulai() : Future.sync(henti);

  Future<void> mulai() async {
    if (state.aktif || _memulai) return;
    _memulai = true;
    state = KeadaanBerbagi(aktif: true, posisi: state.posisi);
    final awal = await ref.read(lokasiSaatIniProvider)();
    _memulai = false;
    if (!ref.mounted || !state.aktif) return;
    final masalah = awal.masalah;
    if (masalah != null && masalah != MasalahLokasi.tidakDitemukan) {
      state = KeadaanBerbagi(posisi: state.posisi, masalah: masalah);
      return;
    }
    if (awal.titik != null) {
      _posisiBaru(awal.titik!);
      _dengarkan();
    }
    // Tanpa posisi awal (GPS belum mengunci): dicoba lagi tiap putaran sampai berhasil
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _putaran());
  }

  /// Aliran GPS baru didengarkan setelah posisi pertama didapat.
  void _dengarkan() {
    if (_aliran != null) return;
    try {
      _aliran = ref.read(aliranPosisiProvider)().listen(_posisiBaru, onError: (_) {});
    } catch (_) {
      // Perangkat tanpa aliran GPS: tetap mengirim posisi terakhir lewat putaran
    }
  }

  Future<void> _putaran() async {
    if (_aliran == null) {
      final hasil = await ref.read(lokasiSaatIniProvider)();
      if (!ref.mounted || !state.aktif) return;
      if (hasil.titik != null) {
        _posisiBaru(hasil.titik!);
        _dengarkan();
      }
    }
    await _kirim();
  }

  void henti() {
    _henti();
    if (state.aktif || state.masalah != null) state = KeadaanBerbagi(posisi: state.posisi);
  }

  void _henti() {
    _aliran?.cancel();
    _aliran = null;
    _timer?.cancel();
    _timer = null;
    _memulai = false;
  }

  void _posisiBaru(LatLng titik) {
    if (!ref.mounted) return;
    state = KeadaanBerbagi(aktif: state.aktif, posisi: titik);
    final terakhir = _terakhirKirim;
    if (terakhir == null || DateTime.now().difference(terakhir) > const Duration(seconds: 10)) _kirim();
  }

  Future<void> _kirim() async {
    final titik = state.posisi;
    if (titik == null || !state.aktif) return;
    _terakhirKirim = DateTime.now();
    try {
      await ref.read(bentorRepositoryProvider).bagikanLokasi(titik.latitude, titik.longitude);
    } catch (_) {
      // Gagal jaringan: dicoba lagi di putaran berikutnya
    }
  }
}

final berbagiLokasiProvider = NotifierProvider.autoDispose<BerbagiLokasi, KeadaanBerbagi>(BerbagiLokasi.new);
