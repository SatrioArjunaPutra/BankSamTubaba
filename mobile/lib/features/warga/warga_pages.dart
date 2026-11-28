import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' show MapController;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_exception.dart';
import '../../core/daftar_berhalaman.dart';
import '../../core/format.dart';
import '../../core/foto_profil.dart';
import '../../core/komponen_ui.dart' show IlustrasiReferensi, ilustrasiJenis, kainTubaba;
import '../../core/theme.dart';
import '../../core/models/bank_sampah.dart';
import '../../core/models/transaksi.dart';
import '../../core/peta.dart';
import '../../core/wilayah_tubaba.dart';
import '../../core/repositories.dart';
import '../../core/widgets.dart';
import '../auth/auth_controller.dart';
import 'warga_providers.dart';

/// Cari bank sampah: daftar (cari nama) atau peta; tombol "Terdekat" memakai GPS.
class CariBankPage extends ConsumerStatefulWidget {
  const CariBankPage({super.key});

  @override
  ConsumerState<CariBankPage> createState() => _CariBankPageState();
}

class _CariBankPageState extends ConsumerState<CariBankPage> {
  final _daftarKey = GlobalKey<DaftarBerhalamanState<BankSampah>>();
  String _q = '';
  bool _modePeta = false;
  List<BankSampah>? _terdekat;
  LatLng? _posisi;
  bool _mencari = false;

  Future<void> _cariTerdekat() async {
    setState(() => _mencari = true);
    final hasil = await lokasiSaatIni();
    if (!mounted) return;
    final posisi = hasil.titik;
    if (posisi == null) {
      setState(() => _mencari = false);
      final pengaturan = hasil.masalah!.bukaPengaturan;
      tampilPesan(
        context,
        hasil.masalah!.pesan,
        gagal: true,
        aksi: pengaturan == null
            ? null
            : SnackBarAction(
                label: 'Pengaturan',
                textColor: Colors.white,
                onPressed: pengaturan,
              ),
      );
      return;
    }
    try {
      final hasil = await ref
          .read(umumRepositoryProvider)
          .bankTerdekat(posisi.latitude, posisi.longitude);
      setState(() {
        _posisi = posisi;
        _terdekat = hasil;
      });
    } on ApiException catch (e) {
      if (mounted) tampilPesan(context, e.pesan, gagal: true);
    } finally {
      if (mounted) setState(() => _mencari = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cari bank sampah'),
        actions: [
          IconButton(
            tooltip: _modePeta ? 'Tampilkan daftar' : 'Tampilkan peta',
            icon: Icon(_modePeta ? Icons.list : Icons.map_outlined),
            onPressed: () => setState(() => _modePeta = !_modePeta),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Nama / tiyuh',
                      prefixIcon: Icon(Icons.search),
                    ),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (v) {
                      setState(() {
                        _q = v.trim();
                        _terdekat = null;
                      });
                      _daftarKey.currentState?.segarkan();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _mencari ? null : _cariTerdekat,
                  icon: _mencari
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location),
                  label: Text(_mencari ? 'Mencari…' : 'Terdekat'),
                ),
              ],
            ),
          ),
          if (_terdekat != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_terdekat!.length} bank sampah dalam 20 km dari lokasimu',
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _terdekat = null),
                    child: const Text('Semua'),
                  ),
                ],
              ),
            ),
          Expanded(child: _modePeta ? _peta() : _daftar()),
        ],
      ),
    );
  }

  Widget _daftar() {
    if (_terdekat != null) {
      return _terdekat!.isEmpty
          ? const Kosong(pesan: 'Tidak ada bank sampah dalam 20 km.')
          : ListView.separated(
              padding: paddingAman(context, dasar: const EdgeInsets.all(12)),
              itemCount: _terdekat!.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _KartuBank(bank: _terdekat![i]),
            );
    }
    return DaftarBerhalaman<BankSampah>(
      key: _daftarKey,
      muat: (hal) => ref
          .read(umumRepositoryProvider)
          .daftarBankSampah(q: _q, halaman: hal),
      kosong: 'Bank sampah tidak ditemukan\nCoba nama tiyuh atau kecamatan lain.',
      kosongIkon: Icons.search_off_rounded,
      itemBuilder: (_, b, _) => _KartuBank(bank: b),
    );
  }

  Widget _peta() {
    // Peta menampilkan hasil terdekat, atau semua bank sampah aktif
    final daftar =
        _terdekat ?? ref.watch(pilihanBankProvider).value ?? const [];
    final lokasi = [
      for (final b in daftar.where((b) => b.lat != null && b.lng != null))
        LatLng(b.lat!, b.lng!),
    ];
    return PetaOsm(
      // Kamera awal hanya dibaca sekali: buat ulang saat posisi atau hasil berubah
      key: ValueKey('${_posisi?.latitude},${_posisi?.longitude},${_terdekat?.length}'),
      pusat: _posisi ?? pusatTubaba,
      zoom: _posisi != null ? 12 : 10,
      kontrolZoom: true,
      // Tanpa posisi, kamera memuat seluruh Tubaba walau ada titik yang keliru jauh
      batas: _posisi != null
          ? [_posisi!, ...lokasi]
          : batasTubaba,
      penanda: [
        if (_posisi != null)
          penandaPin(_posisi!, warna: const Color(0xFF2563EB), ikon: Icons.person),
      ],
      titik: [
        for (final b in daftar.where((b) => b.lat != null && b.lng != null))
          TitikPeta(
            titik: LatLng(b.lat!, b.lng!),
            label: b.nama,
            ikon: Icons.recycling,
            onTap: () => context.push('/warga/bank/${b.id}'),
          ),
      ],
    );
  }
}

class _KartuBank extends StatelessWidget {
  const _KartuBank({required this.bank});

  final BankSampah bank;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: FotoBank(url: bank.fotoUrl, ukuran: 48),
        title: Text(bank.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          [
            '${bank.tiyuh}, ${bank.kecamatan}',
            if (bank.jamBuka != null) 'Buka ${bank.jamBuka}',
          ].join('\n'),
        ),
        trailing: bank.jarakKm != null
            ? Text(jarakKm(bank.jarakKm!))
            : const Icon(Icons.chevron_right),
        onTap: () => context.push('/warga/bank/${bank.id}'),
      ),
    );
  }
}

class DetailBankPage extends ConsumerWidget {
  const DetailBankPage({super.key, required this.id});

  final int id;

  Future<void> _buka(BuildContext context, Uri uri, String gagal) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && context.mounted) tampilPesan(context, gagal, gagal: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(detailBankProvider(id));

    return Scaffold(
      appBar: AppBar(title: const Text('Bank sampah')),
      bottomNavigationBar: detail.hasValue
          ? SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: TemaAplikasi.garis)),
                ),
                child: FilledButton.icon(
                  onPressed: () => context.push('/warga/jemput/baru?bank=$id'),
                  icon: const Icon(Icons.local_shipping_outlined),
                  label: const Text('Minta jemput ke bank sampah ini'),
                ),
              ),
            )
          : null,
      body: TampilanAsync(
        nilai: detail,
        onUlang: () => ref.invalidate(detailBankProvider(id)),
        data: (b) {
          final hp = b.noHpPublik;
          return ListView(
            padding: paddingAman(context, dasar: const EdgeInsets.fromLTRB(20, 8, 20, 24)),
            children: [
              // Sampul: foto depan bank sampah, atau kain bermotif bila belum ada foto
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const DecoratedBox(decoration: kainTubaba),
                      if (b.fotoUrl != null)
                        Image.network(b.fotoUrl!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())
                      else
                        Center(child: Image.asset('assets/illustrations/bank.png', height: 120, excludeFromSemantics: true)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(b.nama, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.2)),
              const SizedBox(height: 4),
              Text(
                b.alamat ?? 'Tiyuh ${b.tiyuh}, Kec. ${b.kecamatan}',
                style: const TextStyle(fontSize: 13, color: TemaAplikasi.redup, height: 1.4),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ChipInfo(Icons.place_outlined, 'Kec. ${b.kecamatan}'),
                  _ChipInfo(Icons.schedule_outlined, b.jamBuka == null ? 'Jam buka belum diisi' : 'Buka ${b.jamBuka}'),
                  _ChipInfo(Icons.tag, b.kode),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _TombolAksiBank(
                      ikon: Icons.chat_outlined,
                      label: 'WhatsApp',
                      onTap: hp == null
                          ? null
                          : () => _buka(context, Uri.parse('https://wa.me/${nomorWhatsApp(hp)}'), 'Tidak bisa membuka WhatsApp.'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TombolAksiBank(
                      ikon: Icons.call_outlined,
                      label: 'Telepon',
                      onTap: hp == null ? null : () => _buka(context, Uri(scheme: 'tel', path: hp), 'Tidak bisa membuka telepon.'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TombolAksiBank(
                      ikon: Icons.directions_outlined,
                      label: 'Rute',
                      onTap: b.lat == null
                          ? null
                          : () => _buka(
                                context,
                                Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${b.lat},${b.lng}'),
                                'Tidak bisa membuka peta.',
                              ),
                    ),
                  ),
                ],
              ),
              if (hp == null)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Bank sampah ini belum mengisi nomor HP publik.',
                    style: TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                  ),
                ),
              const SizedBox(height: 22),
              const Text('Harga sampah per kg', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              if (b.harga.isEmpty)
                const Kosong(pesan: 'Harga belum diatur\nTanyakan harga langsung ke bank sampah ini.', ikon: Icons.sell_outlined)
              else
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (i, h) in b.harga.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 68),
                        ListTile(
                          leading: Container(
                            width: 42,
                            height: 42,
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(12)),
                            child: IlustrasiReferensi(ilustrasiJenis(h.nama), ukuran: 32),
                          ),
                          title: Text(h.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                          trailing: Text(
                            h.hargaPerKg == null ? 'Belum diatur' : '${rupiah(h.hargaPerKg)}/kg',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: h.hargaPerKg == null ? TemaAplikasi.redup : TemaAplikasi.hijauPekat,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (b.lat != null) ...[
                const SizedBox(height: 22),
                const Text('Lokasi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 180,
                    child: PetaOsm(
                      // Tidak bisa digeser, agar halaman tetap mudah digulir
                      interaktif: false,
                      kontrolZoom: true,
                      pusat: LatLng(b.lat!, b.lng!),
                      zoom: 15,
                      penanda: [penandaPin(LatLng(b.lat!, b.lng!), warna: TemaAplikasi.hijau, ikon: Icons.storefront)],
                    ),
                  ),
                ),
                if (b.koordinatEstimasi)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('Lokasi di peta masih perkiraan.', style: TextStyle(fontSize: 12, color: TemaAplikasi.redup)),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ChipInfo extends StatelessWidget {
  const _ChipInfo(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ikon, size: 15, color: TemaAplikasi.hijau),
            const SizedBox(width: 5),
            Text(teks, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: TemaAplikasi.hijauPekat)),
          ],
        ),
      );
}

/// Tombol aksi bergaya ubin: ikon di atas, label di bawah; redup bila tidak tersedia.
class _TombolAksiBank extends StatelessWidget {
  const _TombolAksiBank({required this.ikon, required this.label, required this.onTap});

  final IconData ikon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final aktif = onTap != null;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: TemaAplikasi.garis),
          ),
          child: Column(
            children: [
              Icon(ikon, color: aktif ? TemaAplikasi.hijau : TemaAplikasi.garis),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: aktif ? TemaAplikasi.teks : TemaAplikasi.redup),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Form minta jemput: pilih bank, pin lokasi (default GPS), perkiraan kg,
/// catatan, foto opsional. Kembali dengan `true` jika berhasil diajukan.
class MintaJemputPage extends ConsumerStatefulWidget {
  const MintaJemputPage({
    super.key,
    this.bankSampahId,
    this.catatanAwal,
    this.perkiraanKgAwal,
  });

  final int? bankSampahId;
  final String? catatanAwal;
  final String? perkiraanKgAwal;

  @override
  ConsumerState<MintaJemputPage> createState() => _MintaJemputPageState();
}

class _MintaJemputPageState extends ConsumerState<MintaJemputPage> {
  final _form = GlobalKey<FormState>();
  final _alamat = TextEditingController();
  final _kg = TextEditingController();
  final _catatan = TextEditingController();
  int? _bankId;

  /// Bank dipilih otomatis (terdekat dari pin), bukan oleh warga.
  bool _bankOtomatis = false;
  LatLng? _titik;
  XFile? _foto;
  Uint8List? _isiFoto;
  bool _mencariLokasi = true;
  MasalahLokasi? _masalahLokasi;
  final _peta = MapController();
  bool _mengirim = false;
  Map<String, String> _galat = {};

  @override
  void initState() {
    super.initState();
    _bankId = widget.bankSampahId;
    _catatan.text = widget.catatanAwal ?? '';
    _kg.text = widget.perkiraanKgAwal ?? '';
    _alamat.text = ref.read(authProvider).value?.alamat ?? '';
    _ambilLokasi();
  }

  @override
  void dispose() {
    _alamat.dispose();
    _kg.dispose();
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _ambilLokasi() async {
    setState(() {
      _mencariLokasi = true;
      _masalahLokasi = null;
    });
    final hasil = await lokasiSaatIni();
    if (!mounted) return;
    setState(() {
      _titik = hasil.titik ?? _titik;
      _masalahLokasi = hasil.masalah;
      _mencariLokasi = false;
    });
    // Pin baru bisa berada di luar tampilan peta: pindahkan kamera ke sana
    if (hasil.titik != null) _peta.move(hasil.titik!, 16);
  }

  Future<void> _perbesarPeta() async {
    final titik = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PilihLokasiPage(awal: _titik, judul: 'Lokasi penjemputan'),
      ),
    );
    if (titik == null || !mounted) return;
    setState(() {
      _titik = titik;
      _masalahLokasi = null;
    });
    _peta.move(titik, 16);
  }

  Future<void> _pilihFoto(ImageSource sumber) async {
    final foto = await ImagePicker().pickImage(source: sumber, maxWidth: 1600, imageQuality: 75);
    if (foto == null) return;
    final isi = await foto.readAsBytes();
    if (!mounted) return;
    if (isi.length > 2 * 1024 * 1024) {
      tampilPesan(context, 'Foto lebih dari 2 MB. Pilih foto lain.', gagal: true);
      return;
    }
    setState(() {
      _foto = foto;
      _isiFoto = isi;
    });
  }

  /// Jarak (km) bank dari pin penjemputan; null bila pin atau titik bank belum ada.
  double? _jarak(BankSampah b) => _titik == null || b.lat == null || b.lng == null
      ? null
      : const Distance().as(LengthUnit.Meter, _titik!, LatLng(b.lat!, b.lng!)) / 1000;

  List<BankSampah> _urutkan(List<BankSampah> daftar) {
    final hasil = [...daftar];
    hasil.sort((a, b) => (_jarak(a) ?? double.infinity).compareTo(_jarak(b) ?? double.infinity));
    return hasil;
  }

  Future<void> _gantiBank(List<BankSampah> daftar) async {
    final pilihan = await tampilkanSheet<int>(
      context,
      (c) => _PilihBankSheet(daftar: _urutkan(daftar), jarak: _jarak, terpilih: _bankId),
      gulir: false,
    );
    if (pilihan != null && mounted) {
      setState(() {
        _bankId = pilihan;
        _bankOtomatis = false;
        _galat.remove('bank_sampah_id');
      });
    }
  }

  Future<void> _kirim() async {
    if (_bankId == null) {
      tampilPesan(context, 'Pilih bank sampah tujuan.', gagal: true);
      return;
    }
    if (!_form.currentState!.validate()) return;
    if (_titik == null) {
      tampilPesan(context, 'Tandai lokasi penjemputan di peta.', gagal: true);
      return;
    }
    setState(() {
      _mengirim = true;
      _galat = {};
    });
    try {
      await ref.read(wargaRepositoryProvider).ajukanJemput(
            bankSampahId: _bankId!,
            alamat: _alamat.text.trim(),
            lat: _titik!.latitude,
            lng: _titik!.longitude,
            perkiraanKg: double.tryParse(_kg.text.replaceAll(',', '.')),
            catatan: _catatan.text.trim(),
            foto: _foto,
          );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      tampilPesan(context, 'Permintaan jemput berhasil diajukan.');
      context.pop(true);
    } on ApiException catch (e) {
      setState(() => _galat = e.errors);
      if (mounted) tampilPesan(context, e.pesan, gagal: true);
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bank = ref.watch(pilihanBankProvider);
    final daftar = bank.value ?? const <BankSampah>[];
    // Belum memilih: bank terdekat dari pin dipilihkan, dan diberi tanda
    if (_bankId == null && _titik != null && daftar.isNotEmpty) {
      final terdekat = _urutkan(daftar).first;
      if (_jarak(terdekat) != null) {
        _bankId = terdekat.id;
        _bankOtomatis = true;
      }
    }
    final terpilih = daftar.where((b) => b.id == _bankId).firstOrNull;
    final keyboardTerbuka = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Minta jemput')),
      bottomNavigationBar: keyboardTerbuka
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: TemaAplikasi.garis)),
                ),
                child: FilledButton.icon(
                  onPressed: _mengirim ? null : _kirim,
                  icon: _mengirim
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : const Icon(Icons.local_shipping_outlined),
                  label: Text(_mengirim ? 'Mengirim…' : 'Ajukan penjemputan'),
                ),
              ),
            ),
      body: Form(
        key: _form,
        child: ListView(
          padding: paddingAman(context, dasar: const EdgeInsets.fromLTRB(20, 8, 20, 24)),
          children: [
            const _JudulLangkah(1, 'Bank sampah tujuan', 'Bentor dari bank ini yang akan menjemput.'),
            TampilanAsync(
              nilai: bank,
              onUlang: () => ref.invalidate(pilihanBankProvider),
              data: (semua) => _KartuBankTujuan(
                bank: terpilih,
                km: terpilih == null ? null : _jarak(terpilih),
                otomatis: _bankOtomatis,
                galat: _galat['bank_sampah_id'],
                onGanti: semua.isEmpty ? null : () => _gantiBank(semua),
              ),
            ),
            const SizedBox(height: 22),
            _JudulLangkah(
              2,
              'Lokasi penjemputan',
              'Ketuk peta untuk memindahkan pin.',
              aksi: TextButton.icon(
                onPressed: _mencariLokasi ? null : _ambilLokasi,
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                icon: const Icon(Icons.my_location, size: 18),
                label: const Text('Lokasiku'),
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                height: 200,
                child: Stack(
                  children: [
                    // Tidak bisa digeser (agar halaman tetap mudah digulir); ketuk untuk memindah pin
                    PetaOsm(
                      controller: _peta,
                      interaktif: false,
                      pusat: _titik ?? pusatTubaba,
                      zoom: _titik != null ? 16 : 10,
                      penanda: [if (_titik != null) penandaPin(_titik!)],
                      onTap: (t) => setState(() => _titik = t),
                    ),
                    if (_mencariLokasi)
                      const Positioned(
                        top: 8,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(child: Center(child: LabelMencariLokasi())),
                      ),
                    // Kiri bawah: kanan bawah dipakai atribusi peta
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        elevation: 2,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: _perbesarPeta,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.open_in_full, size: 16, color: TemaAplikasi.hijauPekat),
                                SizedBox(width: 6),
                                Text(
                                  'Perbesar peta',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: TemaAplikasi.hijauPekat),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            PesanMasalahLokasi(
              masalah: _masalahLokasi,
              onCobaLagi: _ambilLokasi,
              catatan: 'Kamu juga bisa menandai lokasi langsung di peta.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _alamat,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Alamat dan patokan',
                hintText: 'Mis. rumah cat hijau sebelah masjid',
                prefixIcon: const Icon(Icons.home_outlined),
                errorText: _galat['alamat'],
              ),
              maxLines: 2,
              minLines: 1,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Alamat wajib diisi.' : null,
            ),
            const SizedBox(height: 22),
            const _JudulLangkah(3, 'Tentang sampahmu', 'Tidak wajib, tetapi membantu bentor menyiapkan muatan.'),
            TextFormField(
              controller: _kg,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.next,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Perkiraan berat',
                suffixText: 'kg',
                prefixIcon: const Icon(Icons.scale_outlined),
                errorText: _galat['perkiraan_kg'],
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final n in const [5, 10, 20, 30])
                  ChoiceChip(
                    label: Text('± $n kg'),
                    selected: _kg.text == '$n',
                    onSelected: (_) => setState(() => _kg.text = '$n'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _catatan,
              decoration: const InputDecoration(
                labelText: 'Catatan untuk bentor',
                hintText: 'Mis. sampah di depan pagar',
                prefixIcon: Icon(Icons.sticky_note_2_outlined),
              ),
              maxLines: 2,
              minLines: 1,
            ),
            const SizedBox(height: 12),
            if (_isiFoto != null)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.memory(_isiFoto!, height: 150, width: double.infinity, fit: BoxFit.cover),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: IconButton.filled(
                      tooltip: 'Hapus foto',
                      style: IconButton.styleFrom(backgroundColor: Colors.black54),
                      onPressed: () => setState(() {
                        _foto = null;
                        _isiFoto = null;
                      }),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pilihFoto(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Foto sampah'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pilihFoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galeri'),
                    ),
                  ),
                ],
              ),
            if (_galat['foto'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_galat['foto']!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            if (keyboardTerbuka) ...[
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _mengirim ? null : _kirim,
                child: Text(_mengirim ? 'Mengirim…' : 'Ajukan penjemputan'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Judul langkah bernomor di formulir minta jemput.
class _JudulLangkah extends StatelessWidget {
  const _JudulLangkah(this.nomor, this.judul, this.keterangan, {this.aksi});

  final int nomor;
  final String judul;
  final String keterangan;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: TemaAplikasi.hijauPekat, shape: BoxShape.circle),
              child: Text('$nomor', style: const TextStyle(color: TemaAplikasi.limau, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judul, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                  Text(keterangan, style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup)),
                ],
              ),
            ),
            ?aksi,
          ],
        ),
      );
}

/// Bank tujuan yang terpilih: foto, nama, jarak dari pin, dan jam buka.
class _KartuBankTujuan extends StatelessWidget {
  const _KartuBankTujuan({required this.bank, required this.km, required this.otomatis, required this.onGanti, this.galat});

  final BankSampah? bank;
  final double? km;
  final bool otomatis;
  final VoidCallback? onGanti;
  final String? galat;

  @override
  Widget build(BuildContext context) {
    final b = bank;
    final merah = Theme.of(context).colorScheme.error;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: galat != null ? merah : (b == null ? TemaAplikasi.garis : TemaAplikasi.hijauPucat), width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onGanti,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              FotoBank(url: b?.fotoUrl, ukuran: 52),
              const SizedBox(width: 12),
              Expanded(
                child: b == null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Pilih bank sampah', style: TextStyle(fontWeight: FontWeight.w800)),
                          Text(
                            galat ?? 'Urut dari yang paling dekat dengan lokasimu.',
                            style: TextStyle(fontSize: 12, color: galat != null ? merah : TemaAplikasi.redup),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (otomatis)
                            Container(
                              margin: const EdgeInsets.only(bottom: 3),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: TemaAplikasi.limau, borderRadius: BorderRadius.circular(6)),
                              child: const Text(
                                'TERDEKAT',
                                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: .5, color: TemaAplikasi.hijauPekat),
                              ),
                            ),
                          Text(b.nama, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text(
                            [
                              if (km != null) jarakKm(km!),
                              b.jamBuka != null ? 'Buka ${b.jamBuka}' : '${b.tiyuh}, ${b.kecamatan}',
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                          ),
                        ],
                      ),
              ),
              const SizedBox(width: 8),
              Text(
                b == null ? 'Pilih' : 'Ganti',
                style: const TextStyle(fontWeight: FontWeight.w800, color: TemaAplikasi.hijau),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Daftar bank sampah untuk dipilih, urut dari yang terdekat, dengan kotak cari.
class _PilihBankSheet extends StatefulWidget {
  const _PilihBankSheet({required this.daftar, required this.jarak, required this.terpilih});

  final List<BankSampah> daftar;
  final double? Function(BankSampah) jarak;
  final int? terpilih;

  @override
  State<_PilihBankSheet> createState() => _PilihBankSheetState();
}

class _PilihBankSheetState extends State<_PilihBankSheet> {
  String _cari = '';

  @override
  Widget build(BuildContext context) {
    final kata = _cari.trim().toLowerCase();
    final hasil = kata.isEmpty
        ? widget.daftar
        : widget.daftar.where((b) => '${b.nama} ${b.tiyuh} ${b.kecamatan}'.toLowerCase().contains(kata)).toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Pilih bank sampah', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => setState(() => _cari = v),
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'Cari nama, tiyuh, atau kecamatan',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: hasil.isEmpty
                ? const Kosong(pesan: 'Bank sampah tidak ditemukan\nCoba kata lain.', ikon: Icons.search_off)
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + MediaQuery.viewInsetsOf(context).bottom),
                    itemCount: hasil.length,
                    separatorBuilder: (_, _) => const Divider(height: 1, indent: 76),
                    itemBuilder: (_, i) {
                      final b = hasil[i];
                      final km = widget.jarak(b);
                      final dipilih = b.id == widget.terpilih;
                      return ListTile(
                        onTap: () => Navigator.pop(context, b.id),
                        leading: FotoBank(url: b.fotoUrl, ukuran: 46),
                        title: Text(b.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          [if (km != null) jarakKm(km), b.jamBuka != null ? 'Buka ${b.jamBuka}' : '${b.tiyuh}, ${b.kecamatan}'].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: dipilih ? const Icon(Icons.check_circle, color: TemaAplikasi.hijau) : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class PenarikanPage extends ConsumerStatefulWidget {
  const PenarikanPage({super.key});

  @override
  ConsumerState<PenarikanPage> createState() => _PenarikanPageState();
}

class _PenarikanPageState extends ConsumerState<PenarikanPage> {
  final _riwayat = GlobalKey<DaftarBerhalamanState<Penarikan>>();
  final _jumlah = TextEditingController();
  int? _bankId;
  bool _mengirim = false;

  @override
  void dispose() {
    _jumlah.dispose();
    super.dispose();
  }

  /// Bank yang dipilih; bila hanya satu bank yang bersaldo, langsung terpilih.
  Saldo? _terpilih(List<Saldo> daftar) {
    final pilihan = daftar.where((s) => s.bankSampahId == _bankId).firstOrNull;
    if (pilihan != null) return pilihan;
    final berisi = daftar.where((s) => s.saldo > 0).toList();
    return berisi.length == 1 ? berisi.first : null;
  }

  int get _nominal => angkaDariRibuan(_jumlah.text) ?? 0;

  void _isi(num n) => setState(() {
        _jumlah.text = teksRibuan(n);
        _jumlah.selection = TextSelection.collapsed(offset: _jumlah.text.length);
      });

  Future<void> _ajukan(Saldo saldo) async {
    final jumlah = _nominal;
    if (jumlah <= 0) {
      tampilPesan(context, 'Isi jumlah penarikan.', gagal: true);
      return;
    }
    if (jumlah > saldo.saldo) {
      tampilPesan(context, 'Jumlah melebihi saldomu di bank ini (${rupiah(saldo.saldo)}).', gagal: true);
      return;
    }
    final password = await mintaPassword(
      context,
      judul: 'Konfirmasi penarikan',
      keterangan: 'Tarik ${rupiah(jumlah)} dari ${saldo.bankSampah?.nama ?? 'bank sampah ini'}. Masukkan password akunmu.',
      ya: 'Ajukan',
    );
    if (password == null || !mounted) return;
    setState(() => _mengirim = true);
    final ok = await jalankan(
      context,
      () => ref.read(wargaRepositoryProvider).ajukanPenarikan(saldo.bankSampahId, jumlah.toDouble(), null, password: password),
      sukses: 'Penarikan diajukan. Ambil uang di bank sampah setelah disetujui.',
    );
    if (!mounted) return;
    setState(() => _mengirim = false);
    if (ok) {
      _jumlah.clear();
      _riwayat.currentState?.segarkan();
    }
  }

  @override
  Widget build(BuildContext context) {
    final saldo = ref.watch(saldoProvider);
    final daftar = saldo.value?.daftar ?? const <Saldo>[];
    final terpilih = _terpilih(daftar);
    final nominal = _nominal;
    final melebihi = terpilih != null && nominal > terpilih.saldo;
    final bisaAjukan = !_mengirim && terpilih != null && nominal > 0 && !melebihi;
    final merah = Theme.of(context).colorScheme.error;

    return Scaffold(
      appBar: AppBar(title: const Text('Tarik saldo')),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: TemaAplikasi.garis)),
          ),
          child: Row(
            children: [
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: terpilih == null
                      ? const Text(
                          'Pilih bank sampah dulu untuk melihat sisa saldo.',
                          key: ValueKey('belum-pilih'),
                          style: TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
                        )
                      : Column(
                          key: const ValueKey('sisa'),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Sisa saldo setelah tarik', style: TextStyle(fontSize: 11, color: TemaAplikasi.redup)),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                rupiah((terpilih.saldo - nominal).clamp(0, double.infinity)),
                                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: melebihi ? merah : null),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: bisaAjukan ? () => _ajukan(terpilih) : null,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50), backgroundColor: TemaAplikasi.hijauPekat),
                child: Text(_mengirim ? 'Mengirim…' : 'Ajukan'),
              ),
            ],
          ),
        ),
      ),
      body: DaftarBerhalaman<Penarikan>(
        key: _riwayat,
        muat: (hal) => ref.read(wargaRepositoryProvider).penarikan(halaman: hal),
        kosong: 'Belum ada riwayat penarikan\nPenarikan yang kamu ajukan akan tampil di sini.',
        kosongGambar: 'dompet',
        padding: const EdgeInsets.all(20),
        header: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: TampilanAsync(
            nilai: saldo,
            onUlang: () => ref.invalidate(saldoProvider),
            data: (s) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Dari bank sampah', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                if (s.daftar.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Text(
                        'Kamu belum punya saldo di bank sampah mana pun. Setor sampah dulu untuk mulai menabung.',
                        style: TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
                      ),
                    ),
                  )
                else
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final (i, b) in s.daftar.indexed) ...[
                          if (i > 0) const Divider(height: 1, indent: 64),
                          _PilihanBankTarik(
                            saldo: b,
                            dipilih: terpilih?.bankSampahId == b.bankSampahId,
                            onTap: b.saldo <= 0
                                ? null
                                : () => setState(() {
                                      _bankId = b.bankSampahId;
                                      // Jumlah lama mungkin melebihi saldo bank baru
                                      if (_nominal > b.saldo) _jumlah.clear();
                                    }),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 24),
                const Text('Jumlah penarikan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: melebihi ? merah : TemaAplikasi.garis, width: melebihi ? 1.5 : 1),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Text('Rp', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: TemaAplikasi.redup)),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 40, maxWidth: 240),
                            child: IntrinsicWidth(
                              child: TextField(
                                key: const Key('jumlah-tarik'),
                                controller: _jumlah,
                                enabled: terpilih != null,
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                inputFormatters: const [FormatRibuan()],
                                onChanged: (_) => setState(() {}),
                                style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: melebihi ? merah : TemaAplikasi.teks),
                                decoration: const InputDecoration.collapsed(
                                  hintText: '0',
                                  hintStyle: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: TemaAplikasi.garis),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Divider(height: 1),
                      const SizedBox(height: 10),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Text(
                          terpilih == null
                              ? 'Pilih bank sampah di atas dulu'
                              : melebihi
                                  ? 'Melebihi saldomu di bank ini (${rupiah(terpilih.saldo)})'
                                  : 'Saldo tersedia ${rupiah(terpilih.saldo)}',
                          key: ValueKey('${terpilih?.bankSampahId}-$melebihi'),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: melebihi ? FontWeight.w700 : FontWeight.w500,
                            color: melebihi ? merah : TemaAplikasi.redup,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (terpilih != null && terpilih.saldo > 0) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      // Hanya nominal yang tidak melebihi saldo
                      for (final n in const [10000, 25000, 50000, 100000].where((n) => n <= terpilih.saldo))
                        ChoiceChip(
                          label: Text(rupiah(n)),
                          selected: nominal == n,
                          onSelected: (_) => _isi(n),
                        ),
                      ChoiceChip(
                        label: const Text('Semua saldo'),
                        selected: nominal == terpilih.saldo.floor(),
                        onSelected: (_) => _isi(terpilih.saldo.floor()),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 24),
                const Text('Cara terima', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.payments_outlined, color: TemaAplikasi.hijau),
                    title: Text('Tunai di bank sampah', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    subtitle: Text('Ambil setelah disetujui pengelola.', style: TextStyle(fontSize: 12)),
                    trailing: Icon(Icons.check_circle, color: TemaAplikasi.hijau),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: TemaAplikasi.hijauLembut, borderRadius: BorderRadius.circular(18)),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline_rounded, size: 18, color: TemaAplikasi.hijau),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Pengelola bank sampah akan mengonfirmasi penarikan. Saldo dipotong saat permintaan disetujui, bukan saat diajukan.',
                          style: TextStyle(fontSize: 12, height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const Text('Riwayat penarikan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
        itemBuilder: (_, p, _) => Card(
          child: ListTile(
            leading: FotoBank(url: p.bankSampah?.fotoUrl, ukuran: 42),
            title: Text(rupiah(p.jumlah), style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(
              '${p.bankSampah?.nama ?? '-'}\n${waktuLalu(p.createdAt)} · ${DateFormat('HH.mm').format(p.createdAt?.toLocal() ?? DateTime.now())}',
              style: const TextStyle(fontSize: 12),
            ),
            isThreeLine: true,
            trailing: LabelStatus(labelStatusPenarikan[p.status] ?? p.status, warna: warnaStatus(p.status)),
          ),
        ),
      ),
    );
  }
}

/// Satu bank tempat warga menabung; bank tanpa saldo tidak bisa dipilih.
class _PilihanBankTarik extends StatelessWidget {
  const _PilihanBankTarik({required this.saldo, required this.dipilih, required this.onTap});

  final Saldo saldo;
  final bool dipilih;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final kosong = onTap == null;
    return Material(
      color: dipilih ? TemaAplikasi.hijauLembut : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              FotoBank(url: saldo.bankSampah?.fotoUrl, ukuran: 38, redup: kosong),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      saldo.bankSampah?.nama ?? 'Bank sampah',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kosong ? TemaAplikasi.redup : null),
                    ),
                    Text(
                      kosong ? 'Belum ada saldo' : rupiah(saldo.saldo),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: kosong ? TemaAplikasi.redup : TemaAplikasi.hijauPekat,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                kosong
                    ? Icons.do_not_disturb_on_outlined
                    : dipilih
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                color: dipilih ? TemaAplikasi.hijau : TemaAplikasi.redup,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
