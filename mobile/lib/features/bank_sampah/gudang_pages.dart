import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/foto_profil.dart';
import '../../core/komponen_ui.dart' show IlustrasiReferensi, corakTapis, ilustrasiJenis;
import '../../core/models/gudang.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

final _stokProvider = FutureProvider.autoDispose<List<StokJenis>>(
  (ref) => ref.read(bankSampahRepositoryProvider).stok(),
);

/// Stok gudang per jenis sampah: masuk dari setoran, keluar ke pengepul.
class StokGudangPage extends ConsumerWidget {
  const StokGudangPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stok = ref.watch(_stokProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Stok gudang')),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(_stokProvider.future),
        child: TampilanAsync(
          nilai: stok,
          onUlang: () => ref.invalidate(_stokProvider),
          data: (daftar) {
            final total = daftar.fold<double>(0, (s, j) => s + j.stokKg);
            return ListView(
              padding: paddingAman(context),
              children: [
                _KartuJumlah(
                  judul: 'Total stok di gudang',
                  nilai: kg(total),
                  keterangan: 'Sampah dari setoran yang belum dijual ke pengepul.',
                ),
                const SizedBox(height: 16),
                if (daftar.isEmpty)
                  const Kosong(
                    pesan: 'Gudang masih kosong\nStok bertambah setiap ada setoran yang dicatat.',
                    gambar: 'setor',
                  )
                else
                  Card(
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        // Terbanyak di atas, agar yang perlu segera dijual terlihat lebih dulu
                        for (final (i, j) in ([...daftar]..sort((a, b) => b.stokKg.compareTo(a.stokKg))).indexed) ...[
                          if (i > 0) const Divider(height: 1, indent: 70),
                          _BarisStok(jenis: j, total: total),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () async {
                    await context.push('/bs/pengepul');
                    ref.invalidate(_stokProvider);
                  },
                  icon: const Icon(Icons.factory_outlined),
                  label: const Text('Catat penjualan ke pengepul'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Satu jenis sampah di gudang. Bilah menunjukkan porsinya dari seluruh stok,
/// bukan perbandingan dengan sampah masuk (yang selalu penuh sebelum ada penjualan).
class _BarisStok extends StatelessWidget {
  const _BarisStok({required this.jenis, required this.total});

  final StokJenis jenis;
  final double total;

  @override
  Widget build(BuildContext context) {
    final j = jenis;
    final porsi = total <= 0 ? 0.0 : (j.stokKg / total).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(13)),
            child: IlustrasiReferensi(ilustrasiJenis(j.nama), ukuran: 34),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(j.nama, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
                    Text(
                      kg(j.stokKg),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: j.stokKg <= 0 ? TemaAplikasi.redup : TemaAplikasi.hijauPekat,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: porsi,
                    minHeight: 7,
                    backgroundColor: TemaAplikasi.garis,
                    color: TemaAplikasi.hijau,
                    semanticsLabel: 'Porsi ${j.nama} dari total stok',
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${(porsi * 100).round()}% dari stok · masuk ${kg(j.masukKg)} · terjual ${kg(j.keluarKg)}',
                  style: const TextStyle(fontSize: 11.5, color: TemaAplikasi.redup),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Buku kas bulanan: pemasukan dari pengepul, pengeluaran penarikan, dan kewajiban saldo nasabah.
class BukuKasPage extends ConsumerStatefulWidget {
  const BukuKasPage({super.key});

  @override
  ConsumerState<BukuKasPage> createState() => _BukuKasPageState();
}

class _BukuKasPageState extends ConsumerState<BukuKasPage> {
  DateTime _bulan = DateTime(DateTime.now().year, DateTime.now().month);
  late Future<BukuKas> _kas = _muat();

  Future<BukuKas> _muat() => ref.read(bankSampahRepositoryProvider).kas(DateFormat('yyyy-MM').format(_bulan));

  void _geser(int bulan) => setState(() {
        _bulan = DateTime(_bulan.year, _bulan.month + bulan);
        _kas = _muat();
      });

  bool get _bulanIni => _bulan.year == DateTime.now().year && _bulan.month == DateTime.now().month;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Buku kas')),
        body: FutureBuilder<BukuKas>(
          future: _kas,
          builder: (context, hasil) {
            final kas = hasil.data;
            return ListView(
              padding: paddingAman(context),
              children: [
                Row(
                  children: [
                    IconButton(tooltip: 'Bulan sebelumnya', onPressed: () => _geser(-1), icon: const Icon(Icons.chevron_left)),
                    Expanded(
                      child: Text(
                        DateFormat('MMMM yyyy', 'id_ID').format(_bulan),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Bulan berikutnya',
                      onPressed: _bulanIni ? null : () => _geser(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (hasil.hasError)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Text(pesanDari(hasil.error!), textAlign: TextAlign.center),
                        TextButton(onPressed: () => setState(() => _kas = _muat()), child: const Text('Coba lagi')),
                      ],
                    ),
                  )
                else if (kas == null)
                  const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
                else ...[
                  _KartuJumlah(
                    judul: 'Selisih kas',
                    nilai: rupiah(kas.selisih),
                    keterangan: 'Pemasukan dari pengepul dikurangi penarikan saldo warga.',
                    penting: kas.selisih < 0,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _KotakKas(label: 'Pemasukan', nilai: rupiah(kas.pemasukan), ikon: Icons.south_west, warna: TemaAplikasi.hijau)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _KotakKas(label: 'Pengeluaran', nilai: rupiah(kas.pengeluaran), ikon: Icons.north_east, warna: TemaAplikasi.kuningTua),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _BarisInfo('Nilai setoran warga', rupiah(kas.nilaiSetoran)),
                        const Divider(height: 1),
                        _BarisInfo('Sampah masuk / terjual', '${kg(kas.kgMasuk)} / ${kg(kas.kgTerjual)}'),
                        const Divider(height: 1),
                        _BarisInfo(
                          'Saldo nasabah saat ini',
                          rupiah(kas.saldoNasabah),
                          keterangan: 'Uang warga yang wajib tersedia bila mereka menarik saldo.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text('Transaksi kas', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (kas.transaksi.isEmpty)
                    const Kosong(
                      pesan: 'Belum ada transaksi kas bulan ini\nPenjualan ke pengepul dan penarikan saldo yang disetujui akan tercatat di sini.',
                      gambar: 'dompet',
                    )
                  else
                    Card(
                      margin: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final (i, t) in kas.transaksi.indexed) ...[
                            if (i > 0) const Divider(height: 1),
                            ListTile(
                              leading: Icon(
                                t.masuk ? Icons.south_west : Icons.north_east,
                                color: t.masuk ? TemaAplikasi.hijau : TemaAplikasi.kuningTua,
                              ),
                              title: Text(t.keterangan, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                              subtitle: Text(t.tanggal == null ? '-' : DateFormat('d MMM yyyy', 'id_ID').format(t.tanggal!)),
                              trailing: Text(
                                '${t.masuk ? '+' : '−'}${rupiah(t.jumlah)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: t.masuk ? TemaAplikasi.hijau : TemaAplikasi.kuningTua,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      );
}

/// Laporan bulanan: ringkasan yang bisa dibaca di aplikasi dan diunduh sebagai CSV untuk Excel.
class LaporanBulananPage extends ConsumerStatefulWidget {
  const LaporanBulananPage({super.key});

  @override
  ConsumerState<LaporanBulananPage> createState() => _LaporanBulananPageState();
}

class _LaporanBulananPageState extends ConsumerState<LaporanBulananPage> {
  DateTime _bulan = DateTime(DateTime.now().year, DateTime.now().month);
  late Future<LaporanBulanan> _laporan = _muat();
  bool _mengunduh = false;

  String get _kodeBulan => DateFormat('yyyy-MM').format(_bulan);

  Future<LaporanBulanan> _muat() => ref.read(bankSampahRepositoryProvider).laporan(_kodeBulan);

  void _geser(int bulan) => setState(() {
        _bulan = DateTime(_bulan.year, _bulan.month + bulan);
        _laporan = _muat();
      });

  bool get _bulanIni => _bulan.year == DateTime.now().year && _bulan.month == DateTime.now().month;

  /// Tautan berlaku singkat, jadi selalu diminta baru tepat sebelum dibuka.
  Future<void> _unduh() async {
    setState(() => _mengunduh = true);
    try {
      final repo = ref.read(bankSampahRepositoryProvider);
      final baru = await repo.laporan(_kodeBulan);
      final ok = await launchUrl(repo.alamatUnduh(baru), mode: LaunchMode.externalApplication).catchError((_) => false);
      if (!ok && mounted) tampilPesan(context, 'Tidak bisa membuka unduhan.', gagal: true);
    } catch (e) {
      if (mounted) tampilPesan(context, pesanDari(e), gagal: true);
    } finally {
      if (mounted) setState(() => _mengunduh = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Laporan bulanan')),
        body: FutureBuilder<LaporanBulanan>(
          future: _laporan,
          builder: (context, hasil) {
            final l = hasil.data;
            return ListView(
              padding: paddingAman(context),
              children: [
                Row(
                  children: [
                    IconButton(tooltip: 'Bulan sebelumnya', onPressed: () => _geser(-1), icon: const Icon(Icons.chevron_left)),
                    Expanded(
                      child: Text(
                        DateFormat('MMMM yyyy', 'id_ID').format(_bulan),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Bulan berikutnya',
                      onPressed: _bulanIni ? null : () => _geser(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (hasil.hasError)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Text(pesanDari(hasil.error!), textAlign: TextAlign.center),
                        TextButton(onPressed: () => setState(() => _laporan = _muat()), child: const Text('Coba lagi')),
                      ],
                    ),
                  )
                else if (l == null)
                  const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
                else ...[
                  _KartuJumlah(
                    judul: 'Sampah masuk',
                    nilai: kg(l.angka('setoran_jual_kg') + l.angka('donasi_kg')),
                    keterangan:
                        '${angka(l.angka('setoran_jual'))} setoran jual · ${angka(l.angka('donasi'))} donasi · ${angka(l.angka('nasabah_aktif'))} nasabah aktif',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _KotakKas(
                          label: 'Nilai setoran',
                          nilai: rupiah(l.angka('nilai_setoran_jual')),
                          ikon: Icons.recycling,
                          warna: TemaAplikasi.hijau,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _KotakKas(
                          label: 'Penarikan',
                          nilai: rupiah(l.angka('nilai_penarikan')),
                          ikon: Icons.north_east,
                          warna: TemaAplikasi.kuningTua,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _BarisInfo('Donasi sampah', kg(l.angka('donasi_kg'))),
                        const Divider(height: 1),
                        _BarisInfo('Penjemputan selesai', angka(l.angka('jemput_selesai'))),
                        const Divider(height: 1),
                        _BarisInfo(
                          'Dijual ke pengepul',
                          '${kg(l.angka('pengepul_kg'))} · ${rupiah(l.angka('nilai_pengepul'))}',
                        ),
                        const Divider(height: 1),
                        _BarisInfo('Saldo nasabah saat ini', rupiah(l.angka('saldo_nasabah'))),
                      ],
                    ),
                  ),
                  if (l.perJenis.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const Text('Per jenis sampah', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final (i, j) in l.perJenis.indexed) ...[
                            if (i > 0) const Divider(height: 1),
                            _BarisInfo(
                              j.nama,
                              kg(j.jualKg + j.donasiKg),
                              keterangan: 'Dibeli ${rupiah(j.nilaiBeli)} · dijual ${kg(j.keluarKg)} (${rupiah(j.nilaiJual)})',
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (l.perNasabah.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const Text('Nasabah teraktif', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final (i, n) in l.perNasabah.take(10).indexed) ...[
                            if (i > 0) const Divider(height: 1, indent: 72),
                            ListTile(
                              leading: FotoProfil(nama: n.nama, url: n.fotoUrl, ukuran: 42),
                              title: Text(n.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text('${n.jumlahSetor} kali setor · ${rupiah(n.totalNilai)}', style: const TextStyle(fontSize: 12)),
                              trailing: Text(kg(n.totalKg), style: const TextStyle(fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _mengunduh ? null : _unduh,
                    icon: _mengunduh
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.download_outlined),
                    label: const Text('Unduh laporan (Excel/CSV)'),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Berkas berisi ringkasan, rincian per jenis sampah, dan per nasabah. Bisa dibuka di Excel atau Google Sheets.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                  ),
                ],
              ],
            );
          },
        ),
      );
}

class _KartuJumlah extends StatelessWidget {
  const _KartuJumlah({required this.judul, required this.nilai, required this.keterangan, this.penting = false});

  final String judul;
  final String nilai;
  final String keterangan;
  final bool penting;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: TemaAplikasi.hijauPekat,
                  image: corakTapis,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(judul, style: const TextStyle(color: Color(0xFFD5EBDC), fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                nilai,
                style: TextStyle(
                  color: penting ? TemaAplikasi.limau : Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.5,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(keterangan, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
      );
}

class _KotakKas extends StatelessWidget {
  const _KotakKas({required this.label, required this.nilai, required this.ikon, required this.warna});

  final String label;
  final String nilai;
  final IconData ikon;
  final Color warna;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(ikon, color: warna, size: 20),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(nilai, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: warna)),
              ),
              Text(label, style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup)),
            ],
          ),
        ),
      );
}

class _BarisInfo extends StatelessWidget {
  const _BarisInfo(this.label, this.nilai, {this.keterangan});

  final String label;
  final String nilai;
  final String? keterangan;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label, style: const TextStyle(fontSize: 13.5)),
        subtitle: keterangan == null ? null : Text(keterangan!, style: const TextStyle(fontSize: 11.5)),
        trailing: Text(nilai, style: const TextStyle(fontWeight: FontWeight.w800)),
      );
}
