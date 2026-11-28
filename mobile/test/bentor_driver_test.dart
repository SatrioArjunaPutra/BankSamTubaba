import 'dart:io';

import 'package:bank_sampah_tubaba/core/api/api_client.dart';
import 'package:bank_sampah_tubaba/core/api/mock_backend.dart';
import 'package:bank_sampah_tubaba/core/komponen_ui.dart';
import 'package:bank_sampah_tubaba/core/peta.dart';
import 'package:bank_sampah_tubaba/core/providers.dart';
import 'package:bank_sampah_tubaba/core/storage/token_storage.dart';
import 'package:bank_sampah_tubaba/features/bank_sampah/permintaan_setoran.dart';
import 'package:bank_sampah_tubaba/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';

import 'bantu_geser.dart';

/// Masuk sebagai Pak Bentor. [posisi] menggantikan GPS; tanpa itu posisi tidak diketahui.
Future<void> _masukBentor(WidgetTester tester, MockBackend mock, {LatLng? posisi}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final storage = MemoryTokenStorage();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        apiClientProvider.overrideWith(
          (ref) => ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock),
        ),
        if (posisi != null) ...[
          lokasiSaatIniProvider.overrideWithValue(() async => HasilLokasi.dapat(posisi)),
          aliranPosisiProvider.overrideWithValue(() => const Stream<LatLng>.empty()),
        ],
        // Draf timbang di memori; penyimpanan berkas tidak tersedia di test
        penyimpananSetoranProvider.overrideWithValue(PenyimpananSetoranMemori()),
      ],
      child: const AplikasiBankSampah(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(SegmenReferensi<bool>), matching: find.text('Bank Sampah')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Bentor'));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'bentor@demo.id');
  await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'password');
  await tester.ensureVisible(find.widgetWithText(FilledButton, 'Masuk'));
  await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
  await tester.pumpAndSettle();
}

/// GET sebagai [email] lewat backend palsu yang sama, di luar jam palsu test.
Future<Object?> _ambil(WidgetTester tester, MockBackend mock, String email, String rute, [Map<String, dynamic>? query]) async =>
    (await tester.runAsync(() async {
      final storage = MemoryTokenStorage();
      final api = ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock);
      final login = await api.post('/auth/login', data: {'email': email, 'password': 'password'});
      await storage.simpan(login['data']['token'] as String);
      return (await api.get(rute, query: query))['data'];
    }));

/// Pengelola menugaskan permintaan jemput yang masih diajukan ke armada Pak Bentor; kembalikan id-nya.
Future<int> _tugaskanBaru(WidgetTester tester, MockBackend mock) async =>
    (await tester.runAsync(() async {
      final storage = MemoryTokenStorage();
      final api = ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock);
      final login = await api.post('/auth/login', data: {'email': 'operator@demo.id', 'password': 'password'});
      await storage.simpan(login['data']['token'] as String);
      final daftar = await api.get('/bs/penjemputan', query: {'status': 'diajukan'});
      final id = ((daftar['data'] as List).first as Map)['id'] as int;
      await api.patch('/bs/penjemputan/$id', data: {
        'aksi': 'jadwalkan',
        'armada_id': 1,
        'jadwal_at': DateTime.now().add(const Duration(hours: 2)).toUtc().toIso8601String(),
      });
      return id;
    }))!;

/// Jalankan [aksi] lewat API sebagai [email] di backend palsu yang sama, di luar jam palsu test.
Future<void> _sebagai(WidgetTester tester, MockBackend mock, String email, Future<void> Function(ApiClient api) aksi) =>
    tester.runAsync(() async {
      final storage = MemoryTokenStorage();
      final api = ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock);
      final login = await api.post('/auth/login', data: {'email': email, 'password': 'password'});
      await storage.simpan(login['data']['token'] as String);
      await aksi(api);
    });

/// Id tugas contoh milik Pak Bentor (penjemputan Budi yang sudah dijadwalkan).
Future<int> _idTugasContoh(ApiClient api) async => (((await api.get('/bentor/tugas'))['data'] as List).first as Map)['id'] as int;

Future<void> _tunggu(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.pumpAndSettle();
}

/// Tunggu pesan singkat di bawah layar hilang agar tidak menutupi tombol geser.
Future<void> _tungguPesanHilang(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    // Cache ubin peta meminta folder cache; di test diarahkan ke folder sementara
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
  });

  testWidgets('beranda bentor berupa peta, saklar online, dan panel tugas tanpa meluap', (tester) async {
    await _masukBentor(tester, MockBackend());

    expect(find.text('Online. Tugas baru dari bank sampah tetap bisa masuk.'), findsOneWidget);
    expect(find.byTooltip('Ketersediaan menerima tugas'), findsOneWidget);
    expect(find.text('Tugas berikutnya'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Mulai jemput'), findsOneWidget);
    expect(find.text('Nilai bulan ini'), findsOneWidget);
    // Nomor id tugas tidak lagi ditampilkan ke driver
    expect(find.textContaining('#'), findsNothing);
    for (final tab in ['Beranda', 'Kinerja', 'Profil']) {
      expect(find.byTooltip(tab), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('tugas baru tampil layar penuh dan diterima dengan geser', (tester) async {
    final mock = MockBackend();
    await _masukBentor(tester, mock);
    expect(find.text('Tugas baru!'), findsNothing);

    final id = await _tugaskanBaru(tester, mock);
    // Beranda memeriksa tugas tiap 20 detik
    await tester.pump(const Duration(seconds: 21));
    await _tunggu(tester);

    expect(find.text('Tugas baru!'), findsOneWidget);
    expect(find.text('Siti Warga'), findsWidgets);
    for (final label in ['Jarak', 'Perkiraan tiba', 'Perkiraan berat']) {
      expect(find.text(label), findsOneWidget);
    }
    // Tugas terjadwal dua jam lagi: hitung mundurnya jadi info pertama
    expect(find.textContaining('jam'), findsWidgets);
    expect(find.text('Tidak bisa ambil'), findsOneWidget);
    // Ketukan biasa tidak menerima; harus digeser
    await tester.tap(find.text('Geser untuk terima tugas'));
    await _tunggu(tester);
    expect(find.text('Tugas baru!'), findsOneWidget);

    await geserKonfirmasi(tester);
    expect(find.text('Tugas baru!'), findsNothing);
    expect(find.text('Belum diterima'), findsNothing);

    // Pengelola melihat tugas sudah diterima
    final tugas = await _ambil(tester, mock, 'operator@demo.id', '/bs/penjemputan', {'status': 'dijadwalkan,menuju'});
    final terima = (tugas as List).firstWhere((t) => (t as Map)['id'] == id) as Map;
    expect(terima['diterima_at'], isNotNull);
  });

  testWidgets('tawaran yang dilewati tetap bisa diterima dari halaman tugas', (tester) async {
    final mock = MockBackend();
    await _masukBentor(tester, mock);
    await _tugaskanBaru(tester, mock);
    await tester.pump(const Duration(seconds: 21));
    await _tunggu(tester);

    await tester.tap(find.text('Lihat detail dulu'));
    await _tunggu(tester);
    // Belum diterima: langkah pertama adalah menerima, baru kemudian berangkat
    expect(find.text('Geser untuk terima tugas'), findsOneWidget);
    expect(find.text('Geser untuk mulai menuju'), findsNothing);
    await geserKonfirmasi(tester);
    expect(find.text('Tugas diterima. Warga sudah dikabari.'), findsOneWidget);
    expect(find.text('Geser untuk mulai menuju'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('istirahat harus dikonfirmasi, lalu bisa aktif lagi', (tester) async {
    const online = 'Online. Tugas baru dari bank sampah tetap bisa masuk.';
    await _masukBentor(tester, MockBackend());
    expect(find.text(online), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Istirahat'));
    await tester.pumpAndSettle();
    expect(find.text('Istirahat dulu?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Batal'));
    await _tunggu(tester);
    expect(find.text(online), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Istirahat'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Istirahat'));
    await _tunggu(tester);
    // Tugas yang sudah diterima tetap tampil dan tetap dijalankan
    expect(find.text('Kamu istirahat. Tugas baru tidak masuk, tugas di bawah tetap dijalankan.'), findsOneWidget);
    expect(find.text('Istirahat'), findsWidgets, reason: 'label status di kartu atas');
    expect(find.text('Tugas berikutnya'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Mulai terima tugas'));
    await _tunggu(tester);
    expect(find.text(online), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
  });

  testWidgets('tanpa tugas: radar menunggu tugas dan markas di peta, istirahat memudarkannya', (tester) async {
    final mock = MockBackend();
    // Tugas contoh dikembalikan dulu agar bentor tidak punya tugas
    await _sebagai(tester, mock, 'bentor@demo.id', (api) async {
      await api.post('/bentor/tugas/${await _idTugasContoh(api)}/kendala', data: {'alasan': 'kendaraan_bermasalah'});
    });
    await _masukBentor(tester, mock, posisi: const LatLng(-4.486, 105.066));

    expect(find.text('Menunggu tugas…'), findsOneWidget);
    expect(find.byKey(const ValueKey('radar-bentor')), findsOneWidget);
    expect(find.textContaining('dari posisimu'), findsOneWidget, reason: 'jarak ke markas bank sampah');
    expect(find.text('Jemput hari ini'), findsOneWidget);
    expect(find.text('Tugas berikutnya'), findsNothing);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Istirahat'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Istirahat'));
    await _tunggu(tester);
    expect(find.text('Kamu sedang istirahat'), findsOneWidget);
    expect(find.byKey(const ValueKey('radar-bentor')), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Mulai terima tugas'));
    await _tunggu(tester);
    expect(find.text('Menunggu tugas…'), findsOneWidget);
    expect(find.byKey(const ValueKey('radar-bentor')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tawaran tugas bisa dikembalikan ke bank sampah', (tester) async {
    final mock = MockBackend();
    await _masukBentor(tester, mock);
    final id = await _tugaskanBaru(tester, mock);
    await tester.pump(const Duration(seconds: 21));
    await _tunggu(tester);

    await tester.tap(find.text('Tidak bisa ambil'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak bisa ambil tugas ini?'), findsOneWidget);
    // Alasan di lokasi tidak relevan sebelum berangkat
    expect(find.text('Warga tidak ada di tempat'), findsNothing);
    await tester.tap(find.text('Kendaraan bermasalah'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Kembalikan ke bank sampah'));
    await _tunggu(tester);

    expect(find.text('Tugas baru!'), findsNothing);
    expect(find.text('Tugas dikembalikan ke bank sampah untuk dijadwalkan ulang.'), findsOneWidget);
    final daftar = await _ambil(tester, mock, 'operator@demo.id', '/bs/penjemputan', {'status': 'diajukan'});
    final kembali = (daftar as List).firstWhere((t) => (t as Map)['id'] == id) as Map;
    expect((kembali['kendala'] as Map)['alasan'], 'kendaraan_bermasalah');
  });

  testWidgets('perjalanan lima langkah sampai layar penjemputan selesai', (tester) async {
    final mock = MockBackend();
    await _masukBentor(tester, mock);
    await ketukDiPanel(tester, tombolMulaiJemput);

    expect(find.text('LANGKAH 2 DARI 5'), findsOneWidget);
    expect(find.text('Berangkat menjemput'), findsOneWidget);
    await geserKonfirmasi(tester);
    await _tungguPesanHilang(tester);

    expect(find.text('LANGKAH 3 DARI 5'), findsOneWidget);
    await geserKonfirmasi(tester);
    expect(find.text('Warga sudah dikabari kamu sampai.'), findsOneWidget);
    expect(find.text('LANGKAH 4 DARI 5'), findsOneWidget);
    expect(find.text('Menunggu warga'), findsOneWidget);
    final jemput = await _ambil(tester, mock, 'budi@demo.id', '/warga/penjemputan');
    expect(((jemput as List).firstWhere((j) => (j as Map)['status'] == 'menuju') as Map)['sampai_at'], isNotNull);

    await _tungguPesanHilang(tester);
    await geserKonfirmasi(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Ya, tanpa foto'));
    await _tunggu(tester);

    // Halaman timbang terbuka sendiri setelah sampah diambil
    await _tungguPesanHilang(tester);
    await tester.enterText(find.byType(TextFormField).first, '2');
    await tester.pumpAndSettle();
    final simpan = find.byType(FilledButton).last;
    await tester.ensureVisible(simpan);
    await tester.pumpAndSettle();
    await tester.tap(simpan);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await _tunggu(tester);
    expect(find.text('Setoran tercatat'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Selesai'));
    await _tunggu(tester);

    expect(find.text('Penjemputan selesai!'), findsOneWidget);
    expect(find.text('Berat ditimbang'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Kembali menunggu tugas'));
    await _tunggu(tester);
    expect(find.text('Menunggu tugas…'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dibuka ulang saat perjalanan berjalan langsung kembali ke layar perjalanan', (tester) async {
    final mock = MockBackend();
    await _sebagai(tester, mock, 'bentor@demo.id', (api) async {
      await api.patch('/bentor/tugas/${await _idTugasContoh(api)}/status', data: {'status': 'menuju'});
    });
    await _masukBentor(tester, mock);
    await _tunggu(tester);

    expect(find.text('LANGKAH 3 DARI 5'), findsOneWidget);
    expect(find.text('Geser jika sudah sampai'), findsOneWidget);
  });

  testWidgets('tab Pesan bentor menampilkan chat warga dengan angka belum dibaca', (tester) async {
    final mock = MockBackend();
    // Warga mengirim pesan ke bentor yang menjemputnya
    await tester.runAsync(() async {
      final storage = MemoryTokenStorage();
      final api = ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock);
      final login = await api.post('/auth/login', data: {'email': 'budi@demo.id', 'password': 'password'});
      await storage.simpan(login['data']['token'] as String);
      final jemput = await api.get('/warga/penjemputan');
      final id = ((jemput['data'] as List).firstWhere((j) => (j as Map)['status'] == 'dijadwalkan') as Map)['id'] as int;
      await api.post('/penjemputan/$id/pesan', data: {'isi': 'Pak, sampahnya di samping rumah'});
    });

    await _masukBentor(tester, mock);
    expect(find.byTooltip('Pesan, 1 belum dibaca'), findsOneWidget);
    await tester.tap(find.byTooltip('Pesan, 1 belum dibaca'));
    await _tunggu(tester);
    expect(find.text('Budi Warga'), findsOneWidget);

    await tester.tap(find.text('Budi Warga'));
    await _tunggu(tester);
    expect(find.text('Pak, sampahnya di samping rumah'), findsOneWidget);
    Navigator.of(tester.element(find.text('Pak, sampahnya di samping rumah'))).pop();
    await _tunggu(tester);
    expect(find.byTooltip('Pesan'), findsOneWidget);
  });

  testWidgets('tab Kinerja menampilkan rekap hari ini, bulan ini, dan riwayat', (tester) async {
    await _masukBentor(tester, MockBackend());
    await tester.tap(find.byTooltip('Kinerja'));
    await _tunggu(tester);

    expect(find.text('Kinerja'), findsWidgets);
    expect(find.text('HARI INI'), findsOneWidget);
    expect(find.text('BULAN INI'), findsOneWidget);
    // Skor performa seperti aplikasi driver
    expect(find.text('Performa bulan ini'), findsOneWidget);
    for (final label in ['Tepat waktu', 'Menerima tugas', 'Nilai warga']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('7 hari terakhir'), findsOneWidget);
    expect(find.text('Riwayat penjemputan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('jemputan selesai masuk grafik, ulasan, dan bisa dilihat rinciannya', (tester) async {
    final mock = MockBackend();
    // Bentor menyelesaikan tugasnya (5 kg), lalu warga memberi bintang 5 dengan ulasan
    await tester.runAsync(() async {
      Future<ApiClient> klien(String email) async {
        final storage = MemoryTokenStorage();
        final api = ApiClient(baseUrl: 'http://mock/api/v1', tokenStorage: storage, adapter: mock);
        final login = await api.post('/auth/login', data: {'email': email, 'password': 'password'});
        await storage.simpan(login['data']['token'] as String);
        return api;
      }

      final bentor = await klien('bentor@demo.id');
      final id = (((await bentor.get('/bentor/tugas'))['data'] as List).first as Map)['id'] as int;
      await bentor.patch('/bentor/tugas/$id/status', data: {'status': 'menuju'});
      await bentor.patch('/bentor/tugas/$id/status', data: {'status': 'diambil'});
      await bentor.post('/bentor/tugas/$id/setoran', data: {
        'tipe': 'jual',
        'items': [
          {'jenis_sampah_id': 6, 'berat_kg': 5},
        ],
      });
      final warga = await klien('budi@demo.id');
      await warga.post('/warga/penjemputan/$id/nilai', data: {'rating': 5, 'ulasan': 'Ramah sekali'});
    });

    await _masukBentor(tester, mock);
    await tester.tap(find.byTooltip('Kinerja'));
    await _tunggu(tester);

    expect(find.text('1 jemput · 5 kg'), findsOneWidget, reason: 'ringkasan grafik 7 hari');
    expect(find.text('Ulasan terbaru'), findsOneWidget);
    expect(find.text('“Ramah sekali”'), findsOneWidget);

    final riwayat = find.text('Budi Warga');
    await tester.scrollUntilVisible(riwayat, 200, scrollable: find.byType(Scrollable).first);
    // Naikkan ke atas agar tidak tertutup navigasi bawah
    await tester.ensureVisible(riwayat);
    await tester.pumpAndSettle();
    await tester.tap(riwayat);
    await _tunggu(tester);
    expect(find.text('Linimasa'), findsOneWidget);
    expect(find.text('Berat ditimbang'), findsOneWidget);
    expect(find.text('Nilai dari warga'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
