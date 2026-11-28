import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'api/api_client.dart';
import 'models/bank_sampah.dart';
import 'models/operasional.dart';
import 'models/gudang.dart';
import 'models/lokasi_bentor.dart';
import 'models/pemberitahuan.dart';
import 'models/pencapaian.dart';
import 'models/pesan_jemput.dart';
import 'models/transaksi.dart';
import 'models/user.dart';
import 'providers.dart';

T _data<T>(Map<String, dynamic> body, T Function(Map<String, dynamic>) dari) =>
    dari((body['data'] as Map).cast());

/// Endpoint umum & akun (semua role).
class UmumRepository {
  UmumRepository(this._api);
  final ApiClient _api;

  Future<Halaman<BankSampah>> daftarBankSampah({String? q, int halaman = 1}) =>
      _api.daftar(
        '/bank-sampah',
        BankSampah.dariJson,
        query: {'q': q},
        halaman: halaman,
      );

  Future<List<BankSampah>> bankTerdekat(
    double lat,
    double lng, {
    double radiusKm = 20,
  }) => _api.list(
    '/bank-sampah/nearby',
    BankSampah.dariJson,
    query: {'lat': lat, 'lng': lng, 'radius_km': radiusKm},
  );

  /// Tanpa login: jumlah bank sampah aktif per kecamatan untuk warna peta.
  Future<Map<String, int>> bankPerKecamatan() async {
    final data = (await _api.get('/statistik-publik'))['data'] as Map;
    final jumlah = data['bank_per_kecamatan'];
    return jumlah is Map ? {for (final e in jumlah.entries) '${e.key}': (e.value as num).toInt()} : const {};
  }

  /// Tanpa login: jarak ke bank sampah saat calon warga mengisi formulir daftar.
  Future<List<BankSampah>> bankTerdekatPublik(double lat, double lng) => _api.list(
    '/pendaftaran/bank-terdekat',
    BankSampah.dariJson,
    query: {'lat': lat, 'lng': lng},
  );

  Future<BankSampah> detailBankSampah(int id) async =>
      _data(await _api.get('/bank-sampah/$id'), BankSampah.dariJson);

  Future<List<JenisSampah>> jenisSampah() =>
      _api.list('/jenis-sampah', JenisSampah.dariJson);

  Future<User> ubahProfil(Map<String, dynamic> data) async =>
      _data(await _api.patch('/me', data: data), User.dariJson);

  /// Data akun terbaru, mis. setelah foto bank sampah diganti.
  Future<User> saya() async => _data(await _api.get('/me'), User.dariJson);

  Future<User> unggahFotoProfil(XFile foto) async => _data(
    await _api.post('/me/foto', data: FormData.fromMap({'foto': await berkasUnggah(foto)})),
    User.dariJson,
  );

  Future<User> hapusFotoProfil() async => _data(await _api.delete('/me/foto'), User.dariJson);

  Future<String> ubahPassword(String lama, String baru) async {
    final body = await _api.put(
      '/me/password',
      data: {
        'password_lama': lama,
        'password': baru,
        'password_confirmation': baru,
      },
    );
    return '${body['pesan']}';
  }

  Future<List<Perangkat>> perangkat() => _api.list('/me/perangkat', Perangkat.dariJson);

  Future<void> keluarkanPerangkat(int id) => _api.delete('/me/perangkat/$id');

  /// Mengembalikan jumlah perangkat yang dikeluarkan.
  Future<int> keluarPerangkatLain() async {
    final body = await _api.post('/me/perangkat/keluar-lainnya');
    return ((body['data'] as Map?)?['jumlah'] as num?)?.toInt() ?? 0;
  }

  /// Khusus warga; ditolak bila masih ada saldo, penarikan, atau penjemputan berjalan.
  Future<void> hapusAkun(String password) => _api.delete('/me', data: {'password': password});

  Future<Halaman<Pemberitahuan>> pemberitahuan({int halaman = 1}) =>
      _api.daftar('/pemberitahuan', Pemberitahuan.dariJson, halaman: halaman);

  /// Angka di ikon lonceng; dipanggil berkala selama aplikasi terbuka.
  Future<int> jumlahBelumDibaca() async {
    final body = await _api.get('/pemberitahuan/belum-dibaca');
    return ((body['data'] as Map?)?['jumlah'] as num?)?.toInt() ?? 0;
  }

  Future<void> bacaPemberitahuan(int id) => _api.post('/pemberitahuan/$id/baca');

  Future<void> bacaSemuaPemberitahuan() => _api.post('/pemberitahuan/baca-semua');

  /// Chat penjemputan; [setelahId] untuk polling pesan baru saja.
  Future<PercakapanJemput> percakapanJemput(int penjemputanId, {int? setelahId}) async => _data(
    await _api.get('/penjemputan/$penjemputanId/pesan', query: {'after_id': ?setelahId}),
    PercakapanJemput.dariJson,
  );

  Future<PesanJemput> kirimPesanJemput(int penjemputanId, String isi) async =>
      _data(await _api.post('/penjemputan/$penjemputanId/pesan', data: {'isi': isi}), PesanJemput.dariJson);

  Future<void> bacaPesanJemput(int penjemputanId) => _api.post('/penjemputan/$penjemputanId/pesan/baca');

  /// Posisi bentor untuk penjemputan ini (warga pemilik dan pengelola bank itu).
  Future<LokasiBentor> lokasiBentor(int penjemputanId) async =>
      _data(await _api.get('/penjemputan/$penjemputanId/lokasi-bentor'), LokasiBentor.dariJson);
}

class WargaRepository {
  WargaRepository(this._api);
  final ApiClient _api;

  Future<RingkasanSaldo> saldo() async =>
      _data(await _api.get('/warga/saldo'), RingkasanSaldo.dariJson);

  Future<Halaman<Setoran>> setoran({int? bankSampahId, int halaman = 1}) =>
      _api.daftar(
        '/warga/setoran',
        Setoran.dariJson,
        query: {'bank_sampah_id': bankSampahId},
        halaman: halaman,
      );

  Future<Halaman<Penjemputan>> penjemputan({int halaman = 1}) =>
      _api.daftar('/warga/penjemputan', Penjemputan.dariJson, halaman: halaman);

  Future<Penjemputan> ajukanJemput({
    required int bankSampahId,
    required String alamat,
    required double lat,
    required double lng,
    double? perkiraanKg,
    String? catatan,
    XFile? foto,
  }) async {
    final form = FormData.fromMap({
      'bank_sampah_id': bankSampahId,
      'alamat': alamat,
      'lat': lat,
      'lng': lng,
      'perkiraan_kg': ?perkiraanKg,
      if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
      if (foto != null) 'foto': await berkasUnggah(foto),
    });
    return _data(
      await _api.post('/warga/penjemputan', data: form),
      Penjemputan.dariJson,
    );
  }

  Future<Penjemputan> batalJemput(int id) async => _data(
    await _api.post('/warga/penjemputan/$id/batal'),
    Penjemputan.dariJson,
  );

  Future<Pencapaian> pencapaian() async => _data(await _api.get('/warga/pencapaian'), Pencapaian.dariJson);

  Future<Penjemputan> nilaiJemput(int id, int rating, String? ulasan) async => _data(
    await _api.post('/warga/penjemputan/$id/nilai', data: {'rating': rating, 'ulasan': ?ulasan}),
    Penjemputan.dariJson,
  );

  Future<Halaman<Penarikan>> penarikan({int halaman = 1}) =>
      _api.daftar('/warga/penarikan', Penarikan.dariJson, halaman: halaman);

  /// [password] konfirmasi pemilik akun; server menolak (422) bila salah.
  Future<Penarikan> ajukanPenarikan(
    int bankSampahId,
    double jumlah,
    String? catatan, {
    required String password,
  }) async => _data(
    await _api.post(
      '/warga/penarikan',
      data: {
        'bank_sampah_id': bankSampahId,
        'jumlah': jumlah,
        'catatan': catatan,
        'password': password,
      },
    ),
    Penarikan.dariJson,
  );
}

class BankSampahRepository {
  BankSampahRepository(this._api);
  final ApiClient _api;

  Future<DashboardBank> dashboard() async =>
      _data(await _api.get('/bs/dashboard'), DashboardBank.dariJson);

  Future<List<Harga>> harga() => _api.list('/bs/harga', Harga.dariJson);

  Future<List<Harga>> simpanHarga(Map<int, double> harga) async {
    final body = await _api.put(
      '/bs/harga',
      data: {
        'harga': [
          for (final e in harga.entries)
            {'jenis_sampah_id': e.key, 'harga_per_kg': e.value},
        ],
      },
    );
    return (body['data'] as List)
        .map((e) => Harga.dariJson((e as Map).cast()))
        .toList();
  }

  Future<Halaman<WargaNasabah>> cariNasabah(String? q, {int halaman = 1}) =>
      _api.daftar(
        '/bs/nasabah',
        WargaNasabah.dariJson,
        query: {'q': q},
        halaman: halaman,
      );

  /// Riwayat setoran dengan saringan tipe dan tanggal WIB (yyyy-MM-dd).
  Future<Halaman<Setoran>> setoran({int halaman = 1, String? tipe, String? dari, String? sampai}) => _api.daftar(
    '/bs/setoran',
    Setoran.dariJson,
    query: {'tipe': tipe, 'dari': dari, 'sampai': sampai},
    halaman: halaman,
  );

  /// Kembalikan setoran dan saldo warga setelahnya.
  Future<(Setoran, double)> catatSetoran({
    required int wargaId,
    required String tipe,
    required List<(int jenisId, double beratKg)> items,
    int? penjemputanId,
    String? catatan,
    String? requestId,
  }) async {
    final body = await _api.post(
      '/bs/setoran',
      data: {
        'warga_id': wargaId,
        'tipe': tipe,
        'items': [
          for (final i in items) {'jenis_sampah_id': i.$1, 'berat_kg': i.$2},
        ],
        'penjemputan_id': ?penjemputanId,
        'request_id': ?requestId,
        if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
      },
    );
    final data = (body['data'] as Map).cast<String, dynamic>();
    return (
      Setoran.dariJson((data['setoran'] as Map).cast()),
      (data['saldo_sekarang'] as num).toDouble(),
    );
  }

  Future<Setoran> batalkanSetoran(int id, String alasan) async => _data(
    await _api.post('/bs/setoran/$id/batal', data: {'alasan': alasan}),
    Setoran.dariJson,
  );

  Future<Halaman<Penjemputan>> penjemputan(String status, {int halaman = 1}) =>
      _api.daftar(
        '/bs/penjemputan',
        Penjemputan.dariJson,
        query: {'status': status},
        halaman: halaman,
      );

  Future<BankSampah> profilBank() async => _data(await _api.get('/bs/profil-bank'), BankSampah.dariJson);

  Future<BankSampah> ubahProfilBank(Map<String, dynamic> data) async =>
      _data(await _api.patch('/bs/profil-bank', data: data), BankSampah.dariJson);

  Future<BankSampah> unggahFotoBank(XFile foto) async => _data(
    await _api.post('/bs/profil-bank/foto', data: FormData.fromMap({'foto': await berkasUnggah(foto)})),
    BankSampah.dariJson,
  );

  Future<BankSampah> hapusFotoBank() async => _data(await _api.delete('/bs/profil-bank/foto'), BankSampah.dariJson);

  /// Saldo dan mutasi satu nasabah; warga yang bukan nasabah bank ini ditolak (404).
  Future<Map<String, dynamic>> bukuTabungan(int wargaId) async =>
      ((await _api.get('/bs/nasabah/$wargaId/buku-tabungan'))['data'] as Map).cast<String, dynamic>();

  Future<List<StokJenis>> stok() async {
    final body = await _api.get('/bs/stok');
    final jenis = ((body['data'] as Map)['jenis'] as List?) ?? const [];
    return [for (final j in jenis) StokJenis.dariJson((j as Map).cast())];
  }

  /// [bulan] dalam format "2026-11".
  Future<BukuKas> kas(String bulan) async => _data(await _api.get('/bs/kas', query: {'bulan': bulan}), BukuKas.dariJson);

  Future<LaporanBulanan> laporan(String bulan) async =>
      _data(await _api.get('/bs/laporan', query: {'bulan': bulan}), LaporanBulanan.dariJson);

  /// Alamat lengkap tautan unduh; tautan dari API relatif terhadap host API.
  Uri alamatUnduh(LaporanBulanan laporan) => Uri.parse(_api.dio.options.baseUrl).resolve(laporan.tautanUnduh);

  /// Kinerja tiap bentor dalam sebulan ([bulan] "2026-11"; kosong berarti bulan ini).
  Future<List<KinerjaArmada>> kinerjaBentor({String? bulan}) async {
    final data = ((await _api.get('/bs/kinerja-bentor', query: {'bulan': ?bulan}))['data'] as Map).cast<String, dynamic>();
    return [for (final b in (data['bentor'] as List? ?? const [])) KinerjaArmada.dariJson((b as Map).cast())];
  }

  /// Ganti bentor atau waktu sebelum bentor berangkat.
  Future<Penjemputan> jadwalUlang(int id, int armadaId, DateTime jadwal) async => _data(
        await _api.patch('/bs/penjemputan/$id', data: {
          'aksi': 'jadwal_ulang',
          'armada_id': armadaId,
          'jadwal_at': jadwal.toUtc().toIso8601String(),
        }),
        Penjemputan.dariJson,
      );

  /// Batalkan penjemputan yang sudah dijadwalkan; warga dan bentor dikabari.
  Future<Penjemputan> batalkanJemput(int id, String alasan) async =>
      _data(await _api.patch('/bs/penjemputan/$id', data: {'aksi': 'batalkan', 'alasan': alasan}), Penjemputan.dariJson);

  Future<Penjemputan> jadwalkan(int id, int armadaId, DateTime jadwal) async =>
      _data(
        await _api.patch(
          '/bs/penjemputan/$id',
          data: {
            'aksi': 'jadwalkan',
            'armada_id': armadaId,
            'jadwal_at': jadwal.toUtc().toIso8601String(),
          },
        ),
        Penjemputan.dariJson,
      );

  Future<Penjemputan> tolakJemput(int id, String alasan) async => _data(
    await _api.patch(
      '/bs/penjemputan/$id',
      data: {'aksi': 'tolak', 'alasan': alasan},
    ),
    Penjemputan.dariJson,
  );

  Future<(List<Armada>, List<User>)> armada() async {
    final data = ((await _api.get('/bs/armada'))['data'] as Map)
        .cast<String, dynamic>();
    return (
      (data['armada'] as List)
          .map((e) => Armada.dariJson((e as Map).cast()))
          .toList(),
      (data['bentor_tanpa_armada'] as List)
          .map((e) => User.dariJson((e as Map).cast()))
          .toList(),
    );
  }

  Future<Armada> tambahArmada(
    int driverId,
    String platNomor,
    double? kapasitasKg,
  ) async => _data(
    await _api.post(
      '/bs/armada',
      data: {
        'driver_id': driverId,
        'plat_nomor': platNomor,
        'kapasitas_kg': ?kapasitasKg,
      },
    ),
    Armada.dariJson,
  );

  Future<Armada> ubahArmada(int id, Map<String, dynamic> data) async =>
      _data(await _api.patch('/bs/armada/$id', data: data), Armada.dariJson);

  Future<void> buatBentor(Map<String, dynamic> data) =>
      _api.post('/bs/bentor', data: data);

  /// Nonaktif = driver langsung keluar dari semua perangkat & armadanya nonaktif.
  Future<void> ubahStatusAkunBentor(int userId, bool aktif) =>
      _api.patch('/bs/bentor/$userId/status', data: {'is_aktif': aktif});

  /// Password sementara untuk nasabah bank ini; hanya ditampilkan sekali.
  Future<String> resetPasswordNasabah(int wargaId) async =>
      _sandiSementara(await _api.post('/bs/nasabah/$wargaId/reset-password'));

  Future<String> resetPasswordBentor(int userId) async =>
      _sandiSementara(await _api.post('/bs/bentor/$userId/reset-password'));

  String _sandiSementara(Map<String, dynamic> body) => '${(body['data'] as Map)['password_sementara']}';

  Future<Halaman<Penarikan>> penarikan(String? status, {int halaman = 1}) =>
      _api.daftar(
        '/bs/penarikan',
        Penarikan.dariJson,
        query: {'status': status},
        halaman: halaman,
      );

  Future<Penarikan> prosesPenarikan(
    int id,
    bool setujui,
    String? catatan,
  ) async => _data(
    await _api.patch(
      '/bs/penarikan/$id',
      data: {'aksi': setujui ? 'setujui' : 'tolak', 'catatan': catatan},
    ),
    Penarikan.dariJson,
  );

  Future<Halaman<PenjualanPengepul>> penjualanPengepul({int halaman = 1}) =>
      _api.daftar(
        '/bs/penjualan-pengepul',
        PenjualanPengepul.dariJson,
        halaman: halaman,
      );

  Future<void> catatPenjualanPengepul(Map<String, dynamic> data) =>
      _api.post('/bs/penjualan-pengepul', data: data);
}

class BentorRepository {
  BentorRepository(this._api);
  final ApiClient _api;

  /// Hanya diterima server saat bentor punya tugas berstatus menuju.
  Future<void> bagikanLokasi(double lat, double lng) => _api.post('/bentor/lokasi', data: {'lat': lat, 'lng': lng});

  /// Tugas kembali ke bank sampah untuk dijadwalkan ulang.
  Future<void> laporKendala(int id, String alasan, String? catatan) =>
      _api.post('/bentor/tugas/$id/kendala', data: {'alasan': alasan, 'catatan': ?catatan});

  Future<Halaman<Penjemputan>> tugas({String? status, int halaman = 1}) =>
      _api.daftar(
        '/bentor/tugas',
        Penjemputan.dariJson,
        query: {'status': status},
        halaman: halaman,
      );

  /// Foto bukti (opsional, hanya untuk "diambil") dikirim multipart lewat POST + _method=PATCH.
  Future<Penjemputan> ubahStatusTugas(int id, String status, {XFile? fotoBukti}) async => _data(
    fotoBukti == null
        ? await _api.patch('/bentor/tugas/$id/status', data: {'status': status})
        : await _api.post(
            '/bentor/tugas/$id/status',
            data: FormData.fromMap({'_method': 'PATCH', 'status': status, 'foto_bukti': await berkasUnggah(fotoBukti)}),
          ),
    Penjemputan.dariJson,
  );

  /// Rekap kerja hari ini, bulan ini, tujuh hari terakhir (WIB), dan ulasan terbaru.
  Future<RekapBentor> rekap() async =>
      RekapBentor.dariJson((await _api.get('/bentor/rekap'))['data'] as Map<String, dynamic>);

  /// Terima tugas yang ditugaskan bank sampah, seperti menerima order.
  Future<Penjemputan> terimaTugas(int id) async =>
      _data(await _api.post('/bentor/tugas/$id/terima'), Penjemputan.dariJson);

  /// Tandai sudah sampai di lokasi warga; warga dikabari, timer tunggu memakai waktu server.
  Future<Penjemputan> tandaiSampai(int id) async =>
      _data(await _api.post('/bentor/tugas/$id/sampai'), Penjemputan.dariJson);

  /// Hasil timbang di lokasi. Kembalikan setoran dan saldo warga setelahnya.
  Future<(Setoran, double)> catatSetoranTugas({
    required int tugasId,
    required String tipe,
    required List<(int jenisId, double beratKg)> items,
    String? requestId,
  }) async {
    final body = await _api.post(
      '/bentor/tugas/$tugasId/setoran',
      data: {
        'tipe': tipe,
        'items': [
          for (final i in items) {'jenis_sampah_id': i.$1, 'berat_kg': i.$2},
        ],
        'request_id': ?requestId,
      },
    );
    final data = (body['data'] as Map).cast<String, dynamic>();
    return (
      Setoran.dariJson((data['setoran'] as Map).cast()),
      (data['saldo_sekarang'] as num).toDouble(),
    );
  }

  Future<Armada> armada() async =>
      _data(await _api.get('/bentor/armada'), Armada.dariJson);

  Future<Armada> ubahStatusArmada(String status) async => _data(
    await _api.patch('/bentor/armada/status', data: {'status': status}),
    Armada.dariJson,
  );
}

final umumRepositoryProvider = Provider(
  (ref) => UmumRepository(ref.watch(apiClientProvider)),
);
final wargaRepositoryProvider = Provider(
  (ref) => WargaRepository(ref.watch(apiClientProvider)),
);
final bankSampahRepositoryProvider = Provider(
  (ref) => BankSampahRepository(ref.watch(apiClientProvider)),
);
final bentorRepositoryProvider = Provider(
  (ref) => BentorRepository(ref.watch(apiClientProvider)),
);

/// Isi foto dibaca langsung, bukan lewat jalur berkas: di browser foto tidak punya jalur di disk.
Future<MultipartFile> berkasUnggah(XFile foto) async {
  final nama = foto.name.contains('.') ? foto.name : 'foto.jpg';
  return MultipartFile.fromBytes(await foto.readAsBytes(), filename: nama);
}
