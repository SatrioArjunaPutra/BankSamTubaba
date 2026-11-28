import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/daftar_berhalaman.dart';
import '../../core/foto_profil.dart';
import '../../core/format.dart';
import '../../core/komponen_ui.dart';
import '../../core/logo_aplikasi.dart';
import '../../core/profil_ui.dart';
import '../../core/models/bank_sampah.dart';
import '../../core/models/transaksi.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../akun/akun_pages.dart';
import '../auth/auth_controller.dart';
import '../berita/berita_pages.dart';
import '../jemput/penilaian_jemput.dart';
import '../berita/berita_repository.dart';
import '../preloved/chat_pages.dart';
import '../preloved/preloved_tab.dart';
import 'warga_providers.dart';
import '../pemberitahuan/pemberitahuan_pages.dart';
import '../../core/models/pemberitahuan.dart';

/// Kerangka warga: Beranda, Pesan, Jemput, Preloved, Profil.
class WargaShell extends ConsumerStatefulWidget {
  const WargaShell({super.key});

  @override
  ConsumerState<WargaShell> createState() => _WargaShellState();
}

class _WargaShellState extends ConsumerState<WargaShell> {
  int _tab = 0;
  final _daftarJemput = GlobalKey<DaftarBerhalamanState<Penjemputan>>();
  final _preloved = GlobalKey<PrelovedTabState>();

  Future<void> _jualBarang() async {
    if (await context.push<bool>('/warga/preloved/jual') == true) {
      _preloved.currentState?.segarkan();
    }
  }

  /// Pesan belum dibaca (bentor + preloved) untuk angka di tab Pesan.
  int _belumDibaca = 0;

  Future<void> _mintaJemput() async {
    final dibuat = await context.push<bool>('/warga/jemput/baru');
    if (dibuat == true && mounted) {
      setState(() => _tab = 1);
      _daftarJemput.currentState?.segarkan();
    }
  }

  /// Buka halaman yang dirujuk pemberitahuan warga.
  void _bukaPemberitahuan(Pemberitahuan p) {
    if (p.tujuan['pesan_jemput'] case final id?) {
      context.push('/warga/jemput/$id/chat');
    } else if (p.tujuan.containsKey('penjemputan')) {
      setState(() => _tab = 1);
      _daftarJemput.currentState?.segarkan();
    } else if (p.tujuan.containsKey('setoran')) {
      context.push('/warga/riwayat');
    } else if (p.tujuan.containsKey('penarikan')) {
      context.push('/warga/penarikan');
    } else if (p.tujuan.containsKey('preloved')) {
      context.push('/warga/preloved/saya');
    }
  }

  @override
  Widget build(BuildContext context) {
    final halaman = [
      BerandaWarga(
        bukaPenjemputan: () => setState(() => _tab = 1),
        bukaPreloved: () => setState(() => _tab = 2),
        mintaJemput: _mintaJemput,
        bukaPemberitahuan: _bukaPemberitahuan,
      ),
      Column(
        children: [
          const KepalaKain(judul: 'Penjemputan', keterangan: 'Status permintaan jemput sampahmu'),
          Expanded(child: DaftarJemputWarga(daftarKey: _daftarJemput, onMintaJemput: _mintaJemput)),
        ],
      ),
      PrelovedTab(key: _preloved),
      Column(
        children: [
          const KepalaKain(judul: 'Pesan', keterangan: 'Chat dengan bentor dan sesama warga'),
          Expanded(
            child: DaftarChatTab(
              aktif: _tab == 3,
              sertakanJemput: true,
              onBelumDibaca: (n) {
                if (n != _belumDibaca) setState(() => _belumDibaca = n);
              },
            ),
          ),
        ],
      ),
      const ProfilWarga(),
    ];

    return Scaffold(
      extendBody: true,
      // Tiap tab memakai kepala kain sendiri yang menyatu dengan bilah status
      body: PindahTab(
        indeks: _tab,
        child: IndexedStack(index: _tab, children: halaman),
      ),
      floatingActionButton: switch (_tab) {
        2 => FloatingActionButton.extended(
          onPressed: _jualBarang,
          icon: const Icon(Icons.add_a_photo_outlined),
          label: const Text('Jual Barang'),
        ),
        _ => null,
      },
      bottomNavigationBar: NavigasiPill(
        index: switch (_tab) {
          3 => 1,
          1 => 2,
          2 => 3,
          4 => 4,
          _ => 0,
        },
        aksiTengah: 2,
        labelTengah: 'Jemput',
        onPilih: (i) {
          if (i == 2) {
            _mintaJemput();
          } else {
            setState(() => _tab = [0, 3, 1, 2, 4][i]);
          }
        },
        angka: {1: _belumDibaca},
        tujuan: const [
          (ikon: Icons.home_outlined, label: 'Beranda'),
          (ikon: Icons.chat_bubble_outline, label: 'Pesan'),
          (ikon: Icons.local_shipping_outlined, label: 'Pesan jemput sampah'),
          (ikon: Icons.storefront_outlined, label: 'Preloved'),
          (ikon: Icons.person_outline, label: 'Profil'),
        ],
      ),
    );
  }
}

class BerandaWarga extends ConsumerStatefulWidget {
  const BerandaWarga({
    super.key,
    required this.bukaPenjemputan,
    required this.bukaPreloved,
    required this.mintaJemput,
    required this.bukaPemberitahuan,
  });
  final VoidCallback bukaPenjemputan;
  final VoidCallback bukaPreloved;
  final VoidCallback mintaJemput;
  final ValueChanged<Pemberitahuan> bukaPemberitahuan;

  @override
  ConsumerState<BerandaWarga> createState() => _BerandaWargaState();
}

class _BerandaWargaState extends ConsumerState<BerandaWarga> {
  final _kunciHarga = GlobalKey();

  /// Menggulir ke bagian harga di beranda; bila belum terpasang, buka daftar bank sampah.
  void _lihatHarga() {
    final tujuan = _kunciHarga.currentContext;
    if (tujuan == null) {
      context.push('/warga/cari');
      return;
    }
    Scrollable.ensureVisible(
      tujuan,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: .05,
    );
  }

  @override
  Widget build(BuildContext context) {
    final mintaJemput = widget.mintaJemput;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(saldoProvider);
        ref.invalidate(beritaTerbaruProvider);
        ref.invalidate(bankTerdekatRumahProvider);
        await ref.read(saldoProvider.future);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        // Bagian beranda tetap terpasang, jadi animasi masuknya tidak berulang saat digulir
        scrollCacheExtent: const ScrollCacheExtent.pixels(2000),
        padding: paddingAman(context, dasar: const EdgeInsets.only(bottom: 20)),
        children: [
          _HeaderBeranda(bukaPemberitahuan: widget.bukaPemberitahuan),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MunculBertahap(
                  urutan: 1,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MenuKotak(
                        label: 'Cara setor',
                        gambar: 'setor',
                        onTap: () => _bukaCaraSetor(context, mintaJemput: mintaJemput),
                      ),
                      MenuKotak(
                        label: 'Donasi',
                        gambar: 'donasi',
                        onTap: () => context.push('/warga/donasi'),
                      ),
                      // Satu-satunya jalan ke daftar status jemput; tombol Jemput di navigasi membuat permintaan baru
                      MenuKotak(
                        label: 'Jemputan',
                        gambar: 'jemput',
                        onTap: widget.bukaPenjemputan,
                      ),
                      MenuKotak(
                        label: 'Cek harga',
                        gambar: 'dompet',
                        onTap: _lihatHarga,
                      ),
                    ],
                  ),
                ),
                const _KartuBankTerdekat(),
                const SizedBox(height: 18),
                MunculBertahap(
                  urutan: 2,
                  child: _BannerAjakan(
                    label: 'LAYANAN JEMPUT',
                    labelKedua: 'Bentor bank sampah',
                    judul: 'Sampah menumpuk? Minta dijemput dari rumah',
                    isi: 'Pilih bank sampah, tandai lokasi, lalu bentor datang menjemput.',
                    tombol: 'Minta jemput',
                    kain: true,
                    ikon: Icons.local_shipping_outlined,
                    onTap: mintaJemput,
                  ),
                ),
                const SizedBox(height: 14),
                MunculBertahap(
                  urutan: 3,
                  child: _BannerAjakan(
                    label: 'PRELOVED WARGA',
                    labelKedua: 'Transaksi COD',
                    judul: 'Barang tak terpakai bisa jadi uang',
                    isi: 'Foto barangnya, beri harga, dan tunggu pembeli menghubungimu.',
                    tombol: 'Jual barang',
                    kain: false,
                    ikon: Icons.sell_outlined,
                    onTap: () => context.push('/warga/preloved/jual'),
                  ),
                ),
                const SizedBox(height: 20),
                MunculBertahap(urutan: 4, child: KeyedSubtree(key: _kunciHarga, child: const _HargaHariIni())),
                const BeritaBeranda(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Header hijau penuh sampai bilah status: cari, merek, ilustrasi bentor, lalu kartu sapaan dan saldo.
class _HeaderBeranda extends ConsumerWidget {
  const _HeaderBeranda({required this.bukaPemberitahuan});

  final ValueChanged<Pemberitahuan> bukaPemberitahuan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final atas = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Stack(
        children: [
          // Kain corak Tubaba sampai bilah status, sama dengan web
          Container(height: atas + 300, decoration: kainTubaba),
          Padding(
            padding: EdgeInsets.fromLTRB(20, atas + 12, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: 'Cari bank sampah',
                        excludeSemantics: true,
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(28),
                            onTap: () => context.push('/warga/cari'),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                              child: Row(
                                children: [
                                  Icon(Icons.search, color: TemaAplikasi.redup),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Cari bank sampah terdekat…',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: TemaAplikasi.redup, fontSize: 14),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      child: LoncengPemberitahuan(onBuka: bukaPemberitahuan),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 50,
                                height: 50,
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                                child: const LogoAplikasi(ukuran: 40),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        'Bank Sampah',
                                        style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, height: 1.05),
                                      ),
                                    ),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        'KABUPATEN TULANG BAWANG BARAT',
                                        style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: .6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Tabung sampah, minta jemput, dan jual barang bekas',
                            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 10),
                          // Alur singkat menabung sampah; mengecil di layar sempit agar tidak meluap
                          const FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                _Langkah(ikon: Icons.recycling, teks: 'Pilah'),
                                _Panah(),
                                _Langkah(ikon: Icons.scale_outlined, teks: 'Timbang'),
                                _Panah(),
                                _Langkah(ikon: Icons.savings_outlined, teks: 'Tabung'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Image.asset(
                        'assets/illustrations/ikon/jemput.png',
                        width: 108,
                        height: 108,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const MunculBertahap(child: SizedBox(width: double.infinity, child: _KartuSapaan())),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu langkah menabung sampah di header: ikon dan label dalam pil gelap tipis.
class _Langkah extends StatelessWidget {
  const _Langkah({required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(5, 5, 11, 5),
        decoration: BoxDecoration(
          color: TemaAplikasi.hijauPekat.withValues(alpha: .35),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: .18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(color: TemaAplikasi.limau, shape: BoxShape.circle),
              child: Icon(ikon, size: 14, color: TemaAplikasi.hijauPekat),
            ),
            const SizedBox(width: 6),
            Text(teks, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ],
        ),
      );
}

class _Panah extends StatelessWidget {
  const _Panah();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 3),
        child: Icon(Icons.chevron_right, size: 18, color: Color(0xB3FFFFFF)),
      );
}

/// Kartu putih berisi sapaan, saldo, dan tombol tarik saldo.
class _KartuSapaan extends ConsumerWidget {
  const _KartuSapaan();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saldo = ref.watch(saldoProvider);
    final nama = (ref.watch(authProvider).value?.name ?? 'Warga').trim().split(' ').first;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: TemaAplikasi.garisHijau, width: 1.5),
        boxShadow: [
          BoxShadow(color: TemaAplikasi.hijauPekat.withValues(alpha: .14), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: TampilanAsync(
          nilai: saldo,
          onUlang: () => ref.invalidate(saldoProvider),
          data: (s) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Halo, $nama 👋',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(20)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: TemaAplikasi.hijau),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          sapaanWaktu().replaceAll(',', ''),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: TemaAplikasi.hijauPekat),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24, color: TemaAplikasi.hijauLembut),
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(14)),
                    child: Image.asset('assets/illustrations/ikon/dompet.png', excludeFromSemantics: true),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Saldo tabungan',
                          style: TextStyle(color: TemaAplikasi.redup, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        // Saldo besar mengecil agar tetap satu baris
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: AngkaNaik(
                            nilai: s.total,
                            format: rupiah,
                            style: const TextStyle(
                              color: TemaAplikasi.hijauPekat,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.6,
                            ),
                          ),
                        ),
                        Text(
                          _keteranganSaldo(s.daftar.where((b) => b.saldo > 0).length),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: TemaAplikasi.redup),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    // Tema bawaan membuat tombol selebar layar; di dalam Row lebarnya harus dibatasi
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () async {
                      await context.push('/warga/penarikan');
                      ref.invalidate(saldoProvider);
                    },
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: const Text('Tarik saldo'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner ajakan bergradasi dengan label kecil, judul, dan tombol putih.
class _BannerAjakan extends StatelessWidget {
  const _BannerAjakan({
    required this.label,
    required this.labelKedua,
    required this.judul,
    required this.isi,
    required this.tombol,
    required this.kain,
    required this.ikon,
    required this.onTap,
  });

  final String label;
  final String labelKedua;
  final String judul;
  final String isi;
  final String tombol;

  /// true: kain corak Tubaba gelap; false: kain versi terang agar tidak bertumpuk dua bidang hijau tua.
  final bool kain;
  final IconData ikon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final teks = kain ? Colors.white : TemaAplikasi.hijauPekat;
    return ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: DecoratedBox(
          decoration: kain
              ? kainTubaba
              : kainTubabaTerang.copyWith(
                  border: Border.all(color: TemaAplikasi.hijauPucat),
                  borderRadius: BorderRadius.circular(22),
                ),
          child: Stack(
            children: [
              Positioned(
                right: -18,
                bottom: -18,
                child: Icon(ikon, size: 120, color: teks.withValues(alpha: kain ? .10 : .07)),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _Label(
                          label,
                          latar: kain ? TemaAplikasi.limau : TemaAplikasi.hijauPekat,
                          warna: kain ? TemaAplikasi.hijauPekat : TemaAplikasi.limau,
                        ),
                        _Label(
                          labelKedua,
                          latar: kain ? Colors.white.withValues(alpha: .18) : Colors.white,
                          warna: teks,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      judul,
                      style: TextStyle(color: teks, fontSize: 18, fontWeight: FontWeight.w800, height: 1.25),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isi,
                      style: TextStyle(color: kain ? Colors.white70 : TemaAplikasi.redup, fontSize: 12.5),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: kain ? Colors.white : TemaAplikasi.hijauPekat,
                        foregroundColor: kain ? TemaAplikasi.hijauPekat : Colors.white,
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: onTap,
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.arrow_forward, size: 18),
                      label: Text(tombol),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.teks, {required this.latar, required this.warna});

  final String teks;
  final Color latar;
  final Color warna;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: latar, borderRadius: BorderRadius.circular(8)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(teks, style: TextStyle(color: warna, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .4)),
        ),
      );
}

class _HargaHariIni extends ConsumerStatefulWidget {
  const _HargaHariIni();
  @override
  ConsumerState<_HargaHariIni> createState() => _HargaHariIniState();
}

class _HargaHariIniState extends ConsumerState<_HargaHariIni> {
  int? _bank;

  /// Bank tempat saldo terbesar warga, lalu bank terdekat dari rumah, lalu yang pertama.
  int? _bankUtama(List<BankSampah> daftar) {
    bool tersedia(int? id) => daftar.any((b) => b.id == id);
    final saldo = [...?ref.watch(saldoProvider).value?.daftar.where((s) => s.saldo > 0 && tersedia(s.bankSampahId))]
      ..sort((a, b) => b.saldo.compareTo(a.saldo));
    if (saldo.isNotEmpty) return saldo.first.bankSampahId;
    final terdekat = ref.watch(bankTerdekatRumahProvider).value?.id;
    return tersedia(terdekat) ? terdekat : daftar.firstOrNull?.id;
  }

  @override
  Widget build(BuildContext context) {
    final pilihan = ref.watch(pilihanBankProvider);
    final daftar = pilihan.value ?? [];
    final id = _bank ?? _bankUtama(daftar);
    final detail = id == null ? null : ref.watch(detailBankProvider(id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        JudulBagian(
          'Harga sampah hari ini',
          aksi: 'Lihat semua',
          onTap: () => context.push('/warga/cari'),
        ),
        if (daftar.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6, bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: TemaAplikasi.garis),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.storefront_outlined, size: 19, color: TemaAplikasi.hijau),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: id,
                isDense: true,
                isExpanded: true,
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: TemaAplikasi.teks,
                ),
                items: [
                  for (final b in daftar)
                    DropdownMenuItem(
                      value: b.id,
                      child: Text(
                        b.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _bank = v),
              ),
                  ),
                ),
              ],
            ),
          ),
        if (pilihan.isLoading || detail?.isLoading == true)
          const LinearProgressIndicator(minHeight: 2)
        else if (pilihan.hasError || detail?.hasError == true)
          TextButton(
            onPressed: () => ref.invalidate(pilihanBankProvider),
            child: const Text('Coba muat harga lagi'),
          )
        else if (detail?.value?.harga.isNotEmpty == true)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final h in detail!.value!.harga.take(6))
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Container(
                      width: 134,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: TemaAplikasi.garis),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          IlustrasiReferensi(
                            ilustrasiJenis(h.nama),
                            ukuran: 36,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            h.nama,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            h.hargaPerKg == null
                                ? 'Belum diatur'
                                : '${rupiah(h.hargaPerKg)}/kg',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          )
        else
          const KartuKosong(
            ikon: Icons.sell_outlined,
            judul: 'Harga belum tersedia',
            keterangan: 'Bank sampah ini belum mengatur harga. Coba pilih bank sampah lain.',
          ),
      ],
    );
  }
}

class ProfilWarga extends ConsumerWidget {
  const ProfilWarga({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    final saldo = ref.watch(saldoProvider);
    final daftar = saldo.value?.daftar ?? const <Saldo>[];
    final jumlahBank = daftar.length;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(saldoProvider);
        await ref.read(saldoProvider.future);
      },
      child: ListView(
        padding: paddingAman(context, dasar: const EdgeInsets.only(bottom: 24)),
        children: [
          KepalaProfil(
            nama: user?.name ?? 'Warga',
            keterangan: user?.phone ?? user?.email ?? '',
            label: ['Warga', if (jumlahBank > 0) 'Nasabah di $jumlahBank bank sampah'],
            fotoUrl: user?.fotoUrl,
            onUbahFoto: () => ubahFotoProfil(context, ref),
            onUbah: () => context.push('/akun'),
            kartu: _KartuSaldoProfil(total: saldo.value?.total),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (user != null && user.lat == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: KartuAjakan(
                      ikon: Icons.add_location_alt_outlined,
                      warna: TemaAplikasi.kuningTua,
                      latar: const Color(0xFFFEF3C7),
                      judul: 'Titik rumah belum ditandai',
                      keterangan: 'Tandai agar bentor mudah menemukan rumahmu.',
                      onTap: () => context.push('/akun'),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 22, left: 4, bottom: 8),
                  child: Text(
                    'SALDO PER BANK SAMPAH',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .6, color: TemaAplikasi.redup),
                  ),
                ),
                TampilanAsync(
                  nilai: saldo,
                  onUlang: () => ref.invalidate(saldoProvider),
                  data: (s) => Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: s.daftar.isEmpty
                        ? const ListTile(
                            title: Text('Belum ada saldo', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                            subtitle: Text('Setor sampah ke bank sampah untuk mulai menabung.'),
                          )
                        : Column(
                            children: [
                              for (final (i, b) in s.daftar.indexed) ...[
                                if (i > 0) const Divider(height: 1, indent: 64),
                                _BarisSaldoBank(saldo: b),
                              ],
                            ],
                          ),
                  ),
                ),
                GrupPengaturan('Akun', [
                  ButirPengaturan(
                    Icons.emoji_events_outlined,
                    'Pencapaianku',
                    keterangan: 'Total sampah yang disetor dan lencana',
                    onTap: () => context.push('/warga/pencapaian'),
                  ),
                  ButirPengaturan(Icons.person_outline, 'Ubah profil', onTap: () => context.push('/akun')),
                  ButirPengaturan(
                    Icons.location_on_outlined,
                    'Alamat dan titik jemput',
                    keterangan: user?.alamat,
                    onTap: () => context.push('/akun'),
                  ),
                ]),
                GrupPengaturan('Keamanan', [
                  ButirPengaturan(Icons.lock_outline, 'Ganti password', onTap: () => context.push('/akun/password')),
                  ButirPengaturan(
                    Icons.devices_outlined,
                    'Perangkat aktif',
                    keterangan: 'Lihat dan keluarkan perangkat lain',
                    onTap: () => context.push('/akun/perangkat'),
                  ),
                ]),
                GrupPengaturan('Bantuan', [
                  ButirPengaturan(
                    Icons.live_help_outlined,
                    'Pusat bantuan',
                    keterangan: 'Menabung, tarik saldo, jemput, dan preloved',
                    onTap: () => context.push('/akun/bantuan'),
                  ),
                  ButirPengaturan(
                    Icons.help_outline,
                    'Cara menabung sampah',
                    onTap: () => _bukaCaraSetor(context, mintaJemput: () => context.push('/warga/jemput/baru')),
                  ),
                  ButirPengaturan(
                    Icons.support_agent_outlined,
                    'Hubungi bank sampah',
                    keterangan: 'Termasuk untuk reset password',
                    onTap: () => _pilihBankDihubungi(context, daftar),
                  ),
                ]),
                GrupPengaturan('Privasi dan data', [
                  ButirPengaturan(Icons.privacy_tip_outlined, 'Kebijakan privasi', onTap: () => context.push('/akun/privasi')),
                  ButirPengaturan(Icons.info_outline, 'Tentang aplikasi', onTap: () => context.push('/akun/tentang')),
                  ButirPengaturan(Icons.delete_outline, 'Hapus akun', onTap: () => context.push('/akun/hapus')),
                ]),
                KakiProfil(onKeluar: () => ref.read(authProvider.notifier).logout()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Total saldo dengan jalan pintas tarik saldo dan riwayat.
class _KartuSaldoProfil extends StatelessWidget {
  const _KartuSaldoProfil({required this.total});

  final double? total;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Container(
            width: 46,
            height: 46,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(14)),
            child: Image.asset('assets/illustrations/ikon/dompet.png', excludeFromSemantics: true),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Total saldo', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: TemaAplikasi.redup)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    total == null ? '…' : rupiah(total),
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -.5, color: TemaAplikasi.hijauPekat),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => context.push('/warga/penarikan'),
              icon: const Icon(Icons.north_east, size: 18),
              label: const Text('Tarik saldo'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => context.push('/warga/riwayat'),
              icon: const Icon(Icons.history, size: 18),
              label: const Text('Riwayat'),
            ),
          ),
        ],
      ),
    ],
  );
}

/// Satu bank tempat warga menabung; saldo Rp 0 ditampilkan redup.
class _BarisSaldoBank extends StatelessWidget {
  const _BarisSaldoBank({required this.saldo});

  final Saldo saldo;

  @override
  Widget build(BuildContext context) {
    final kosong = saldo.saldo <= 0;
    return ListTile(
      onTap: () => context.push('/warga/bank/${saldo.bankSampahId}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: FotoBank(url: saldo.bankSampah?.fotoUrl, ukuran: 38, redup: kosong),
      title: Text(
        saldo.bankSampah?.nama ?? 'Bank sampah',
        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kosong ? TemaAplikasi.redup : null),
      ),
      trailing: Text(
        rupiah(saldo.saldo),
        style: TextStyle(fontWeight: FontWeight.w800, color: kosong ? TemaAplikasi.redup : TemaAplikasi.hijauPekat),
      ),
    );
  }
}

/// Jarak rumah ke bank sampah terdekat, atau ajakan menandai titik rumah.
class _KartuBankTerdekat extends ConsumerWidget {
  const _KartuBankTerdekat();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    if (user?.lat == null || user?.lng == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: KartuAjakan(
          ikon: Icons.add_location_alt_outlined,
          warna: const Color(0xFFB45309),
          latar: const Color(0xFFFEF3C7),
          judul: 'Tandai titik rumahmu',
          keterangan: 'Agar jarak ke bank sampah terdekat bisa dihitung.',
          onTap: () => context.push('/akun'),
        ),
      );
    }
    final bank = ref.watch(bankTerdekatRumahProvider).value;
    if (bank == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: KartuAjakan(
        ikon: Icons.near_me_outlined,
        warna: TemaAplikasi.hijau,
        latar: TemaAplikasi.hijauLembut,
        judul: bank.nama,
        keterangan: 'Bank sampah terdekat, ${jarakKm(bank.jarakKm ?? 0)} dari rumahmu.',
        onTap: () => context.push('/warga/bank/${bank.id}'),
      ),
    );
  }
}

class KartuSetoran extends StatelessWidget {
  const KartuSetoran({
    super.key,
    required this.setoran,
    this.tampilkanWarga = false,
    this.onBatalkan,
  });

  final Setoran setoran;
  final bool tampilkanWarga;

  /// Hanya diisi di aplikasi operator.
  final VoidCallback? onBatalkan;

  @override
  Widget build(BuildContext context) {
    final s = setoran;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: const Border(),
        tilePadding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: s.dibatalkan
                ? TemaAplikasi.latar
                : s.donasi
                ? TemaAplikasi.garisHijau
                : TemaAplikasi.hijauLembut,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(
            s.dibatalkan
                ? Icons.cancel_outlined
                : s.donasi
                ? Icons.volunteer_activism
                : Icons.recycling,
            size: 21,
            color: s.dibatalkan
                ? TemaAplikasi.redup
                : s.donasi
                ? TemaAplikasi.hijauPekat
                : TemaAplikasi.hijau,
          ),
        ),
        title: Text(
          tampilkanWarga ? (s.namaWarga ?? '-') : namaBankRingkas(s.bankSampah?.nama ?? '-'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${tanggalRingkas(s.createdAt)} · ${kg(s.totalKg).replaceAll(' ', '\u00A0')}',
          style: const TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
        ),
        trailing: Text(
          s.dibatalkan
              ? 'Dibatalkan'
              : s.donasi
              ? 'Donasi'
              : '+${rupiah(s.totalNilai)}',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: s.dibatalkan
                ? TemaAplikasi.redup
                : s.donasi
                ? TemaAplikasi.hijauPekat
                : TemaAplikasi.hijau,
          ),
        ),
        children: [
          if (s.dibatalkan)
            ListTile(
              dense: true,
              leading: const Icon(Icons.info_outline),
              title: const Text('Setoran ini dibatalkan'),
              subtitle: Text(s.alasanBatal ?? '-'),
            ),
          for (final i in s.items)
            ListTile(
              dense: true,
              title: Text(i.nama),
              subtitle: Text(
                s.donasi
                    ? kg(i.beratKg)
                    : '${kg(i.beratKg)} × ${rupiah(i.hargaPerKg)}',
              ),
              trailing: s.donasi ? null : Text(rupiah(i.subtotal)),
            ),
          if (onBatalkan != null && !s.dibatalkan)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onBatalkan,
                icon: const Icon(Icons.undo),
                label: const Text('Batalkan setoran'),
              ),
            ),
        ],
      ),
    );
  }
}

/// Satu baris keterangan berikon kecil di kartu penjemputan.
class _BarisInfo extends StatelessWidget {
  const _BarisInfo(this.ikon, this.teks, {this.tebal = false});

  final IconData ikon;
  final String teks;
  final bool tebal;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(ikon, size: 16, color: tebal ? TemaAplikasi.hijau : TemaAplikasi.redup),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                teks,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: tebal ? FontWeight.w700 : FontWeight.w400,
                  color: tebal ? TemaAplikasi.hijauPekat : TemaAplikasi.teks,
                ),
              ),
            ),
          ],
        ),
      );
}

class DaftarJemputWarga extends ConsumerWidget {
  const DaftarJemputWarga({super.key, this.daftarKey, this.onMintaJemput});

  final GlobalKey<DaftarBerhalamanState<Penjemputan>>? daftarKey;

  /// Tombol di keadaan kosong; tombol Jemput di navigasi tetap jalan utamanya.
  final VoidCallback? onMintaJemput;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DaftarBerhalaman<Penjemputan>(
      key: daftarKey,
      muat: (hal) =>
          ref.read(wargaRepositoryProvider).penjemputan(halaman: hal),
      kosong: 'Belum ada permintaan jemput\nSampah menumpuk di rumah? Bentor bank sampah bisa menjemputnya.',
      kosongGambar: 'jemput',
      kosongAksi: onMintaJemput == null ? null : 'Minta jemput',
      onKosongAksi: onMintaJemput,
      itemBuilder: (context, p, segarkan) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      p.bankSampah?.nama ?? '-',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  LabelStatus(
                    p.sudahSampai ? 'Bentor sudah sampai' : (labelStatusJemput[p.status] ?? p.status),
                    warna: warnaStatus(p.status),
                  ),
                ],
              ),
              _TahapJemputWarga(status: p.status, sampai: p.sudahSampai),
              const SizedBox(height: 6),
              _BarisInfo(Icons.place_outlined, p.alamat),
              if (p.createdAt != null) _BarisInfo(Icons.schedule_outlined, 'Diajukan ${jadwalRamah(p.createdAt!)}'),
              if (p.jadwalAt != null)
                _BarisInfo(
                  Icons.event_available_outlined,
                  // Hitung mundur hanya selagi bentor belum datang
                  'Jadwal ${jadwalRamah(p.jadwalAt!)}'
                  '${const {'dijadwalkan', 'menuju'}.contains(p.status) && !p.sudahSampai ? ' · ${sisaWaktu(p.jadwalAt!)}' : ''}',
                  tebal: true,
                ),
              if (p.status == 'dijadwalkan' && p.diterimaAt != null)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, size: 16, color: TemaAplikasi.hijau),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Bentor sudah menerima tugasmu',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: TemaAplikasi.hijau),
                        ),
                      ),
                    ],
                  ),
                ),
              // Seperti "driver sudah tiba": warga diminta menyerahkan sampahnya
              if (p.sudahSampai)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(12)),
                  child: const Row(
                    children: [
                      Icon(Icons.where_to_vote, size: 18, color: TemaAplikasi.hijau),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Bentor sudah sampai di lokasimu. Serahkan sampahmu untuk ditimbang.',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: TemaAplikasi.hijauPekat),
                        ),
                      ),
                    ],
                  ),
                ),
              if (p.driver != null && _bisaHubungiBentor(p))
                _KontakBentor(penjemputan: p)
              else if (p.driver != null)
                Text('Bentor: ${p.driver!.name} (${p.platNomor ?? '-'})'),
              if (p.status == 'diajukan' && p.kendala != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Penjemputan tertunda: ${p.kendala}. Bank sampah akan menjadwalkan ulang.',
                    style: const TextStyle(fontSize: 12.5, color: TemaAplikasi.kuningTua),
                  ),
                ),
              if (p.alasanTolak != null)
                Text(
                  'Alasan ditolak: ${p.alasanTolak}',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (p.rating != null)
                RingkasPenilaian(rating: p.rating!, ulasan: p.ulasan)
              else if (p.status == 'selesai')
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () async {
                      final nilai = await mintaPenilaian(context);
                      if (nilai == null || !context.mounted) return;
                      final ok = await jalankan(
                        context,
                        () => ref.read(wargaRepositoryProvider).nilaiJemput(p.id, nilai.rating, nilai.ulasan),
                        sukses: 'Terima kasih atas penilaianmu.',
                      );
                      if (ok) segarkan();
                    },
                    icon: const Icon(Icons.star_outline_rounded),
                    label: const Text('Beri nilai'),
                  ),
                ),
              if (p.status == 'diajukan')
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () async {
                      if (!await konfirmasi(
                        context,
                        'Batalkan permintaan?',
                        'Permintaan jemput ini akan dibatalkan.',
                        ya: 'Batalkan',
                      )) {
                        return;
                      }
                      if (!context.mounted) return;
                      final ok = await jalankan(
                        context,
                        () =>
                            ref.read(wargaRepositoryProvider).batalJemput(p.id),
                        sukses: 'Permintaan jemput dibatalkan.',
                      );
                      if (ok) segarkan();
                    },
                    child: const Text('Batalkan'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pelacak lima tahap penjemputan untuk warga, seperti pelacak pesanan.
/// Tidak tampil untuk permintaan yang ditolak atau dibatalkan.
class _TahapJemputWarga extends StatelessWidget {
  const _TahapJemputWarga({required this.status, this.sampai = false});

  final String status;

  /// Bentor sudah tiba: tahap "Menuju" ditampilkan sebagai "Sampai".
  final bool sampai;

  @override
  Widget build(BuildContext context) {
    final tahap = ['Diajukan', 'Dijadwalkan', sampai ? 'Sampai' : 'Menuju', 'Diambil', 'Selesai'];
    final kini = switch (status) {
      'diajukan' => 0,
      'dijadwalkan' => 1,
      'menuju' => 2,
      'diambil' => 3,
      'selesai' => 4,
      _ => -1,
    };
    if (kini < 0) return const SizedBox.shrink();
    return Semantics(
      label: 'Tahap ${kini + 1} dari 5: ${tahap[kini]}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < tahap.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= kini ? TemaAplikasi.hijau : TemaAplikasi.garis,
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        tahap[i],
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: i == kini ? FontWeight.w800 : FontWeight.w500,
                          color: i <= kini ? TemaAplikasi.hijauPekat : TemaAplikasi.redup,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Keterangan di bawah saldo: di berapa bank sampah saldo tersimpan.
String _keteranganSaldo(int jumlahBank) =>
    jumlahBank == 0 ? 'Ayo mulai menabung' : 'Di $jumlahBank bank sampah';

/// Panduan singkat menabung sampah, dengan jalan pintas ke minta jemput dan cari bank.
Future<void> _bukaCaraSetor(BuildContext context, {required VoidCallback mintaJemput}) =>
    tampilkanSheet<void>(
      context,
      (lembar) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Cara menabung sampah', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text(
                'Sampahmu ditimbang petugas, lalu nilainya masuk ke saldo.',
                style: TextStyle(fontSize: 13, color: TemaAplikasi.redup),
              ),
              const SizedBox(height: 18),
              for (final (i, (judul, isi)) in _langkahSetor.indexed)
                _ButirLangkah(nomor: i + 1, judul: judul, isi: isi, terakhir: i == _langkahSetor.length - 1),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.pop(lembar);
                    context.push('/warga/panduan');
                  },
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('Lihat panduan pilah per jenis sampah'),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(lembar);
                  mintaJemput();
                },
                icon: const Icon(Icons.local_shipping_outlined),
                label: const Text('Minta jemput'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(lembar);
                  context.push('/warga/cari');
                },
                icon: const Icon(Icons.search),
                label: const Text('Cari bank sampah terdekat'),
              ),
            ],
          ),
        ),
    );

const _langkahSetor = [
  ('Pilah dari rumah', 'Pisahkan plastik, kardus, kertas, logam, kaca, dan minyak jelantah. Usahakan bersih dan kering.'),
  ('Bawa atau minta jemput', 'Antar ke bank sampah terdekat, atau minta bentor menjemput dari rumahmu.'),
  ('Ditimbang petugas', 'Nilai sampah sesuai harga di bank sampah itu langsung masuk ke saldomu.'),
  ('Tarik saldo', 'Ajukan penarikan di aplikasi, lalu pengelola bank sampah memprosesnya.'),
];

class _ButirLangkah extends StatelessWidget {
  const _ButirLangkah({required this.nomor, required this.judul, required this.isi, required this.terakhir});

  final int nomor;
  final String judul;
  final String isi;
  final bool terakhir;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: TemaAplikasi.hijauLembut, shape: BoxShape.circle),
                  child: Text('$nomor', style: const TextStyle(color: TemaAplikasi.hijau, fontWeight: FontWeight.w800)),
                ),
                if (!terakhir) Expanded(child: Container(width: 2, color: TemaAplikasi.garisHijau)),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(judul, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(isi, style: const TextStyle(fontSize: 12.5, height: 1.4, color: TemaAplikasi.redup)),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}

/// Pilih bank sampah tempat menabung untuk dihubungi; bila belum ada, cari bank terdekat.
Future<void> _pilihBankDihubungi(BuildContext context, List<Saldo> daftar) {
  if (daftar.isEmpty) return context.push('/warga/cari');
  if (daftar.length == 1) return context.push('/warga/bank/${daftar.first.bankSampahId}');
  return tampilkanSheet<void>(
    context,
    (lembar) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 20, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Text('Hubungi bank sampah', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text(
              'Pengelola bank sampah juga bisa mereset password bila kamu lupa.',
              style: TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
            ),
          ),
          for (final s in daftar)
            ListTile(
              leading: const Icon(Icons.storefront_outlined, color: TemaAplikasi.hijau),
              title: Text(s.bankSampah?.nama ?? 'Bank sampah', style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(lembar);
                context.push('/warga/bank/${s.bankSampahId}');
              },
            ),
        ],
      ),
    ),
  );
}

/// Chat dengan bentor ditawarkan selama penjemputan berjalan.
bool _bisaHubungiBentor(Penjemputan p) => const {'dijadwalkan', 'menuju', 'diambil'}.contains(p.status);

/// Nama dan plat bentor dengan tombol chat di aplikasi dan telepon ke bank sampah.
/// Nomor pribadi bentor tidak diberikan ke warga.
class _KontakBentor extends StatelessWidget {
  const _KontakBentor({required this.penjemputan});

  final Penjemputan penjemputan;

  Future<void> _buka(BuildContext context, Uri uri, String gagal) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && context.mounted) tampilPesan(context, gagal, gagal: true);
  }

  @override
  Widget build(BuildContext context) {
    final driver = penjemputan.driver!;
    final hpBank = penjemputan.noHpBank;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
        children: [
          FotoProfil(nama: driver.name, url: driver.fotoUrl, ukuran: 42, bingkai: Colors.white),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(driver.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  'Bentor · ${penjemputan.platNomor ?? '-'}',
                  style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                ),
              ],
            ),
          ),
          IconButton.filled(
            tooltip: 'Chat bentor',
            onPressed: () => context.push('/warga/jemput/${penjemputan.id}/chat'),
            icon: const Icon(Icons.chat_bubble_outline, size: 20),
          ),
          if (hpBank != null && hpBank.isNotEmpty)
            IconButton(
              tooltip: 'Telepon bank sampah',
              color: TemaAplikasi.hijau,
              onPressed: () => _buka(context, Uri(scheme: 'tel', path: hpBank), 'Tidak bisa membuka telepon.'),
              icon: const Icon(Icons.call_outlined),
            ),
        ],
      ),
          if (penjemputan.status == 'menuju')
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 6),
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: () => context.push('/warga/jemput/${penjemputan.id}/lacak'),
                icon: const Icon(Icons.share_location, size: 18),
                label: const Text('Lacak bentor'),
              ),
            ),
        ],
      ),
    );
  }
}
