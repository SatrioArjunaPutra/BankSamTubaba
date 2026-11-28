import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Backend palsu di memori untuk mode USE_MOCK=true: menjawab request
/// dengan JSON berbentuk sama dengan kontrak API (Prompt 0), supaya UI bisa
/// dikerjakan dan didemokan tanpa server. Semua akun berpassword "password":
///   warga@demo.id, operator@demo.id, bentor@demo.id
/// Data hilang saat aplikasi ditutup.
class MockBackend implements HttpClientAdapter {
  MockBackend() {
    _isiData();
  }

  final _users = <int, Map<String, dynamic>>{};
  final _password = <int, String>{};
  final _token = <String, int>{};
  final _sesi = <String, Map<String, dynamic>>{};
  final _pemberitahuan = <Map<String, dynamic>>[];
  final _pesanJemput = <Map<String, dynamic>>[];
  final _bank = <int, Map<String, dynamic>>{};
  final _jenis = <int, Map<String, dynamic>>{};
  final _harga = <String, double>{}; // "bankId:jenisId"
  final _saldo = <String, double>{}; // "wargaId:bankId"
  final _setoran = <Map<String, dynamic>>[];
  final _permintaanSetoran = <String, (String, Map<String, dynamic>)>{};
  final _jemput = <Map<String, dynamic>>[];
  final _tarik = <Map<String, dynamic>>[];
  final _armada = <int, Map<String, dynamic>>{};
  final _pengepul = <Map<String, dynamic>>[];
  int _id = 1000;

  int get _idBaru => ++_id;
  String get _sekarang => DateTime.now().toUtc().toIso8601String();

  void _isiData() {
    final jenis = [
      'Botol Kaca',
      'Kardus',
      'Kertas',
      'Logam',
      'Minyak Jelantah',
      'Plastik',
    ];
    for (var i = 0; i < jenis.length; i++) {
      _jenis[i + 1] = {
        'id': i + 1,
        'nama': jenis[i],
        'satuan': 'kg',
        'is_aktif': true,
        'panduan': jenis[i] == 'Plastik' ? 'Diterima: botol minuman dan gelas plastik. Kosongkan, bilas, lalu keringkan.' : null,
      };
    }

    _bank[1] = _bankBaru(
      1,
      'BS-DEMO-01',
      'Bank Sampah Demo Panaragan',
      'Panaragan',
      'Tulang Bawang Tengah',
      -4.495,
      105.075,
    );
    _bank[2] = _bankBaru(
      2,
      'BS-DEMO-02',
      'Bank Sampah Demo Daya Murni',
      'Daya Murni',
      'Tumijajar',
      -4.512,
      105.152,
    );
    _bank[3] = _bankBaru(
      3,
      'BS-DEMO-03',
      'Bank Sampah Demo Gunung Agung',
      'Mulya Jaya',
      'Gunung Agung',
      -4.265,
      105.065,
    );
    const dasar = [500, 2000, 1500, 6000, 5000, 3000];
    for (final b in _bank.keys) {
      for (var j = 1; j <= 6; j++) {
        _harga['$b:$j'] = (dasar[j - 1] + (b - 1) * 250).toDouble();
      }
    }

    _userBaru(
      1,
      'Siti Warga',
      'warga@demo.id',
      'warga',
      null,
      '081211110001',
      alamat: 'Jl. Melati 1, Panaragan',
      lat: -4.49,
      lng: 105.07,
    );
    _userBaru(2, 'Budi Warga', 'budi@demo.id', 'warga', null, '081211110002');
    _userBaru(
      3,
      'Operator Demo',
      'operator@demo.id',
      'bank_sampah',
      1,
      '081211110003',
    );
    _userBaru(4, 'Pak Bentor', 'bentor@demo.id', 'bentor', 1, '081211110004');
    _userBaru(5, 'Bentor Dua', 'bentor2@demo.id', 'bentor', 1, '081211110005');
    _armada[1] = {
      'id': 1,
      'bank_sampah_id': 1,
      'driver_id': 4,
      'plat_nomor': 'BE 4011 DM',
      'kapasitas_kg': 150,
      'status': 'siaga',
    };
    _armada[2] = {
      'id': 2,
      'bank_sampah_id': 1,
      'driver_id': 5,
      'plat_nomor': 'BE 4012 DM',
      'kapasitas_kg': 150,
      'status': 'siaga',
    };

    _bank[1]!['no_hp_publik'] = '081211119999';
    _saldo['1:1'] = 45000;
    _saldo['1:2'] = 12500;
    _saldo['2:1'] = 8000;
    _setoran.add(
      _setoranJson(
        _idBaru,
        1,
        1,
        'jual',
        [(6, 5.0, 3000.0), (2, 10.0, 2000.0)],
        3,
        null,
      ),
    );
    _setoran.add(
      _setoranJson(_idBaru, 1, 1, 'donasi', [(5, 2.0, 0.0)], 3, null),
    );
    _jemput.add(_jemputJson(_idBaru, 1, 1, 'diajukan'));
    _jemput.add(_jemputJson(_idBaru, 2, 1, 'dijadwalkan', armadaId: 1));
    // Tugas contoh sudah diterima bentor; tugas yang baru ditugaskan belum
    _jemput.last['diterima_at'] = _sekarang;
    _beritahu(1, 'setoran_tercatat', 'Setoran tercatat',
        '+Rp 35.000 dari 15 kg sampah di Bank Sampah Demo Panaragan.', {'setoran': 1},
        dibaca: true);
    _beritahu(1, 'jemput_dijadwalkan', 'Penjemputan dijadwalkan',
        'Bentor Pak Bentor (BE 1234 XY) akan menjemput besok pagi.', {'penjemputan': _jemput.first['id'] as int});
    _beritahu(3, 'jemput_baru', 'Permintaan jemput baru',
        'Siti Warga minta dijemput di Jl. Melati 1, Panaragan.', {'penjemputan': _jemput.first['id'] as int});
    _beritahu(4, 'tugas_baru', 'Tugas jemput baru',
        'Budi Warga, Jl. Kenanga. Jadwal besok pagi.', {'tugas': _jemput.last['id'] as int});
    _tarik.add({
      'id': _idBaru,
      'warga_id': 2,
      'bank_sampah_id': 1,
      'jumlah': 5000.0,
      'status': 'diajukan',
      'catatan': null,
      'created_at': _sekarang,
    });
  }

  Map<String, dynamic> _bankBaru(
    int id,
    String kode,
    String nama,
    String tiyuh,
    String kec,
    double lat,
    double lng,
  ) => {
    'id': id,
    'kode': kode,
    'nama': nama,
    'tiyuh': tiyuh,
    'kecamatan': kec,
    'alamat': 'Tiyuh $tiyuh, Kec. $kec',
    'lat': lat,
    'lng': lng,
    'koordinat_estimasi': false,
    'no_hp_publik': null,
    'foto_url': null,
    'is_aktif': true,
  };

  void _userBaru(
    int id,
    String name,
    String email,
    String role,
    int? bankId,
    String phone, {
    String? alamat,
    double? lat,
    double? lng,
  }) {
    _users[id] = {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'role': role,
      'bank_sampah_id': bankId,
      'alamat': alamat,
      'foto_url': null,
      'lat': lat,
      'lng': lng,
      'is_aktif': true,
      'harus_ganti_password': false,
    };
    _password[id] = 'password';
  }

  void _beritahu(int userId, String jenis, String judul, String isi, Map<String, int> tujuan, {bool dibaca = false}) {
    final sekarang = DateTime.now().toUtc().toIso8601String();
    _pemberitahuan.add({
      'id': _idBaru,
      'user_id': userId,
      'jenis': jenis,
      'judul': judul,
      'isi': isi,
      'tujuan': tujuan,
      'dibaca': dibaca,
      'dibaca_at': dibaca ? sekarang : null,
      'dibuat_at': sekarang,
    });
  }

  Map<String, dynamic> _ringkasBank(int id) => {
    'id': id,
    'kode': _bank[id]!['kode'],
    'nama': _bank[id]!['nama'],
    'foto_url': _bank[id]!['foto_url'],
  };

  Map<String, dynamic>? _pesanTerakhir(int jemputId, int saya) {
    final x = _pesanJemput.where((p) => p['penjemputan_id'] == jemputId).lastOrNull;
    return x == null ? null : {'isi': x['isi'], 'milik_saya': x['pengirim_id'] == saya, 'dikirim_at': x['created_at']};
  }

  /// Alamat foto palsu yang berubah tiap unggah; gambar tidak benar-benar ada.
  String _fotoPalsu(String folder) => 'https://mock.invalid/$folder/$_idBaru.jpg';

  Map<String, dynamic> _userJson(int id) {
    final u = Map<String, dynamic>.of(_users[id]!);
    u['bank_sampah'] = u['bank_sampah_id'] == null
        ? null
        : _ringkasBank(u['bank_sampah_id'] as int);
    return u;
  }

  Map<String, dynamic> _setoranJson(
    int id,
    int wargaId,
    int bankId,
    String tipe,
    List<(int, double, double)> items,
    int olehId,
    int? jemputId,
  ) {
    final rincian = items
        .map(
          (i) => {
            'jenis_sampah_id': i.$1,
            'nama': _jenis[i.$1]!['nama'],
            'berat_kg': i.$2,
            'harga_per_kg': i.$3,
            'subtotal': i.$2 * i.$3,
          },
        )
        .toList();
    return {
      'id': id,
      'bank_sampah_id': bankId,
      'bank_sampah': _ringkasBank(bankId),
      'warga_id': wargaId,
      'warga': {'id': wargaId, 'name': _users[wargaId]!['name'], 'foto_url': _users[wargaId]!['foto_url']},
      'tipe': tipe,
      'total_kg': rincian.fold<double>(
        0,
        (s, i) => s + (i['berat_kg'] as double),
      ),
      'total_nilai': rincian.fold<double>(
        0,
        (s, i) => s + (i['subtotal'] as double),
      ),
      'penjemputan_id': jemputId,
      'dicatat_oleh': olehId,
      'catatan': null,
      'items': rincian,
      'created_at': _sekarang,
    };
  }

  Map<String, dynamic> _jemputJson(
    int id,
    int wargaId,
    int bankId,
    String status, {
    int? armadaId,
  }) => {
    'id': id,
    'bank_sampah_id': bankId,
    'warga_id': wargaId,
    'armada_id': armadaId,
    'alamat': 'Jl. Melati $id, Panaragan',
    'lat': -4.49 - id % 10 / 1000,
    'lng': 105.07 + id % 10 / 1000,
    'perkiraan_kg': 5.0,
    'catatan': null,
    'foto_url': null,
    'status': status,
    'alasan_tolak': null,
    'jadwal_at': armadaId == null ? null : _sekarang,
    'dijadwalkan_at': armadaId == null ? null : _sekarang,
    'created_at': _sekarang,
  };

  Map<String, dynamic> _jemputLengkap(Map<String, dynamic> j) {
    final armada = j['armada_id'] == null ? null : _armada[j['armada_id']];
    final driver = armada == null ? null : _users[armada['driver_id']];
    final warga = _users[j['warga_id']]!;
    return {
      ...j,
      'bank_sampah': {
        ..._ringkasBank(j['bank_sampah_id'] as int),
        'no_hp_publik': _bank[j['bank_sampah_id']]!['no_hp_publik'],
      },
      'warga': {
        'id': warga['id'],
        'name': warga['name'],
        'phone': warga['phone'],
        'foto_url': warga['foto_url'],
      },
      'armada': armada == null
          ? null
          : {
              'id': armada['id'],
              'plat_nomor': armada['plat_nomor'],
              'driver': {
                'id': driver!['id'],
                'name': driver['name'],
                'phone': driver['phone'],
                'foto_url': driver['foto_url'],
              },
            },
    };
  }

  /// Skor kinerja satu armada untuk jemputan selesai yang waktunya lolos [masuk]
  /// (waktu lokal): sama dengan KinerjaBentorService di backend.
  Map<String, dynamic> _kinerjaMock(int armadaId, bool Function(DateTime t) masuk) {
    DateTime? waktu(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
    final selesai = [
      for (final j in _jemput)
        if (j['armada_id'] == armadaId && j['status'] == 'selesai' && waktu(j['selesai_at']) != null && masuk(waktu(j['selesai_at'])!)) j,
    ];
    final ids = {for (final j in selesai) j['id']};
    final kg = _setoran
        .where((x) => ids.contains(x['penjemputan_id']) && x['dibatalkan_at'] == null)
        .fold<double>(0, (a, x) => a + (x['total_kg'] as num).toDouble());
    final nilai = [for (final j in selesai) if (j['penilaian'] != null) (j['penilaian'] as Map)['rating'] as int];
    final terukur = [for (final j in selesai) if (waktu(j['jadwal_at']) != null && waktu(j['sampai_at']) != null) j];
    final tepat = terukur.where((j) => !waktu(j['sampai_at'])!.isAfter(waktu(j['jadwal_at'])!.add(const Duration(minutes: 15))));
    final respons = [
      for (final j in selesai)
        if (waktu(j['dijadwalkan_at']) != null && waktu(j['diterima_at']) != null)
          waktu(j['diterima_at'])!.difference(waktu(j['dijadwalkan_at'])!).inSeconds.clamp(0, 1 << 31) / 60,
    ];
    return {
      'jemput_selesai': selesai.length,
      'total_kg': kg,
      'rata2_rating': nilai.isEmpty ? null : nilai.reduce((a, b) => a + b) / nilai.length,
      'jumlah_rating': nilai.length,
      'tepat_waktu_persen': terukur.isEmpty ? null : (tepat.length / terukur.length * 100).round(),
      'respons_menit': respons.isEmpty ? null : (respons.reduce((a, b) => a + b) / respons.length).round(),
    };
  }

  Map<String, dynamic> _armadaJson(Map<String, dynamic> a) {
    final d = _users[a['driver_id']]!;
    return {
      ...a,
      'driver': {
        'id': d['id'],
        'name': d['name'],
        'phone': d['phone'],
        'email': d['email'],
        'foto_url': d['foto_url'],
        'is_aktif': d['is_aktif'],
      },
      'tugas_aktif': _jemput
          .where(
            (j) =>
                j['armada_id'] == a['id'] &&
                ['dijadwalkan', 'menuju', 'diambil'].contains(j['status']),
          )
          .length,
    };
  }

  // ---------------------------------------------------------------------------

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final (status, body) = _jawab(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}

  Map<String, dynamic> _data(RequestOptions o) {
    final d = o.data;
    if (d is Map) return d.cast<String, dynamic>();
    if (d is FormData) return {for (final f in d.fields) f.key: f.value};
    return {};
  }

  (int, Map<String, dynamic>) _sukses(
    String pesan, [
    Object? data,
    int status = 200,
  ]) => (status, {'status': 'sukses', 'pesan': pesan, 'data': ?data});

  (int, Map<String, dynamic>) _gagal(
    int status,
    String pesan, [
    Map<String, List<String>>? errors,
  ]) => (status, {'status': 'gagal', 'pesan': pesan, 'errors': ?errors});

  (int, Map<String, dynamic>) _halaman(
    String pesan,
    List<Map<String, dynamic>> items,
    RequestOptions o,
  ) {
    final hal = int.tryParse('${o.queryParameters['page'] ?? 1}') ?? 1;
    final terakhir = items.isEmpty ? 1 : (items.length / 20).ceil();
    final potong = items.skip((hal - 1) * 20).take(20).toList();
    return (
      200,
      {
        'status': 'sukses',
        'pesan': pesan,
        'data': potong,
        'meta': {
          'current_page': hal,
          'last_page': terakhir,
          'total': items.length,
          'per_page': 20,
        },
      },
    );
  }

  (int, Map<String, dynamic>) _jawab(RequestOptions o) {
    final m = o.method.toUpperCase();
    final p = o.path
        .replaceFirst(RegExp(r'^https?://[^/]+'), '')
        .replaceFirst(RegExp(r'^/api/v1'), '');
    final d = _data(o);
    final q = o.queryParameters;
    int? idDari(String pola) =>
        int.tryParse(RegExp(pola).firstMatch(p)?.group(1) ?? '');

    // --- publik ---
    if (m == 'GET' && p == '/berita') {
      final kata = '${q['q'] ?? ''}'.toLowerCase();
      return _halaman(
        'Daftar berita berhasil dimuat.',
        [
          for (final b in _berita)
            if ('${b['judul']}'.toLowerCase().contains(kata))
              {...b}..remove('isi'),
        ],
        o,
      );
    }
    final idBerita = idDari(r'^/berita/(\d+)$');
    if (m == 'GET' && idBerita != null) {
      final b = _berita.where((b) => b['id'] == idBerita).firstOrNull;
      if (b == null) return _gagal(404, 'Data tidak ditemukan.');
      b['dibaca'] = (b['dibaca'] as int) + 1;
      return _sukses('Detail berita berhasil dimuat.', {...b});
    }
    if (m == 'POST' && p == '/auth/login') {
      final u = _users.values
          .where((u) => u['email'] == d['email'])
          .firstOrNull;
      if (u == null || _password[u['id']] != d['password']) {
        return _gagal(401, 'Email atau password salah.');
      }
      if (u['is_aktif'] != true) {
        return _gagal(403, 'Akunmu dinonaktifkan. Hubungi pengelola.');
      }
      if (d['role'] != null && d['role'] != u['role']) {
        return _gagal(403, switch (u['role']) {
          'dlh' => 'Akun DLH hanya bisa masuk lewat web dashboard.',
          'bank_sampah' =>
            "Akun ini terdaftar sebagai pengelola bank sampah. Pilih Bank Sampah, lalu Pengelola.",
          'bentor' =>
            "Akun ini terdaftar sebagai bentor. Pilih Bank Sampah, lalu Bentor.",
          _ => "Akun ini terdaftar sebagai warga. Pilih Warga, lalu coba lagi.",
        });
      }
      return _sukses(
        'Login berhasil.',
        _login(u['id'] as int, perangkat: '${d['device_name'] ?? 'android'}'),
      );
    }
    if (m == 'GET' && p == '/statistik-publik') {
      final perKecamatan = <String, int>{};
      for (final b in _bank.values) {
        final nama = '${b['kecamatan']}';
        perKecamatan[nama] = (perKecamatan[nama] ?? 0) + 1;
      }
      return _sukses('Statistik berhasil dimuat.', {'bank_per_kecamatan': perKecamatan});
    }
    if (m == 'GET' && p == '/pendaftaran/bank-terdekat') {
      return _sukses('Bank sampah terdekat berhasil dimuat.', [
        for (final b in _bank.values.take(3))
          {...b, 'jarak_km': (b['id'] as int) * 1.7},
      ]);
    }
    if (m == 'POST' && p == '/auth/register') {
      if (_users.values.any((u) => u['email'] == d['email'])) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'email': ['Email sudah terdaftar.'],
        });
      }
      final id = _idBaru;
      _userBaru(
        id,
        '${d['name']}',
        '${d['email']}',
        'warga',
        null,
        '${d['phone']}',
        alamat: '${d['alamat']}',
        lat: (d['lat'] as num).toDouble(),
        lng: (d['lng'] as num).toDouble(),
      );
      _password[id] = '${d['password']}';
      return _sukses('Pendaftaran berhasil.', _login(id), 201);
    }

    final token = '${o.headers['Authorization'] ?? ''}'.replaceFirst(
      'Bearer ',
      '',
    );
    final saya = _token[token];
    if (saya == null) {
      return _gagal(
        401,
        'Sesi tidak valid atau sudah berakhir. Silakan login kembali.',
      );
    }
    final user = _users[saya]!;
    final bankSaya = user['bank_sampah_id'] as int?;

    // Password sementara dari petugas: hanya profil, ganti password, dan keluar
    final bolehSaatWajibGanti =
        (m == 'GET' && p == '/me') ||
        (m == 'PUT' && p == '/me/password') ||
        (m == 'POST' && p == '/auth/logout');
    if (user['harus_ganti_password'] == true && !bolehSaatWajibGanti) {
      return (
        403,
        {
          'status': 'gagal',
          'pesan': 'Ganti password sementaramu terlebih dahulu.',
          'kode': 'wajib_ganti_password',
        },
      );
    }

    // --- akun ---
    if (m == 'GET' && p == '/me/perangkat') {
      final milik = _token.entries.where((e) => e.value == saya).map(
        (e) => {
          ..._sesi[e.key] ?? {'id': 0, 'nama': 'android'},
          'terakhir_dipakai_at': DateTime.now().toIso8601String(),
          'kedaluwarsa_at': null,
          'saat_ini': e.key == token,
        },
      );
      return _sukses('Daftar perangkat berhasil dimuat.', milik.toList());
    }
    final lacak = RegExp(r'^/penjemputan/(\d+)/lokasi-bentor$').firstMatch(p);
    if (m == 'GET' && lacak != null) {
      final j = _jemput.where((x) => x['id'] == int.parse(lacak.group(1)!)).firstOrNull;
      final boleh = j != null &&
          (j['warga_id'] == saya || (user['role'] == 'bank_sampah' && j['bank_sampah_id'] == bankSaya));
      if (!boleh) return _gagal(404, 'Data tidak ditemukan.');
      final armada = j['armada_id'] == null ? null : _armada[j['armada_id']];
      final lokasi = j['status'] == 'menuju' ? (armada?['lokasi'] as Map?) : null;
      final tujuan = {'lat': j['lat'], 'lng': j['lng']};
      if (lokasi == null) {
        return _sukses('Lokasi bentor belum tersedia.', {
          'dibagikan': false,
          'status': j['status'],
          'sampai_at': j['sampai_at'],
          'tujuan': tujuan,
        });
      }
      return _sukses('Lokasi bentor berhasil dimuat.', {
        'dibagikan': true,
        'status': j['status'],
        'sampai_at': j['sampai_at'],
        'lat': lokasi['lat'],
        'lng': lokasi['lng'],
        'diperbarui_at': lokasi['at'],
        'basi': false,
        'tujuan': tujuan,
        'bentor': _users[armada!['driver_id']]!['name'],
        'bentor_foto_url': _users[armada['driver_id']]!['foto_url'],
        'plat_nomor': armada['plat_nomor'],
      });
    }
    // Chat warga dengan bentor per penjemputan
    final chatJemput = RegExp(r'^/penjemputan/(\d+)/pesan(/baca)?$').firstMatch(p);
    if (chatJemput != null) {
      final j = _jemput.where((x) => x['id'] == int.parse(chatJemput.group(1)!)).firstOrNull;
      final driverId = j == null || j['armada_id'] == null ? null : _armada[j['armada_id']]?['driver_id'];
      final peran = j == null
          ? null
          : j['warga_id'] == saya
              ? 'warga'
              : driverId == saya
                  ? 'bentor'
                  : user['role'] == 'bank_sampah' && j['bank_sampah_id'] == bankSaya
                      ? 'pengelola'
                      : null;
      if (j == null || peran == null) return _gagal(404, 'Data tidak ditemukan.');
      final terbuka = j['armada_id'] != null && const {'dijadwalkan', 'menuju', 'diambil'}.contains(j['status']);
      Map<String, dynamic> bentuk(Map<String, dynamic> x) => {...x, 'milik_saya': x['pengirim_id'] == saya};
      if (chatJemput.group(2) != null) {
        var jumlah = 0;
        for (final x in _pesanJemput.where((x) => x['penjemputan_id'] == j['id'] && x['pengirim_id'] != saya)) {
          if (x['dibaca'] != true) jumlah++;
          x['dibaca'] = true;
        }
        return _sukses('Pesan ditandai dibaca.', {'jumlah': jumlah});
      }
      if (m == 'GET') {
        final setelah = int.tryParse('${q['after_id'] ?? ''}') ?? 0;
        final lawanId = peran == 'warga' ? driverId : j['warga_id'];
        return _sukses('Pesan berhasil dimuat.', {
          'pesan': _pesanJemput.where((x) => x['penjemputan_id'] == j['id'] && (x['id'] as int) > setelah).map(bentuk).toList(),
          'bisa_kirim': peran != 'pengelola' && terbuka,
          'penjemputan': {'alamat': j['alamat'], 'status': j['status']},
          'lawan': lawanId == null
              ? null
              : {
                  'name': _users[lawanId]!['name'],
                  'peran': peran == 'warga' ? 'bentor' : 'warga',
                  'foto_url': _users[lawanId]!['foto_url'],
                },
        });
      }
      if (peran == 'pengelola') return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      if (!terbuka) return _gagal(422, 'Percakapan sudah ditutup karena penjemputan tidak berjalan.');
      final isi = '${d['isi'] ?? ''}'.trim();
      if (isi.isEmpty) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {'isi': ['Pesan wajib diisi.']});
      }
      final pesan = {
        'id': _idBaru,
        'penjemputan_id': j['id'],
        'pengirim_id': saya,
        'isi': isi,
        'dibaca': false,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      };
      _pesanJemput.add(pesan);
      final penerima = peran == 'warga' ? driverId : j['warga_id'];
      if (penerima != null) {
        _beritahu(penerima as int, 'pesan_jemput', 'Pesan dari ${user['name']}', isi, {'pesan_jemput': j['id'] as int});
      }
      return _sukses('Pesan terkirim.', bentuk(pesan), 201);
    }
    if (m == 'GET' && p == '/pemberitahuan') {
      final milik = _pemberitahuan.where((n) => n['user_id'] == saya).toList()
        ..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
      return _halaman('Pemberitahuan berhasil dimuat.', milik, o);
    }
    if (m == 'GET' && p == '/pemberitahuan/belum-dibaca') {
      return _sukses('Jumlah pemberitahuan belum dibaca.', {
        'jumlah': _pemberitahuan.where((n) => n['user_id'] == saya && n['dibaca'] != true).length,
      });
    }
    if (m == 'POST' && p == '/pemberitahuan/baca-semua') {
      final belum = _pemberitahuan.where((n) => n['user_id'] == saya && n['dibaca'] != true).toList();
      for (final n in belum) {
        n['dibaca'] = true;
      }
      return _sukses('Semua pemberitahuan ditandai dibaca.', {'jumlah': belum.length});
    }
    final bacaSatu = RegExp(r'^/pemberitahuan/(\d+)/baca$').firstMatch(p);
    if (m == 'POST' && bacaSatu != null) {
      final n = _pemberitahuan
          .where((n) => n['id'] == int.parse(bacaSatu.group(1)!) && n['user_id'] == saya)
          .firstOrNull;
      if (n == null) return _gagal(404, 'Data tidak ditemukan.');
      n['dibaca'] = true;
      return _sukses('Pemberitahuan ditandai dibaca.', n);
    }
    final hapusSesi = RegExp(r'^/me/perangkat/(\d+)$').firstMatch(p);
    if (m == 'DELETE' && hapusSesi != null) {
      final id = int.parse(hapusSesi.group(1)!);
      final milik = _token.keys
          .where((t) => _token[t] == saya && _sesi[t]?['id'] == id)
          .firstOrNull;
      if (milik == null) return _gagal(404, 'Data tidak ditemukan.');
      _token.remove(milik);
      return _sukses('Perangkat berhasil dikeluarkan.');
    }
    if (m == 'POST' && p == '/me/perangkat/keluar-lainnya') {
      final lain = _token.keys
          .where((t) => _token[t] == saya && t != token)
          .toList();
      lain.forEach(_token.remove);
      return _sukses('Perangkat lain berhasil dikeluarkan.', {
        'jumlah': lain.length,
      });
    }
    if (m == 'DELETE' && p == '/me') {
      if (user['role'] != 'warga') {
        return _gagal(
          403,
          'Akun petugas hanya bisa dihapus oleh pengelola bank sampah atau DLH.',
        );
      }
      if (d['password'] != _password[saya]) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'password': ['Password salah.'],
        });
      }
      final sisa = _saldo.entries
          .where((e) => e.key.startsWith('$saya:'))
          .fold<num>(0, (a, e) => a + e.value);
      if (sisa > 0) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'akun': [
            'Saldomu masih Rp ${sisa.round()}. Tarik saldo terlebih dahulu sebelum menghapus akun.',
          ],
        });
      }
      user
        ..['name'] = 'Warga terhapus'
        ..['email'] = 'terhapus-$saya@akun-terhapus.invalid'
        ..['phone'] = null
        ..['alamat'] = null
        ..['lat'] = null
        ..['lng'] = null
        ..['is_aktif'] = false;
      _token.removeWhere((_, id) => id == saya);
      return _sukses('Akunmu sudah dihapus.');
    }
    if (m == 'POST' && p == '/auth/logout') {
      _token.remove(token);
      return _sukses('Logout berhasil.');
    }
    if (m == 'GET' && p == '/me') {
      return _sukses('Data pengguna berhasil dimuat.', _userJson(saya));
    }
    if (m == 'PATCH' && p == '/me') {
      for (final k in ['name', 'phone', 'alamat', 'lat', 'lng']) {
        if (d.containsKey(k)) user[k] = d[k];
      }
      return _sukses('Profil berhasil diperbarui.', _userJson(saya));
    }
    if (p == '/me/foto') {
      if (m == 'DELETE') {
        user['foto_url'] = null;
        return _sukses('Foto profil dihapus.', _userJson(saya));
      }
      if (m == 'POST') {
        if (o.data is! FormData || (o.data as FormData).files.isEmpty) {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'foto': ['Foto wajib diisi.'],
          });
        }
        user['foto_url'] = _fotoPalsu('foto-profil');
        return _sukses('Foto profil diperbarui.', _userJson(saya));
      }
    }
    if (m == 'PUT' && p == '/me/password') {
      if (d['password_lama'] != _password[saya]) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'password_lama': ['Password lama salah.'],
        });
      }
      _password[saya] = '${d['password']}';
      user['harus_ganti_password'] = false;
      _token.removeWhere((t, id) => id == saya && t != token);
      return _sukses(
        'Password berhasil diubah. Perangkat lain telah dikeluarkan.',
      );
    }

    // --- umum ---
    if (m == 'GET' && p == '/jenis-sampah') {
      return _sukses(
        'Daftar jenis sampah berhasil dimuat.',
        _jenis.values.toList(),
      );
    }
    if (m == 'GET' && (p == '/bank-sampah' || p == '/bank-sampah/nearby')) {
      final kata = '${q['q'] ?? ''}'.toLowerCase();
      final daftar = _bank.values
          .where((b) => '${b['nama']}'.toLowerCase().contains(kata))
          .map((b) {
            if (p.endsWith('nearby')) {
              return {...b, 'jarak_km': (b['id'] as int) * 1.7};
            }
            return b;
          })
          .toList();
      return p.endsWith('nearby')
          ? _sukses('Bank sampah terdekat berhasil dimuat.', daftar)
          : _halaman('Daftar bank sampah berhasil dimuat.', daftar, o);
    }
    if (m == 'GET' && idDari(r'^/bank-sampah/(\d+)$') != null) {
      final id = idDari(r'^/bank-sampah/(\d+)$')!;
      final b = _bank[id];
      if (b == null) return _gagal(404, 'Data tidak ditemukan.');
      return _sukses('Detail bank sampah berhasil dimuat.', {
        ...b,
        'harga': _jenis.values
            .where((j) => _harga.containsKey('$id:${j['id']}'))
            .map(
              (j) => {
                'jenis_sampah_id': j['id'],
                'nama': j['nama'],
                'satuan': 'kg',
                'harga_per_kg': _harga['$id:${j['id']}'],
              },
            )
            .toList(),
      });
    }

    // --- warga ---
    if (p.startsWith('/warga/')) {
      if (user['role'] != 'warga') {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      return _warga(m, p, d, q, o, saya);
    }
    // --- bank sampah ---
    if (p.startsWith('/bs/')) {
      if (user['role'] != 'bank_sampah') {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      return _bs(m, p, d, q, o, saya, bankSaya!);
    }
    // --- bentor ---
    if (p.startsWith('/bentor/')) {
      if (user['role'] != 'bentor') {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      return _bentor(m, p, d, q, o, saya);
    }
    // --- preloved & chat ---
    if (p.startsWith('/preloved') || p.startsWith('/chat')) {
      if (user['role'] != 'warga') {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      return _preloved(m, p, d, q, o, saya);
    }

    return _gagal(404, 'Data tidak ditemukan.');
  }

  // --- preloved & chat (dibuat saat pertama dipakai) ---
  final _barang = <int, Map<String, dynamic>>{};
  final _chat = <int, Map<String, dynamic>>{};
  final _sudahMelapor = <String>{};
  final _berita = <Map<String, dynamic>>[
    {
      'id': 1,
      'judul': 'Warga dapat meminta penjemputan sampah lewat aplikasi',
      'ringkasan': 'Bank sampah menjadwalkan bentor untuk datang ke alamat warga.',
      'isi':
          'Warga mengajukan penjemputan dari aplikasi.\n\n## Cara mengajukan\n\nPilih bank sampah tujuan, lalu isi alamat.\n\n> Sampah ditimbang langsung di lokasi.',
      'kategori': 'kegiatan',
      'foto': null,
      'diterbitkan_at': '2026-11-02T08:00:00+07:00',
      'dibaca': 12,
    },
    {
      'id': 2,
      'judul': 'Cara menabung sampah di bank sampah terdekat',
      'ringkasan': 'Sampah ditimbang dan nilainya masuk ke saldo warga.',
      'isi': 'Saldo dapat ditarik dengan mengajukan penarikan.',
      'kategori': 'berita',
      'foto': null,
      'diterbitkan_at': '2026-11-01T08:00:00+07:00',
      'dibaca': 7,
    },
    {
      'id': 3,
      'judul': 'Donasi sampah tetap tercatat dalam kinerja bank sampah',
      'ringkasan': 'Sampah dapat didonasikan tanpa menambah saldo.',
      'isi': 'Beratnya tetap dihitung dalam kinerja bank sampah.',
      'kategori': 'pengumuman',
      'foto': null,
      'diterbitkan_at': '2026-10-31T08:00:00+07:00',
      'dibaca': 3,
    },
    {
      'id': 4,
      'judul': 'Barang bekas layak pakai bisa dijual lewat aplikasi warga',
      'ringkasan': 'Warga dapat memasang barang dan berbincang lewat chat.',
      'isi': 'Pembayaran dilakukan secara COD.',
      'kategori': 'berita',
      'foto': null,
      'diterbitkan_at': '2026-10-30T08:00:00+07:00',
      'dibaca': 5,
    },
  ];
  final _pesan = <Map<String, dynamic>>[];
  bool _prelovedSiap = false;

  void _isiPreloved() {
    if (_prelovedSiap) return;
    _prelovedSiap = true;
    void barang(
      int penjual,
      String judul,
      String kategori,
      double harga,
      String kec,
    ) {
      final id = _idBaru;
      _barang[id] = {
        'id': id,
        'penjual_id': penjual,
        'judul': judul,
        'deskripsi': 'Masih layak pakai, silakan tanya-tanya dulu.',
        'kategori': kategori,
        'kondisi': 'bekas_baik',
        'harga': harga,
        'kecamatan': kec,
        'foto': ['https://picsum.photos/seed/bs$id/600/600'],
        'status': 'tersedia',
        'created_at': _sekarang,
      };
    }

    barang(2, 'Sepeda anak 16 inci', 'Mainan', 250000, 'Tumijajar');
    barang(2, 'Meja belajar kayu', 'Perabot', 150000, 'Tulang Bawang Tengah');
    barang(
      1,
      'Tas anyaman plastik daur ulang',
      'Kerajinan Daur Ulang',
      35000,
      'Tulang Bawang Tengah',
    );
  }

  // Pasangan (id barang, id warga) yang disimpan ke favorit
  final _favorit = <(int, int)>{};

  Map<String, dynamic> _barangJson(Map<String, dynamic> b, int saya) {
    final penjual = _users[b['penjual_id']]!;
    return {
      ...b,
      'penjual': {'id': penjual['id'], 'name': penjual['name'], 'foto_url': penjual['foto_url']},
      'milik_saya': b['penjual_id'] == saya,
      'jumlah_favorit': _favorit.where((f) => f.$1 == b['id']).length,
      'difavoritkan': _favorit.contains((b['id'] as int, saya)),
    };
  }

  Map<String, dynamic> _pesanJson(Map<String, dynamic> p, int saya) => {
    ...p,
    'milik_saya': p['pengirim_id'] == saya,
  };

  Map<String, dynamic> _chatJson(Map<String, dynamic> c, int saya) {
    final b = _barang[c['preloved_item_id']]!;
    final penjual = c['penjual_id'] == saya;
    final lawan = _users[penjual ? c['pembeli_id'] : c['penjual_id']]!;
    final daftar = _pesan.where((p) => p['percakapan_id'] == c['id']).toList();
    return {
      'id': c['id'],
      'peran_saya': penjual ? 'penjual' : 'pembeli',
      'barang': {
        'id': b['id'],
        'judul': b['judul'],
        'harga': b['harga'],
        'status': b['status'],
        'foto': (b['foto'] as List).firstOrNull,
      },
      'lawan_bicara': {'id': lawan['id'], 'name': lawan['name'], 'foto_url': lawan['foto_url']},
      'pesan_terakhir': daftar.isEmpty ? null : _pesanJson(daftar.last, saya),
      'unread_count': daftar
          .where((p) => p['pengirim_id'] != saya && p['dibaca_at'] == null)
          .length,
      'last_message_at': c['last_message_at'],
      'created_at': c['created_at'],
    };
  }

  (int, Map<String, dynamic>) _preloved(
    String m,
    String p,
    Map<String, dynamic> d,
    Map<String, dynamic> q,
    RequestOptions o,
    int saya,
  ) {
    _isiPreloved();
    final fotoBaru = o.data is FormData ? (o.data as FormData).files.length : 0;

    if (m == 'GET' && p == '/preloved') {
      final kata = '${q['q'] ?? ''}'.toLowerCase();
      final daftar = _barang.values.where(
        (b) =>
            b['status'] == 'tersedia' &&
            '${b['judul']}'.toLowerCase().contains(kata) &&
            (q['kategori'] == null || b['kategori'] == q['kategori']) &&
            (q['kecamatan'] == null || b['kecamatan'] == q['kecamatan']) &&
            (q['kondisi'] == null || b['kondisi'] == q['kondisi']),
      ).toList().reversed.toList();
      if (q['urut'] == 'termurah' || q['urut'] == 'termahal') {
        daftar.sort((a, b) => (a['harga'] as num).compareTo(b['harga'] as num));
      }
      return _halaman(
        'Daftar barang berhasil dimuat.',
        (q['urut'] == 'termahal' ? daftar.reversed : daftar).map((b) => _barangJson(b, saya)).toList(),
        o,
      );
    }
    if (m == 'GET' && p == '/preloved/favorit') {
      return _halaman(
        'Barang favorit berhasil dimuat.',
        [
          for (final f in _favorit.toList().reversed)
            if (f.$2 == saya && _barang[f.$1] != null && _barang[f.$1]!['status'] != 'disembunyikan') _barangJson(_barang[f.$1]!, saya),
        ],
        o,
      );
    }
    if (m == 'GET' && p == '/preloved/saya') {
      return _halaman(
        'Barangmu berhasil dimuat.',
        _barang.values
            .where((b) => b['penjual_id'] == saya)
            .map((b) => _barangJson(b, saya))
            .toList(),
        o,
      );
    }
    if (m == 'POST' && p == '/preloved') {
      final id = _idBaru;
      _barang[id] = {
        'id': id,
        'penjual_id': saya,
        'judul': d['judul'],
        'deskripsi': d['deskripsi'],
        'kategori': d['kategori'],
        'kondisi': d['kondisi'],
        'harga': double.tryParse('${d['harga']}') ?? 0,
        'kecamatan': d['kecamatan'],
        'foto': [
          for (var i = 0; i < fotoBaru; i++)
            'https://picsum.photos/seed/bs$id-$i/600/600',
        ],
        'status': 'tersedia',
        'created_at': _sekarang,
      };
      return _sukses(
        'Barang berhasil dipasang.',
        _barangJson(_barang[id]!, saya),
        201,
      );
    }

    final mBarang = RegExp(r'^/preloved/(\d+)(/\w+)?$').firstMatch(p);
    if (mBarang != null) {
      final b = _barang[int.parse(mBarang.group(1)!)];
      final aksi = mBarang.group(2);
      if (b == null ||
          (b['status'] == 'disembunyikan' && b['penjual_id'] != saya)) {
        return _gagal(404, 'Data tidak ditemukan.');
      }
      final milik = b['penjual_id'] == saya;

      if (aksi == null && m == 'GET') {
        return _sukses('Detail barang berhasil dimuat.', _barangJson(b, saya));
      }
      if (aksi == '/favorit') {
        if (m == 'DELETE') {
          _favorit.remove((b['id'] as int, saya));
          return _sukses('Barang dihapus dari favorit.', _barangJson(b, saya));
        }
        if (milik) return _gagal(422, 'Kamu tidak bisa memfavoritkan barang sendiri.');
        if (b['status'] != 'tersedia') return _gagal(422, 'Barang ini sudah tidak tersedia.');
        _favorit.add((b['id'] as int, saya));
        return _sukses('Barang disimpan ke favorit.', _barangJson(b, saya));
      }
      if (aksi == null && (m == 'PATCH' || m == 'POST' || m == 'DELETE')) {
        if (!milik) {
          return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
        }
        if (m == 'DELETE') {
          _barang.remove(b['id']);
          return _sukses('Barang berhasil dihapus.');
        }
        for (final k in [
          'judul',
          'deskripsi',
          'kategori',
          'kondisi',
          'kecamatan',
        ]) {
          if (d.containsKey(k)) b[k] = d[k];
        }
        if (d.containsKey('harga')) {
          b['harga'] = double.tryParse('${d['harga']}') ?? b['harga'];
        }
        if (fotoBaru > 0) {
          b['foto'] = [
            for (var i = 0; i < fotoBaru; i++)
              'https://picsum.photos/seed/bs${b['id']}-u$i/600/600',
          ];
        }
        return _sukses('Barang berhasil diperbarui.', _barangJson(b, saya));
      }
      if (aksi == '/terjual') {
        if (!milik) {
          return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
        }
        if (b['status'] != 'tersedia') {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'status': ['Barang tidak bisa ditandai terjual.'],
          });
        }
        b['status'] = 'terjual';
        return _sukses('Barang ditandai terjual.', _barangJson(b, saya));
      }
      if (aksi == '/lapor') {
        if (milik) {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'alasan': ['Kamu tidak bisa melaporkan barang sendiri.'],
          });
        }
        if (!_sudahMelapor.add('${b['id']}:$saya')) {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'alasan': ['Kamu sudah melaporkan barang ini.'],
          });
        }
        return _sukses(
          'Laporan terkirim. Terima kasih, DLH akan meninjau barang ini.',
          null,
          201,
        );
      }
      if (aksi == '/chat') {
        if (milik) {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'preloved_item_id': ['Kamu tidak bisa chat dengan barang sendiri.'],
          });
        }
        final ada = _chat.values
            .where(
              (c) =>
                  c['preloved_item_id'] == b['id'] && c['pembeli_id'] == saya,
            )
            .firstOrNull;
        if (ada != null) {
          return _sukses('Percakapan siap.', _chatJson(ada, saya));
        }
        final id = _idBaru;
        _chat[id] = {
          'id': id,
          'preloved_item_id': b['id'],
          'pembeli_id': saya,
          'penjual_id': b['penjual_id'],
          'last_message_at': null,
          'created_at': _sekarang,
        };
        return _sukses('Percakapan siap.', _chatJson(_chat[id]!, saya), 201);
      }
    }

    if (m == 'GET' && p == '/chat') {
      final daftar =
          _chat.values
              .where(
                (c) =>
                    (c['pembeli_id'] == saya || c['penjual_id'] == saya) &&
                    c['last_message_at'] != null,
              )
              .toList()
            ..sort(
              (a, b) => '${b['last_message_at']}'.compareTo(
                '${a['last_message_at']}',
              ),
            );
      return _halaman(
        'Daftar chat berhasil dimuat.',
        daftar.map((c) => _chatJson(c, saya)).toList(),
        o,
      );
    }
    final mChat = RegExp(r'^/chat/(\d+)/(pesan|baca)$').firstMatch(p);
    if (mChat != null) {
      final c = _chat[int.parse(mChat.group(1)!)];
      if (c == null) return _gagal(404, 'Data tidak ditemukan.');
      if (c['pembeli_id'] != saya && c['penjual_id'] != saya) {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      final milikChat = _pesan.where((x) => x['percakapan_id'] == c['id']);

      if (mChat.group(2) == 'baca') {
        var jumlah = 0;
        for (final x in milikChat.where(
          (x) => x['pengirim_id'] != saya && x['dibaca_at'] == null,
        )) {
          x['dibaca_at'] = _sekarang;
          jumlah++;
        }
        return _sukses('Pesan ditandai dibaca.', {'jumlah': jumlah});
      }
      if (m == 'GET') {
        final after = int.tryParse('${q['after_id'] ?? ''}');
        final daftar = after == null
            ? milikChat.toList().reversed.take(50).toList().reversed
            : milikChat.where((x) => (x['id'] as int) > after).take(50);
        return _sukses(
          'Pesan berhasil dimuat.',
          daftar.map((x) => _pesanJson(x, saya)).toList(),
        );
      }
      final pesan = {
        'id': _idBaru,
        'percakapan_id': c['id'],
        'pengirim_id': saya,
        'isi': d['isi'],
        'tawaran_harga': d['tawaran_harga'] == null
            ? null
            : (d['tawaran_harga'] as num).toDouble(),
        'dibaca_at': null,
        'created_at': _sekarang,
      };
      _pesan.add(pesan);
      c['last_message_at'] = _sekarang;
      // Lawan bicara palsu membalas tawaran agar polling terlihat bekerja di mode mock
      if (pesan['tawaran_harga'] != null) {
        _pesan.add({
          'id': _idBaru,
          'percakapan_id': c['id'],
          'pengirim_id': c['penjual_id'] == saya
              ? c['pembeli_id']
              : c['penjual_id'],
          'isi': 'Tawaran diterima, kapan bisa COD?',
          'tawaran_harga': null,
          'dibaca_at': null,
          'created_at': _sekarang,
        });
      }
      return _sukses('Pesan terkirim.', _pesanJson(pesan, saya), 201);
    }

    return _gagal(404, 'Data tidak ditemukan.');
  }

  Map<String, dynamic> _login(int id, {String perangkat = 'android'}) {
    final token = 'mock-$_idBaru';
    _token[token] = id;
    _sesi[token] = {
      'id': _idBaru,
      'nama': perangkat,
      'dibuat_at': DateTime.now().toIso8601String(),
    };
    return {
      'user': _userJson(id),
      'token': token,
      'token_type': 'Bearer',
      'expires_at': null,
    };
  }

  (int, Map<String, dynamic>) _warga(
    String m,
    String p,
    Map<String, dynamic> d,
    Map<String, dynamic> q,
    RequestOptions o,
    int saya,
  ) {
    if (m == 'GET' && p == '/warga/saldo') {
      final daftar = _saldo.entries
          .where((e) => e.key.startsWith('$saya:'))
          .map((e) {
            final bankId = int.parse(e.key.split(':')[1]);
            return {
              'bank_sampah_id': bankId,
              'bank_sampah': _ringkasBank(bankId),
              'saldo': e.value,
              'updated_at': _sekarang,
            };
          })
          .toList();
      final total = daftar.fold<double>(
        0,
        (s, e) => s + (e['saldo'] as double),
      );
      return _sukses('Saldo berhasil dimuat.', {
        'total_saldo': total,
        'daftar': daftar,
      });
    }
    if (m == 'GET' && p == '/warga/setoran') {
      final bankId = int.tryParse('${q['bank_sampah_id'] ?? ''}');
      return _halaman(
        'Riwayat setoran berhasil dimuat.',
        _setoran.reversed
            .where(
              (s) =>
                  s['warga_id'] == saya &&
                  (bankId == null || s['bank_sampah_id'] == bankId),
            )
            .toList(),
        o,
      );
    }
    if (m == 'GET' && p == '/warga/penjemputan') {
      return _halaman(
        'Daftar penjemputan berhasil dimuat.',
        _jemput.reversed
            .where((j) => j['warga_id'] == saya)
            .map((j) => {
                  ..._jemputLengkap(j),
                  'pesan_belum_dibaca': _pesanJemput
                      .where((x) => x['penjemputan_id'] == j['id'] && x['pengirim_id'] != saya && x['dibaca'] != true)
                      .length,
                  'pesan_terakhir': _pesanTerakhir(j['id'] as int, saya),
                })
            .toList(),
        o,
      );
    }
    if (m == 'POST' && p == '/warga/penjemputan') {
      final j =
          _jemputJson(
              _idBaru,
              saya,
              int.parse('${d['bank_sampah_id']}'),
              'diajukan',
            )
            ..['alamat'] = d['alamat']
            ..['lat'] = double.tryParse('${d['lat']}') ?? 0
            ..['lng'] = double.tryParse('${d['lng']}') ?? 0
            ..['perkiraan_kg'] = double.tryParse('${d['perkiraan_kg'] ?? ''}')
            ..['catatan'] = d['catatan'];
      _jemput.add(j);
      return _sukses(
        'Permintaan jemput berhasil diajukan.',
        _jemputLengkap(j),
        201,
      );
    }
    if (m == 'GET' && p == '/warga/pencapaian') {
      final milik = _setoran.where((s) => s['warga_id'] == saya && s['dibatalkan_at'] == null).toList();
      double kgDari(Iterable<Map<String, dynamic>> xs) => xs.fold<double>(0, (a, x) => a + (x['total_kg'] as num).toDouble());
      final donasi = milik.where((s) => s['tipe'] == 'donasi');
      final totalKg = kgDari(milik);
      Map<String, dynamic> lencana(String kode, String judul, String ket, num nilai, num target) =>
          {'kode': kode, 'judul': judul, 'keterangan': ket, 'tercapai': nilai >= target, 'progres': (nilai / target).clamp(0, 1)};
      return _sukses('Pencapaian berhasil dimuat.', {
        'jumlah_setor': milik.length,
        'total_kg': totalKg,
        'kg_bulan_ini': totalKg,
        'jumlah_donasi': donasi.length,
        'kg_donasi': kgDari(donasi),
        'jemput_selesai': _jemput.where((j) => j['warga_id'] == saya && j['status'] == 'selesai').length,
        'lencana': [
          lencana('setor_pertama', 'Langkah pertama', 'Menyetor sampah pertama kali', milik.length, 1),
          lencana('setor_10', 'Penabung rajin', 'Menyetor 10 kali', milik.length, 10),
          lencana('kg_10', 'Sepuluh kilo', 'Total setoran 10 kg', totalKg, 10),
          lencana('donasi_pertama', 'Berbagi', 'Mendonasikan sampah ke bank sampah', donasi.length, 1),
        ],
      });
    }
    final nilai = RegExp(r'^/warga/penjemputan/(\d+)/nilai$').firstMatch(p);
    if (m == 'POST' && nilai != null) {
      final j = _jemput.where((j) => j['id'] == int.parse(nilai.group(1)!) && j['warga_id'] == saya).firstOrNull;
      if (j == null) return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      if (j['status'] != 'selesai' || j['penilaian'] != null) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'rating': [j['penilaian'] != null ? 'Penjemputan ini sudah kamu nilai.' : 'Penjemputan hanya bisa dinilai setelah selesai.'],
        });
      }
      j['penilaian'] = {'rating': d['rating'], 'ulasan': d['ulasan'], 'at': _sekarang};
      return _sukses('Terima kasih atas penilaianmu.', _jemputLengkap(j));
    }
    final batal = RegExp(r'^/warga/penjemputan/(\d+)/batal$').firstMatch(p);
    if (m == 'POST' && batal != null) {
      final j = _jemput
          .where(
            (j) =>
                j['id'] == int.parse(batal.group(1)!) && j['warga_id'] == saya,
          )
          .firstOrNull;
      if (j == null) {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      if (j['status'] != 'diajukan') {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'status': [
            'Penjemputan berstatus ${j['status']} tidak bisa diubah menjadi dibatalkan.',
          ],
        });
      }
      j['status'] = 'dibatalkan';
      return _sukses('Permintaan jemput dibatalkan.', _jemputLengkap(j));
    }
    if (m == 'GET' && p == '/warga/penarikan') {
      return _halaman(
        'Riwayat penarikan berhasil dimuat.',
        _tarik.reversed
            .where((t) => t['warga_id'] == saya)
            .map(
              (t) => {
                ...t,
                'bank_sampah': _ringkasBank(t['bank_sampah_id'] as int),
              },
            )
            .toList(),
        o,
      );
    }
    if (m == 'POST' && p == '/warga/penarikan') {
      if (d['password'] != _password[saya]) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'password': ['Password salah.'],
        });
      }
      final bankId = int.parse('${d['bank_sampah_id']}');
      final jumlah = double.tryParse('${d['jumlah']}') ?? 0;
      final saldo = _saldo['$saya:$bankId'] ?? 0;
      if (jumlah > saldo) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'jumlah': ['Saldo tidak mencukupi.'],
        });
      }
      if (_tarik.any(
        (t) =>
            t['warga_id'] == saya &&
            t['bank_sampah_id'] == bankId &&
            t['status'] == 'diajukan',
      )) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'jumlah': [
            'Masih ada penarikan yang menunggu persetujuan di bank sampah ini.',
          ],
        });
      }
      final t = {
        'id': _idBaru,
        'warga_id': saya,
        'bank_sampah_id': bankId,
        'jumlah': jumlah,
        'status': 'diajukan',
        'catatan': d['catatan'],
        'created_at': _sekarang,
      };
      _tarik.add(t);
      return _sukses(
        'Penarikan berhasil diajukan dan menunggu persetujuan bank sampah.',
        {...t, 'bank_sampah': _ringkasBank(bankId)},
        201,
      );
    }
    return _gagal(404, 'Data tidak ditemukan.');
  }

  (int, Map<String, dynamic>) _bs(
    String m,
    String p,
    Map<String, dynamic> d,
    Map<String, dynamic> q,
    RequestOptions o,
    int saya,
    int bank,
  ) {
    if (m == 'GET' && p == '/bs/dashboard') {
      final milik = _setoran.where((s) => s['bank_sampah_id'] == bank);
      Map<String, dynamic> ringkas() => {
        'jumlah_setoran': milik.length,
        'total_kg': milik.fold<double>(
          0,
          (s, e) => s + (e['total_kg'] as double),
        ),
        'kg_donasi': milik
            .where((e) => e['tipe'] == 'donasi')
            .fold<double>(0, (s, e) => s + (e['total_kg'] as double)),
        'total_nilai': milik.fold<double>(
          0,
          (s, e) => s + (e['total_nilai'] as double),
        ),
      };
      final tarik = _tarik.where(
        (t) => t['bank_sampah_id'] == bank && t['status'] == 'diajukan',
      );
      final saldo = _saldo.entries.where((e) => e.key.endsWith(':$bank'));
      return _sukses('Ringkasan bank sampah berhasil dimuat.', {
        'hari_ini': ringkas(),
        'bulan_ini': ringkas(),
        'penjemputan': {
          'diajukan': _jemput
              .where(
                (j) => j['bank_sampah_id'] == bank && j['status'] == 'diajukan',
              )
              .length,
          'berjalan': _jemput
              .where(
                (j) =>
                    j['bank_sampah_id'] == bank &&
                    ['dijadwalkan', 'menuju', 'diambil'].contains(j['status']),
              )
              .length,
        },
        'penarikan_diajukan': {
          'jumlah': tarik.length,
          'total': tarik.fold<double>(0, (s, t) => s + (t['jumlah'] as double)),
        },
        'nasabah': {
          'jumlah': saldo.length,
          'total_saldo': saldo.fold<double>(0, (s, e) => s + e.value),
        },
      });
    }
    if (p == '/bs/harga') {
      if (m == 'PUT') {
        for (final h in (d['harga'] as List)) {
          _harga['$bank:${h['jenis_sampah_id']}'] = (h['harga_per_kg'] as num)
              .toDouble();
        }
      }
      return _sukses(
        m == 'PUT'
            ? 'Harga berhasil disimpan.'
            : 'Daftar harga berhasil dimuat.',
        _jenis.values
            .map(
              (j) => {
                'jenis_sampah_id': j['id'],
                'nama': j['nama'],
                'satuan': 'kg',
                'harga_per_kg': _harga['$bank:${j['id']}'],
              },
            )
            .toList(),
      );
    }
    if (m == 'GET' && p == '/bs/nasabah') {
      final kata = '${q['q'] ?? ''}'.toLowerCase();
      final daftar = _users.values
          .where((u) => u['role'] == 'warga')
          .where(
            (u) => kata.isEmpty
                ? _saldo.containsKey('${u['id']}:$bank')
                : '${u['name']} ${u['phone']} ${u['email']}'
                      .toLowerCase()
                      .contains(kata),
          )
          .map(
            (u) => {
              'id': u['id'],
              'name': u['name'],
              'email': u['email'],
              'phone': u['phone'],
              'alamat': u['alamat'],
              'foto_url': u['foto_url'],
              'saldo': _saldo['${u['id']}:$bank'] ?? 0,
              'sudah_nasabah': _saldo.containsKey('${u['id']}:$bank'),
            },
          )
          .toList();
      return _halaman('Daftar warga berhasil dimuat.', daftar, o);
    }
    if (m == 'GET' && p == '/bs/setoran') {
      final cocok = _setoran.reversed.where((s) {
        // Tanggal saringan dibandingkan dengan tanggal lokal, seperti WIB di server
        final tanggal = DateTime.parse(s['created_at'] as String).toLocal().toIso8601String().substring(0, 10);
        return s['bank_sampah_id'] == bank &&
            (q['tipe'] == null || s['tipe'] == q['tipe']) &&
            (q['dari'] == null || tanggal.compareTo('${q['dari']}') >= 0) &&
            (q['sampai'] == null || tanggal.compareTo('${q['sampai']}') <= 0);
      }).toList();
      // Ringkasan hanya menghitung setoran yang berlaku, seperti server
      final berlaku = cocok.where((s) => s['dibatalkan_at'] == null);
      double jumlahkan(Iterable<Map<String, dynamic>> d, String k) => d.fold<double>(0, (a, s) => a + (s[k] as num));
      final (kode, isi) = _halaman('Riwayat setoran berhasil dimuat.', cocok, o);
      return (
        kode,
        {
          ...isi,
          'ringkasan': {
            'jumlah': berlaku.length,
            'total_kg': jumlahkan(berlaku, 'total_kg'),
            'kg_donasi': jumlahkan(berlaku.where((s) => s['tipe'] == 'donasi'), 'total_kg'),
            'total_nilai': jumlahkan(berlaku, 'total_nilai'),
          },
        },
      );
    }
    final batalSetoran = RegExp(r'^/bs/setoran/(\d+)/batal$').firstMatch(p);
    if (m == 'POST' && batalSetoran != null) {
      final s = _setoran
          .where(
            (s) =>
                s['id'] == int.parse(batalSetoran.group(1)!) &&
                s['bank_sampah_id'] == bank,
          )
          .firstOrNull;
      if (s == null) return _gagal(404, 'Data tidak ditemukan.');
      if (s['dibatalkan_at'] != null) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'alasan': ['Setoran ini sudah dibatalkan.'],
        });
      }
      final kunci = '${s['warga_id']}:$bank';
      final nilai = s['total_nilai'] as double;
      if (nilai > (_saldo[kunci] ?? 0)) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'alasan': [
            'Saldo warga kurang dari nilai setoran ini. Selesaikan langsung dengan warga.',
          ],
        });
      }
      _saldo[kunci] = (_saldo[kunci] ?? 0) - nilai;
      s['dibatalkan_at'] = DateTime.now().toIso8601String();
      s['alasan_batal'] = d['alasan'];
      return _sukses('Setoran berhasil dibatalkan.', s);
    }
    if (m == 'POST' && p == '/bs/setoran') {
      final requestId = d['request_id'] as String?;
      final requestKey = '$saya:${requestId?.toLowerCase()}';
      final normalizedItems =
          [
            for (final i in d['items'] as List)
              {
                'jenis_sampah_id': i['jenis_sampah_id'],
                'berat_sen': ((i['berat_kg'] as num) * 100).round(),
              },
          ]..sort(
            (a, b) => (a['jenis_sampah_id'] as int).compareTo(
              b['jenis_sampah_id'] as int,
            ),
          );
      final fingerprint = jsonEncode({
        'warga_id': d['warga_id'],
        'tipe': d['tipe'],
        'items': normalizedItems,
        'penjemputan_id': d['penjemputan_id'],
        'catatan': d['catatan'],
      });
      final lama = requestId == null ? null : _permintaanSetoran[requestKey];
      if (lama != null) {
        if (lama.$1 != fingerprint) {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'request_id': [
              'Permintaan ini sudah diproses dengan rincian berbeda. Periksa riwayat setoran.',
            ],
          });
        }
        return _sukses(
          d['tipe'] == 'donasi'
              ? 'Donasi sampah berhasil dicatat.'
              : 'Setoran berhasil dicatat.',
          lama.$2,
          201,
        );
      }
      final wargaId = d['warga_id'] as int;
      final tipe = '${d['tipe']}';
      final items = <(int, double, double)>[];
      for (final i in (d['items'] as List)) {
        final jenisId = i['jenis_sampah_id'] as int;
        final harga = _harga['$bank:$jenisId'];
        if (tipe == 'jual' && harga == null) {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'items.0.jenis_sampah_id': [
              'Harga ${_jenis[jenisId]!['nama']} belum diatur di bank sampah ini.',
            ],
          });
        }
        items.add((
          jenisId,
          (i['berat_kg'] as num).toDouble(),
          tipe == 'jual' ? harga! : 0,
        ));
      }
      final jemputId = d['penjemputan_id'] as int?;
      if (jemputId != null) {
        final j = _jemput.firstWhere((j) => j['id'] == jemputId);
        if (j['status'] != 'diambil') {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'penjemputan_id': [
              'Setoran hanya bisa dicatat untuk penjemputan berstatus diambil.',
            ],
          });
        }
        j['status'] = 'selesai';
        j['selesai_at'] = DateTime.now().toUtc().toIso8601String();
        _armada[j['armada_id']]?['status'] = 'siaga';
      }
      final s = _setoranJson(
        _idBaru,
        wargaId,
        bank,
        tipe,
        items,
        saya,
        jemputId,
      );
      _setoran.add(s);
      final kunci = '$wargaId:$bank';
      _saldo[kunci] = (_saldo[kunci] ?? 0) + (s['total_nilai'] as double);
      final hasil = {'setoran': s, 'saldo_sekarang': _saldo[kunci]};
      if (requestId != null) {
        _permintaanSetoran[requestKey] = (
          fingerprint,
          (jsonDecode(jsonEncode(hasil)) as Map).cast<String, dynamic>(),
        );
      }
      return _sukses(
        tipe == 'donasi'
            ? 'Donasi sampah berhasil dicatat.'
            : 'Setoran berhasil dicatat.',
        hasil,
        201,
      );
    }
    if (m == 'GET' && p == '/bs/penjemputan') {
      final status = '${q['status'] ?? ''}'
          .split(',')
          .where((s) => s.isNotEmpty)
          .toSet();
      return _halaman(
        'Daftar penjemputan berhasil dimuat.',
        _jemput.reversed
            .where(
              (j) =>
                  j['bank_sampah_id'] == bank &&
                  (status.isEmpty || status.contains(j['status'])),
            )
            .map(_jemputLengkap)
            .toList(),
        o,
      );
    }
    final ubahJemput = RegExp(r'^/bs/penjemputan/(\d+)$').firstMatch(p);
    if (m == 'PATCH' && ubahJemput != null) {
      final j = _jemput.firstWhere(
        (j) => j['id'] == int.parse(ubahJemput.group(1)!),
      );
      if (d['aksi'] == 'jadwal_ulang' || d['aksi'] == 'batalkan') {
        if (j['status'] != 'dijadwalkan') {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'status': ['Hanya penjemputan yang belum berangkat yang bisa diubah.'],
          });
        }
        if (d['aksi'] == 'jadwal_ulang') {
          // Bentor baru harus menerima tugas ini sendiri
          if (j['armada_id'] != d['armada_id']) j['diterima_at'] = null;
          j
            ..['armada_id'] = d['armada_id']
            ..['jadwal_at'] = d['jadwal_at'];
          return _sukses('Jadwal penjemputan diperbarui.', _jemputLengkap(j));
        }
        j
          ..['status'] = 'ditolak'
          ..['alasan_tolak'] = d['alasan'];
        return _sukses('Penjemputan dibatalkan.', _jemputLengkap(j));
      }
      if (j['status'] != 'diajukan') {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'status': [
            'Penjemputan berstatus ${j['status']} tidak bisa diproses lagi.',
          ],
        });
      }
      if (d['aksi'] == 'jadwalkan') {
        j
          ..['status'] = 'dijadwalkan'
          ..['armada_id'] = d['armada_id']
          ..['jadwal_at'] = d['jadwal_at']
          ..['dijadwalkan_at'] = _sekarang;
      } else {
        j
          ..['status'] = 'ditolak'
          ..['alasan_tolak'] = d['alasan'];
      }
      return _sukses(
        d['aksi'] == 'jadwalkan'
            ? 'Penjemputan berhasil dijadwalkan.'
            : 'Penjemputan ditolak.',
        _jemputLengkap(j),
      );
    }
    // Kinerja tiap bentor bank ini dalam satu bulan, urut dari yang paling banyak menjemput
    if (m == 'GET' && p == '/bs/kinerja-bentor') {
      final kini = DateTime.now();
      final bulan = (q['bulan'] as String?) ?? '${kini.year}-${'${kini.month}'.padLeft(2, '0')}';
      final daftar = [
        for (final a in _armada.values.where((a) => a['bank_sampah_id'] == bank))
          {
            'armada_id': a['id'],
            'plat_nomor': a['plat_nomor'],
            'status': a['status'],
            'driver': {'id': a['driver_id'], 'name': _users[a['driver_id']]!['name'], 'foto_url': _users[a['driver_id']]!['foto_url']},
            ..._kinerjaMock(a['id'] as int, (t) => '${t.year}-${'${t.month}'.padLeft(2, '0')}' == bulan),
          },
      ]..sort((a, b) => (b['jemput_selesai'] as int).compareTo(a['jemput_selesai'] as int));
      return _sukses('Kinerja bentor berhasil dimuat.', {'bulan': bulan, 'toleransi_tepat_waktu_menit': 15, 'bentor': daftar});
    }
    if (m == 'GET' && p == '/bs/armada') {
      final punyaArmada = _armada.values.map((a) => a['driver_id']).toSet();
      final kini = DateTime.now();
      return _sukses('Daftar armada berhasil dimuat.', {
        'armada': _armada.values.where((a) => a['bank_sampah_id'] == bank).map((a) {
          final hari = _kinerjaMock(a['id'] as int, (t) => t.year == kini.year && t.month == kini.month && t.day == kini.day);
          final bulan = _kinerjaMock(a['id'] as int, (t) => t.year == kini.year && t.month == kini.month);
          final lokasi = a['lokasi'] as Map?;
          return {
            ..._armadaJson(a),
            'lokasi': lokasi == null
                ? null
                : {
                    'lat': lokasi['lat'],
                    'lng': lokasi['lng'],
                    'diperbarui_at': lokasi['at'],
                    'basi': DateTime.now().difference(DateTime.parse(lokasi['at'] as String)) > const Duration(minutes: 5),
                  },
            'hari_ini': {'jemput_selesai': hari['jemput_selesai'], 'total_kg': hari['total_kg']},
            'rata2_rating': bulan['rata2_rating'],
            'jumlah_rating': bulan['jumlah_rating'],
          };
        }).toList(),
        'bentor_tanpa_armada': _users.values
            .where(
              (u) =>
                  u['role'] == 'bentor' &&
                  u['bank_sampah_id'] == bank &&
                  !punyaArmada.contains(u['id']),
            )
            .toList(),
      });
    }
    if (m == 'POST' && p == '/bs/armada') {
      final a = {
        'id': _idBaru,
        'bank_sampah_id': bank,
        'driver_id': d['driver_id'],
        'plat_nomor': d['plat_nomor'],
        'kapasitas_kg': d['kapasitas_kg'],
        'status': 'siaga',
      };
      _armada[a['id'] as int] = a;
      return _sukses('Armada berhasil ditambahkan.', _armadaJson(a), 201);
    }
    final ubahArmada = RegExp(r'^/bs/armada/(\d+)$').firstMatch(p);
    if (m == 'PATCH' && ubahArmada != null) {
      final a = _armada[int.parse(ubahArmada.group(1)!)]!;
      a.addAll(d);
      return _sukses('Armada berhasil diperbarui.', _armadaJson(a));
    }
    if (m == 'POST' && p == '/bs/bentor') {
      final id = _idBaru;
      _userBaru(
        id,
        '${d['name']}',
        '${d['email']}',
        'bentor',
        bank,
        '${d['phone']}',
      );
      Map<String, dynamic>? armada;
      if ('${d['plat_nomor'] ?? ''}'.isNotEmpty) {
        armada = {
          'id': _idBaru,
          'bank_sampah_id': bank,
          'driver_id': id,
          'plat_nomor': d['plat_nomor'],
          'kapasitas_kg': d['kapasitas_kg'],
          'status': 'siaga',
        };
        _armada[armada['id'] as int] = armada;
      }
      return _sukses('Akun bentor berhasil dibuat.', {
        'bentor': _userJson(id),
        'armada': armada == null ? null : _armadaJson(armada),
      }, 201);
    }
    final reset = RegExp(
      r'^/bs/(nasabah|bentor)/(\d+)/reset-password$',
    ).firstMatch(p);
    if (m == 'POST' && reset != null) {
      final id = int.parse(reset.group(2)!);
      final target = _users[id];
      if (reset.group(1) == 'nasabah') {
        if (target == null ||
            target['role'] != 'warga' ||
            !_saldo.containsKey('$id:$bank')) {
          return _gagal(404, 'Data tidak ditemukan.');
        }
      } else if (target == null ||
          target['role'] != 'bentor' ||
          target['bank_sampah_id'] != bank) {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      const sandi = 'sementara8';
      _password[id] = sandi;
      target['harus_ganti_password'] = true;
      _token.removeWhere((_, pemilik) => pemilik == id);
      return _sukses(
        'Password sementara dibuat. Berikan langsung kepada pemilik akun.',
        {
          'user': {'id': id, 'name': target['name']},
          'password_sementara': sandi,
        },
      );
    }
    final statusBentor = RegExp(r'^/bs/bentor/(\d+)/status$').firstMatch(p);
    if (m == 'PATCH' && statusBentor != null) {
      final target = _users[int.parse(statusBentor.group(1)!)];
      if (target == null ||
          target['role'] != 'bentor' ||
          target['bank_sampah_id'] != bank) {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      final aktif = d['is_aktif'] == true;
      target['is_aktif'] = aktif;
      if (!aktif) {
        _token.removeWhere((_, id) => id == target['id']);
        _armada.values
            .where((a) => a['driver_id'] == target['id'])
            .forEach((a) => a['status'] = 'nonaktif');
      }
      return _sukses(
        aktif
            ? 'Akun bentor diaktifkan.'
            : 'Akun bentor dinonaktifkan dan dikeluarkan dari semua perangkat.',
        _userJson(target['id'] as int),
      );
    }
    if (m == 'GET' && p == '/bs/penarikan') {
      final status = q['status'];
      return _halaman(
        'Daftar penarikan berhasil dimuat.',
        _tarik.reversed
            .where(
              (t) =>
                  t['bank_sampah_id'] == bank &&
                  (status == null || t['status'] == status),
            )
            .map((t) {
              final w = _users[t['warga_id']]!;
              return {
                ...t,
                'warga': {
                  'id': w['id'],
                  'name': w['name'],
                  'phone': w['phone'],
                  'foto_url': w['foto_url'],
                },
                'saldo_nasabah': _saldo['${t['warga_id']}:$bank'] ?? 0,
              };
            })
            .toList(),
        o,
      );
    }
    final ubahTarik = RegExp(r'^/bs/penarikan/(\d+)$').firstMatch(p);
    if (m == 'PATCH' && ubahTarik != null) {
      final t = _tarik.firstWhere(
        (t) => t['id'] == int.parse(ubahTarik.group(1)!),
      );
      if (t['status'] != 'diajukan') {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'aksi': ['Penarikan ini sudah ${t['status']}.'],
        });
      }
      if (d['aksi'] == 'setujui') {
        final kunci = '${t['warga_id']}:$bank';
        if ((_saldo[kunci] ?? 0) < (t['jumlah'] as double)) {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'aksi': ['Saldo nasabah tidak mencukupi. Tolak penarikan ini.'],
          });
        }
        _saldo[kunci] = _saldo[kunci]! - (t['jumlah'] as double);
        t['status'] = 'disetujui';
      } else {
        t['status'] = 'ditolak';
      }
      final w = _users[t['warga_id']]!;
      return _sukses(
        d['aksi'] == 'setujui'
            ? 'Penarikan disetujui dan saldo nasabah telah dikurangi.'
            : 'Penarikan ditolak.',
        {
          ...t,
          'warga': {'id': w['id'], 'name': w['name'], 'phone': w['phone'], 'foto_url': w['foto_url']},
        },
      );
    }
    Map<int, (double, double)> stokMock() {
      final hasil = <int, (double, double)>{};
      for (final st in _setoran.where((x) => x['bank_sampah_id'] == bank && x['dibatalkan_at'] == null)) {
        for (final i in st['items'] as List) {
          final id = i['jenis_sampah_id'] as int;
          final lama = hasil[id] ?? (0.0, 0.0);
          hasil[id] = (lama.$1 + (i['berat_kg'] as num).toDouble(), lama.$2);
        }
      }
      for (final pj in _pengepul.where((x) => x['bank_sampah_id'] == bank)) {
        final id = pj['jenis_sampah_id'] as int;
        final lama = hasil[id] ?? (0.0, 0.0);
        hasil[id] = (lama.$1, lama.$2 + (pj['berat_kg'] as num).toDouble());
      }
      return hasil;
    }

    if (p == '/bs/profil-bank/foto') {
      if (m == 'DELETE') {
        _bank[bank]!['foto_url'] = null;
        return _sukses('Foto bank sampah dihapus.', _bank[bank]);
      }
      if (m == 'POST') {
        _bank[bank]!['foto_url'] = _fotoPalsu('foto-bank');
        return _sukses('Foto bank sampah diperbarui.', _bank[bank]);
      }
    }
    if (p == '/bs/profil-bank') {
      if (m == 'PATCH') {
        for (final k in ['no_hp_publik', 'jam_buka', 'alamat']) {
          if (d.containsKey(k)) _bank[bank]![k] = d[k];
        }
        return _sukses('Profil bank sampah diperbarui.', _bank[bank]);
      }
      return _sukses('Profil bank sampah berhasil dimuat.', _bank[bank]);
    }
    final buku = RegExp(r'^/bs/nasabah/(\d+)/buku-tabungan$').firstMatch(p);
    if (m == 'GET' && buku != null) {
      final id = int.parse(buku.group(1)!);
      if (!_saldo.containsKey('$id:$bank')) return _gagal(404, 'Data tidak ditemukan.');
      final u = _users[id]!;
      return _sukses('Buku tabungan berhasil dimuat.', {
        'warga': {'id': id, 'name': u['name'], 'phone': u['phone']},
        'saldo': _saldo['$id:$bank'],
        'penarikan_menunggu': _tarik.any((t) => t['warga_id'] == id && t['bank_sampah_id'] == bank && t['status'] == 'diajukan'),
        'mutasi': [
          for (final st in _setoran.where((x) => x['warga_id'] == id && x['bank_sampah_id'] == bank))
            {
              'jenis': st['tipe'] == 'donasi' ? 'donasi' : 'setoran',
              'tanggal': st['created_at'],
              'keterangan': '${st['tipe'] == 'donasi' ? 'Donasi' : 'Setoran'} ${st['total_kg']} kg',
              'jumlah': st['tipe'] == 'donasi' ? 0 : st['total_nilai'],
              'status': st['dibatalkan_at'] == null ? 'berlaku' : 'batal',
            },
          for (final t in _tarik.where((x) => x['warga_id'] == id && x['bank_sampah_id'] == bank))
            {
              'jenis': 'penarikan',
              'tanggal': t['created_at'] ?? _sekarang,
              'keterangan': 'Penarikan saldo',
              'jumlah': -(t['jumlah'] as num),
              'status': t['status'],
            },
        ],
      });
    }
    if (m == 'GET' && p == '/bs/stok') {
      final daftar = [
        for (final e in stokMock().entries)
          {
            'jenis_sampah_id': e.key,
            'nama': _jenis[e.key]?['nama'] ?? 'Jenis sampah',
            'masuk_kg': e.value.$1,
            'keluar_kg': e.value.$2,
            'stok_kg': e.value.$1 - e.value.$2,
          },
      ];
      return _sukses('Stok gudang berhasil dimuat.', {'jenis': daftar});
    }
    if (m == 'GET' && p == '/bs/laporan') {
      final bulan = '${q['bulan'] ?? DateTime.now().toIso8601String().substring(0, 7)}';
      final milik = _setoran.where((x) {
        final t = DateTime.parse(x['created_at'] as String).toLocal().toIso8601String();
        return x['bank_sampah_id'] == bank && x['dibatalkan_at'] == null && t.startsWith(bulan);
      }).toList();
      double jumlah(Iterable<Map<String, dynamic>> xs, String k) => xs.fold<double>(0, (a, x) => a + (x[k] as num).toDouble());
      final jual = milik.where((x) => x['tipe'] == 'jual');
      final donasi = milik.where((x) => x['tipe'] == 'donasi');
      final perWarga = <int, List<Map<String, dynamic>>>{};
      for (final s in milik) {
        perWarga.putIfAbsent(s['warga_id'] as int, () => []).add(s);
      }
      return _sukses('Laporan bulanan berhasil dimuat.', {
        'periode': bulan,
        'ringkasan': {
          'setoran_jual': jual.length,
          'setoran_jual_kg': jumlah(jual, 'total_kg'),
          'nilai_setoran_jual': jumlah(jual, 'total_nilai'),
          'donasi': donasi.length,
          'donasi_kg': jumlah(donasi, 'total_kg'),
          'nasabah_aktif': perWarga.length,
          'jemput_selesai': 0,
          'penarikan': 0,
          'nilai_penarikan': 0,
          'pengepul_kg': 0,
          'nilai_pengepul': 0,
          'saldo_nasabah': _saldo.entries.where((e) => e.key.endsWith(':$bank')).fold<double>(0, (a, e) => a + e.value),
        },
        'per_jenis': <Map<String, dynamic>>[],
        'per_nasabah': [
          for (final e in perWarga.entries)
            {
              'nama': _users[e.key]?['name'] ?? 'Warga',
              'jumlah_setor': e.value.length,
              'total_kg': jumlah(e.value, 'total_kg'),
              'total_nilai': jumlah(e.value, 'total_nilai'),
            },
        ],
        'tautan_unduh': '/api/v1/bs/laporan/unduh?bank=$bank&bulan=$bulan&signature=mock',
        'tautan_berlaku_menit': 10,
      });
    }
    if (m == 'GET' && p == '/bs/kas') {
      final masuk = _pengepul
          .where((x) => x['bank_sampah_id'] == bank)
          .fold<double>(0, (a, x) => a + (x['total'] as num).toDouble());
      final keluar = _tarik
          .where((x) => x['bank_sampah_id'] == bank && x['status'] == 'disetujui')
          .fold<double>(0, (a, x) => a + (x['jumlah'] as num).toDouble());
      return _sukses('Buku kas berhasil dimuat.', {
        'bulan': q['bulan'],
        'pemasukan': masuk,
        'pengeluaran': keluar,
        'selisih': masuk - keluar,
        'nilai_setoran': _setoran
            .where((x) => x['bank_sampah_id'] == bank && x['tipe'] == 'jual')
            .fold<double>(0, (a, x) => a + (x['total_nilai'] as num).toDouble()),
        'kg_masuk': stokMock().values.fold<double>(0, (a, v) => a + v.$1),
        'kg_terjual': stokMock().values.fold<double>(0, (a, v) => a + v.$2),
        'saldo_nasabah': _saldo.entries
            .where((e) => e.key.endsWith(':$bank'))
            .fold<double>(0, (a, e) => a + e.value),
        'transaksi': [
          for (final x in _pengepul.where((x) => x['bank_sampah_id'] == bank))
            {
              'jenis': 'pemasukan',
              'tanggal': x['tanggal'],
              'keterangan': 'Jual ${x['berat_kg']} kg ${x['jenis_sampah']} ke ${x['nama_pengepul']}',
              'jumlah': x['total'],
            },
        ],
      });
    }

    if (p == '/bs/penjualan-pengepul') {
      if (m == 'POST') {
        final berat = (d['berat_kg'] as num).toDouble();
        final harga = (d['harga_per_kg'] as num).toDouble();
        final stok = stokMock()[d['jenis_sampah_id']];
        final sisa = stok == null ? 0.0 : stok.$1 - stok.$2;
        if (berat > sisa) {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'berat_kg': ['Stok gudang jenis ini tinggal ${sisa.toStringAsFixed(sisa % 1 == 0 ? 0 : 2)} kg.'],
          });
        }
        if (berat > 100000) {
          return _gagal(422, 'Data yang dikirim tidak valid.', {
            'berat_kg': ['Berat tidak boleh lebih dari 100000.'],
          });
        }
        _pengepul.add({
          'id': _idBaru,
          'bank_sampah_id': bank,
          'nama_pengepul': d['nama_pengepul'],
          'jenis_sampah_id': d['jenis_sampah_id'],
          'jenis_sampah': _jenis[d['jenis_sampah_id']]?['nama'],
          'berat_kg': berat,
          'harga_per_kg': harga,
          'total': berat * harga,
          'tanggal':
              d['tanggal'] ?? DateTime.now().toIso8601String().substring(0, 10),
          'created_at': _sekarang,
        });
        return _sukses(
          'Penjualan ke pengepul berhasil dicatat.',
          _pengepul.last,
          201,
        );
      }
      return _halaman(
        'Riwayat penjualan ke pengepul berhasil dimuat.',
        _pengepul.reversed.where((x) => x['bank_sampah_id'] == bank).toList(),
        o,
      );
    }
    return _gagal(404, 'Data tidak ditemukan.');
  }

  (int, Map<String, dynamic>) _bentor(
    String m,
    String p,
    Map<String, dynamic> d,
    Map<String, dynamic> q,
    RequestOptions o,
    int saya,
  ) {
    final armada = _armada.values
        .where((a) => a['driver_id'] == saya)
        .firstOrNull;
    if (m == 'GET' && p == '/bentor/tugas') {
      final status = '${q['status'] ?? 'dijadwalkan,menuju,diambil'}'
          .split(',')
          .toSet();
      return _halaman(
        'Daftar tugas berhasil dimuat.',
        _jemput
            .where(
              (j) =>
                  armada != null &&
                  j['armada_id'] == armada['id'] &&
                  status.contains(j['status']),
            )
            .map((j) {
              final s = _setoran.where((x) => x['penjemputan_id'] == j['id'] && x['dibatalkan_at'] == null).firstOrNull;
              return {
                ..._jemputLengkap(j),
                'pesan_belum_dibaca': _pesanJemput
                    .where((x) => x['penjemputan_id'] == j['id'] && x['pengirim_id'] != saya && x['dibaca'] != true)
                    .length,
                'pesan_terakhir': _pesanTerakhir(j['id'] as int, saya),
                'setoran': s == null ? null : {'tipe': s['tipe'], 'total_kg': s['total_kg'], 'total_nilai': s['total_nilai']},
              };
            })
            .toList(),
        o,
      );
    }
    final timbang = RegExp(r'^/bentor/tugas/(\d+)/setoran$').firstMatch(p);
    if (m == 'POST' && timbang != null) {
      final j = _jemput.firstWhere(
        (j) => j['id'] == int.parse(timbang.group(1)!),
      );
      if (armada == null || j['armada_id'] != armada['id']) {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      // Warga dan penjemputan selalu dari tugas, seperti di server asli
      return _bs(
        m,
        '/bs/setoran',
        {...d, 'warga_id': j['warga_id'], 'penjemputan_id': j['id']},
        q,
        o,
        saya,
        j['bank_sampah_id'] as int,
      );
    }
    final ubah = RegExp(r'^/bentor/tugas/(\d+)/status$').firstMatch(p);
    if ((m == 'PATCH' || (m == 'POST' && d['_method'] == 'PATCH')) && ubah != null) {
      final j = _jemput.firstWhere((j) => j['id'] == int.parse(ubah.group(1)!));
      if (armada == null || j['armada_id'] != armada['id']) {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      final sah = {'dijadwalkan': 'menuju', 'menuju': 'diambil'}[j['status']];
      if (sah != d['status']) {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'status': [
            'Penjemputan berstatus ${j['status']} tidak bisa diubah menjadi ${d['status']}.',
          ],
        });
      }
      final adaFoto = o.data is FormData && (o.data as FormData).files.isNotEmpty;
      if (adaFoto && d['status'] != 'diambil') {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'foto_bukti': ['Foto bukti hanya untuk status diambil.'],
        });
      }
      j['status'] = d['status'];
      // Berangkat menjemput berarti tugas sudah diterima
      j['diterima_at'] ??= _sekarang;
      if (d['status'] == 'menuju') armada['status'] = 'bertugas';
      // Lokasi tetap untuk peta armada selama bentor online; warga hanya melihatnya saat menuju
      if (d['status'] == 'diambil') j['diambil_at'] = _sekarang;
      if (adaFoto) j['foto_bukti_url'] = 'http://mock/storage/bukti-jemput/${j['id']}.jpg';
      return _sukses('Status diperbarui.', _jemputLengkap(j));
    }
    final terima = RegExp(r'^/bentor/tugas/(\d+)/terima$').firstMatch(p);
    if (m == 'POST' && terima != null) {
      final j = _jemput.firstWhere((j) => j['id'] == int.parse(terima.group(1)!));
      if (armada == null || j['armada_id'] != armada['id']) {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      if (j['status'] != 'dijadwalkan' && j['status'] != 'menuju') {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'status': ['Hanya tugas yang belum diambil yang bisa diterima.'],
        });
      }
      if (j['diterima_at'] == null) {
        j['diterima_at'] = _sekarang;
        _beritahu(j['warga_id'] as int, 'jemput_diterima', 'Bentor sudah menerima tugas',
            '${_users[saya]!['name']} sudah menerima tugas jemputmu dan akan datang sesuai jadwal.', {'penjemputan': j['id'] as int});
      }
      return _sukses('Tugas diterima.', _jemputLengkap(j));
    }
    // Sudah sampai di lokasi warga: hanya saat menuju; mengulang tidak mengubah waktunya
    final sampai = RegExp(r'^/bentor/tugas/(\d+)/sampai$').firstMatch(p);
    if (m == 'POST' && sampai != null) {
      final j = _jemput.firstWhere((j) => j['id'] == int.parse(sampai.group(1)!));
      if (armada == null || j['armada_id'] != armada['id']) {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      if (j['status'] != 'menuju') {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'status': ['Tandai sampai hanya bisa saat kamu sedang menuju lokasi warga.'],
        });
      }
      if (j['sampai_at'] == null) {
        j['sampai_at'] = _sekarang;
        _beritahu(j['warga_id'] as int, 'jemput_sampai', 'Bentor sudah sampai',
            '${_users[saya]!['name']} sudah sampai di lokasimu. Serahkan sampahmu untuk ditimbang.', {'penjemputan': j['id'] as int});
      }
      return _sukses('Warga sudah dikabari kamu sampai.', _jemputLengkap(j));
    }
    final kendala = RegExp(r'^/bentor/tugas/(\d+)/kendala$').firstMatch(p);
    if (m == 'POST' && kendala != null) {
      final j = _jemput.firstWhere((j) => j['id'] == int.parse(kendala.group(1)!));
      if (armada == null || j['armada_id'] != armada['id']) {
        return _gagal(403, 'Kamu tidak punya akses ke fitur ini.');
      }
      if (j['status'] != 'dijadwalkan' && j['status'] != 'menuju') {
        return _gagal(422, 'Data yang dikirim tidak valid.', {
          'status': ['Kendala hanya bisa dilaporkan sebelum sampah diambil.'],
        });
      }
      const label = {
        'warga_tidak_ada': 'Warga tidak ada di tempat',
        'alamat_tidak_ditemukan': 'Alamat tidak ditemukan',
        'sampah_tidak_ada': 'Sampah tidak tersedia',
        'kendaraan_bermasalah': 'Kendaraan bermasalah',
        'lainnya': 'Kendala lain',
      };
      j
        ..['status'] = 'diajukan'
        ..['armada_id'] = null
        ..['jadwal_at'] = null
        ..['diterima_at'] = null
        ..['sampai_at'] = null
        ..['kendala'] = {'alasan': d['alasan'], 'label': label[d['alasan']], 'catatan': d['catatan'], 'at': _sekarang};
      armada['status'] = 'siaga';
      return _sukses('Kendala dilaporkan. Bank sampah akan menjadwalkan ulang.', _jemputLengkap(j));
    }
    // Lokasi dibagikan selama online (siaga/bertugas); istirahat menolak dan menghapusnya
    if (m == 'POST' && p == '/bentor/lokasi') {
      if (armada == null) return _gagal(404, 'Data tidak ditemukan.');
      if (armada['status'] == 'nonaktif') {
        armada.remove('lokasi');
        return _gagal(422, 'Lokasi tidak dibagikan saat istirahat.');
      }
      armada['lokasi'] = {
        'lat': (d['lat'] as num).toDouble(),
        'lng': (d['lng'] as num).toDouble(),
        'at': DateTime.now().toUtc().toIso8601String(),
      };
      return _sukses('Lokasi dibagikan.');
    }
    if (m == 'GET' && p == '/bentor/rekap') {
      final kini = DateTime.now();
      Map<String, dynamic> hitung(bool Function(DateTime t) masuk) {
        final ids = {
          for (final j in _jemput)
            if (armada != null &&
                j['armada_id'] == armada['id'] &&
                j['status'] == 'selesai' &&
                j['selesai_at'] != null &&
                masuk(DateTime.parse(j['selesai_at'] as String).toLocal()))
              j['id'],
        };
        final kgTotal = _setoran
            .where((x) => ids.contains(x['penjemputan_id']) && x['dibatalkan_at'] == null)
            .fold<double>(0, (a, x) => a + (x['total_kg'] as num).toDouble());
        final nilai = [
          for (final j in _jemput)
            if (ids.contains(j['id']) && j['penilaian'] != null) ((j['penilaian'] as Map)['rating'] as int),
        ];
        return {
          'jemput_selesai': ids.length,
          'total_kg': kgTotal,
          'rata2_rating': nilai.isEmpty ? null : nilai.reduce((a, b) => a + b) / nilai.length,
          'jumlah_rating': nilai.length,
        };
      }

      final awal = DateTime(kini.year, kini.month, kini.day - 6);
      final ulasan = [
        for (final j in _jemput.reversed)
          if (armada != null && j['armada_id'] == armada['id'] && j['penilaian'] != null)
            {
              'rating': (j['penilaian'] as Map)['rating'],
              'ulasan': (j['penilaian'] as Map)['ulasan'],
              'warga': '${_users[j['warga_id']]!['name']}'.split(' ').first,
              'at': (j['penilaian'] as Map)['at'],
            },
      ];
      final performa = _kinerjaMock(armada?['id'] as int? ?? 0, (t) => t.year == kini.year && t.month == kini.month);
      return _sukses('Rekap kerja berhasil dimuat.', {
        'performa_bulan_ini': {
          'tepat_waktu_persen': performa['tepat_waktu_persen'],
          'respons_menit': performa['respons_menit'],
          'toleransi_tepat_waktu_menit': 15,
        },
        'hari_ini': hitung((t) => t.year == kini.year && t.month == kini.month && t.day == kini.day),
        'bulan_ini': hitung((t) => t.year == kini.year && t.month == kini.month),
        'tujuh_hari': [
          for (var i = 0; i < 7; i++)
            () {
              final hari = DateTime(awal.year, awal.month, awal.day + i);
              final h = hitung((t) => t.year == hari.year && t.month == hari.month && t.day == hari.day);
              return {
                'tanggal': hari.toIso8601String().substring(0, 10),
                'jemput_selesai': h['jemput_selesai'],
                'total_kg': h['total_kg'],
              };
            }(),
        ],
        'ulasan_terbaru': ulasan.take(5).toList(),
      });
    }
    if (m == 'GET' && p == '/bentor/armada') {
      if (armada == null) return _gagal(404, 'Data tidak ditemukan.');
      return _sukses('Data armada berhasil dimuat.', _armadaJson(armada));
    }
    if (m == 'PATCH' && p == '/bentor/armada/status') {
      if (armada == null) return _gagal(404, 'Data tidak ditemukan.');
      armada['status'] = d['status'];
      if (d['status'] == 'nonaktif') armada.remove('lokasi');
      return _sukses('Status armada diperbarui.', _armadaJson(armada));
    }
    return _gagal(404, 'Data tidak ditemukan.');
  }
}
