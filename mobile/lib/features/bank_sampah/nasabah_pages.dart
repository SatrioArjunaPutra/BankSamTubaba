import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_exception.dart';
import '../../core/foto_profil.dart';
import '../../core/format.dart';
import '../../core/komponen_ui.dart' show corakTapis;
import '../../core/models/bank_sampah.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_controller.dart';
import 'reset_password.dart';

/// Buku tabungan satu nasabah: saldo, mutasi terakhir, dan reset password.
class BukuTabunganPage extends ConsumerStatefulWidget {
  const BukuTabunganPage({super.key, required this.wargaId});

  final int wargaId;

  @override
  ConsumerState<BukuTabunganPage> createState() => _BukuTabunganPageState();
}

class _BukuTabunganPageState extends ConsumerState<BukuTabunganPage> {
  late Future<Map<String, dynamic>> _buku = _muat();

  Future<Map<String, dynamic>> _muat() => ref.read(bankSampahRepositoryProvider).bukuTabungan(widget.wargaId);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Buku tabungan')),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _buku,
          builder: (context, hasil) {
            if (hasil.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(pesanDari(hasil.error!)),
                    TextButton(onPressed: () => setState(() => _buku = _muat()), child: const Text('Coba lagi')),
                  ],
                ),
              );
            }
            final b = hasil.data;
            if (b == null) return const Center(child: CircularProgressIndicator());
            final warga = (b['warga'] as Map).cast<String, dynamic>();
            final mutasi = [for (final m in b['mutasi'] as List) (m as Map).cast<String, dynamic>()];
            return RefreshIndicator(
              onRefresh: () async {
                setState(() => _buku = _muat());
                await _buku;
              },
              child: ListView(
                padding: paddingAman(context),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: TemaAplikasi.hijauPekat,
                  image: corakTapis,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${warga['name']}', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                        Text('${warga['phone'] ?? ''}', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                        const SizedBox(height: 14),
                        const Text('Saldo di bank ini', style: TextStyle(color: Color(0xFFD5EBDC), fontSize: 12)),
                        Text(
                          rupiah(b['saldo'] as num),
                          style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -.5),
                        ),
                        if (b['penarikan_menunggu'] == true)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: TemaAplikasi.limau, borderRadius: BorderRadius.circular(8)),
                            child: const Text(
                              'Ada penarikan menunggu persetujuan',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => resetPasswordAkun(
                        context,
                        nama: '${warga['name']}',
                        reset: () => ref.read(bankSampahRepositoryProvider).resetPasswordNasabah(widget.wargaId),
                      ),
                      icon: const Icon(Icons.key_outlined, size: 18),
                      label: const Text('Reset password'),
                    ),
                  ),
                  const Text('Mutasi terakhir', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (mutasi.isEmpty)
                    const Padding(padding: EdgeInsets.all(16), child: Text('Belum ada mutasi.'))
                  else
                    Card(
                      margin: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final (i, m) in mutasi.indexed) ...[
                            if (i > 0) const Divider(height: 1),
                            _BarisMutasi(m),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      );
}

class _BarisMutasi extends StatelessWidget {
  const _BarisMutasi(this.m);

  final Map<String, dynamic> m;

  @override
  Widget build(BuildContext context) {
    final jumlah = (m['jumlah'] as num).toDouble();
    final status = '${m['status']}';
    final redup = status == 'batal' || status == 'ditolak';
    final (ikon, warna) = switch ('${m['jenis']}') {
      'donasi' => (Icons.volunteer_activism_outlined, TemaAplikasi.hijau),
      'penarikan' => (Icons.north_east, TemaAplikasi.kuningTua),
      _ => (Icons.south_west, TemaAplikasi.hijau),
    };
    final keterangan = switch (status) {
      'diajukan' => ' · menunggu persetujuan',
      'ditolak' => ' · ditolak',
      _ => '',
    };
    return ListTile(
      leading: Icon(ikon, color: redup ? TemaAplikasi.redup : warna),
      title: Text(
        '${m['keterangan']}$keterangan',
        style: TextStyle(fontSize: 13.5, color: redup ? TemaAplikasi.redup : null),
      ),
      subtitle: Text(tanggalJam(DateTime.tryParse('${m['tanggal']}'))),
      trailing: Text(
        jumlah == 0 ? '—' : '${jumlah > 0 ? '+' : '−'}${rupiah(jumlah.abs())}',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: redup ? TemaAplikasi.redup : warna,
          decoration: redup ? TextDecoration.lineThrough : null,
        ),
      ),
    );
  }
}

/// Info layanan bank sampah yang boleh diubah pengelola.
class ProfilBankPage extends ConsumerStatefulWidget {
  const ProfilBankPage({super.key});

  @override
  ConsumerState<ProfilBankPage> createState() => _ProfilBankPageState();
}

class _ProfilBankPageState extends ConsumerState<ProfilBankPage> {
  final _hp = TextEditingController();
  final _jam = TextEditingController();
  final _alamat = TextEditingController();
  String? _nama;
  String? _wilayah;
  String? _foto;
  bool _memuat = true;
  bool _menyimpan = false;
  Map<String, String> _galat = {};

  @override
  void initState() {
    super.initState();
    ref.read(bankSampahRepositoryProvider).profilBank().then((b) {
      if (!mounted) return;
      setState(() {
        _nama = b.nama;
        _wilayah = [b.kode, if (b.kecamatan.isNotEmpty) 'Kec. ${b.kecamatan}'].join(' · ');
        _foto = b.fotoUrl;
        _hp.text = b.noHpPublik ?? '';
        _jam.text = b.jamBuka ?? '';
        _alamat.text = b.alamat ?? '';
        _memuat = false;
      });
    }, onError: (Object e) {
      if (mounted) {
        setState(() => _memuat = false);
        tampilPesan(context, pesanDari(e), gagal: true);
      }
    });
  }

  @override
  void dispose() {
    _hp.dispose();
    _jam.dispose();
    _alamat.dispose();
    super.dispose();
  }

  /// Foto depan bank sampah; akun pengelola ikut dimuat ulang agar beranda memakai foto baru.
  Future<void> _ubahFoto() async {
    final repo = ref.read(bankSampahRepositoryProvider);
    final umum = ref.read(umumRepositoryProvider);
    final sesi = ref.read(authProvider.notifier);
    Future<void> perbarui(BankSampah bank) async {
      if (mounted) setState(() => _foto = bank.fotoUrl);
      sesi.perbarui(await umum.saya());
    }

    await aturFoto(
      context,
      judul: 'Foto bank sampah',
      keterangan: 'Foto bagian depan atau papan nama, agar warga mudah mengenali bank sampahmu.',
      adaFoto: _foto != null,
      bulat: false,
      unggah: (foto) async => perbarui(await repo.unggahFotoBank(foto)),
      hapus: () async => perbarui(await repo.hapusFotoBank()),
    );
  }

  Future<void> _simpan() async {
    setState(() {
      _menyimpan = true;
      _galat = {};
    });
    try {
      String? isi(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
      await ref.read(bankSampahRepositoryProvider).ubahProfilBank({
        'no_hp_publik': isi(_hp),
        'jam_buka': isi(_jam),
        'alamat': isi(_alamat),
      });
      if (mounted) tampilPesan(context, 'Profil bank sampah diperbarui.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _galat = e.errors);
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Profil bank sampah')),
        body: _memuat
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: paddingAman(context),
                children: [
                  _SampulBank(url: _foto, onUbah: _ubahFoto),
                  const SizedBox(height: 14),
                  Text(_nama ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  if (_wilayah != null)
                    Text(_wilayah!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: TemaAplikasi.hijau)),
                  const SizedBox(height: 4),
                  const Text(
                    'Nama, wilayah, dan titik peta diatur DLH. Foto dan info di bawah tampil untuk warga.',
                    style: TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _hp,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Nomor HP publik',
                      helperText: 'Dipakai warga untuk menelepon dan WhatsApp bank sampah.',
                      errorText: _galat['no_hp_publik'],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _jam,
                    decoration: InputDecoration(
                      labelText: 'Jam buka',
                      hintText: 'Senin–Sabtu 08.00–15.00',
                      errorText: _galat['jam_buka'],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _alamat,
                    maxLines: 2,
                    decoration: InputDecoration(labelText: 'Alamat', errorText: _galat['alamat']),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: _menyimpan ? null : _simpan, child: const Text('Simpan')),
                ],
              ),
      );
}

/// Sampul profil bank sampah: foto depan, atau ajakan menambah foto di atas corak tapis.
class _SampulBank extends StatelessWidget {
  const _SampulBank({required this.url, required this.onUbah});

  final String? url;
  final VoidCallback onUbah;

  @override
  Widget build(BuildContext context) {
    final kosong = Container(
      decoration: const BoxDecoration(color: TemaAplikasi.hijauPekat, image: corakTapis),
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add_a_photo_outlined, color: TemaAplikasi.limau, size: 34),
          SizedBox(height: 8),
          Text('Tambah foto bank sampah', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          SizedBox(height: 2),
          Text('Bagian depan atau papan nama', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 12)),
        ],
      ),
    );
    return Semantics(
      button: true,
      label: url == null ? 'Tambah foto bank sampah' : 'Ganti foto bank sampah',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onUbah,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (url == null)
                  kosong
                else
                  Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, _, _) => kosong),
                if (url != null)
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .94),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.photo_camera_outlined, size: 16, color: TemaAplikasi.hijauPekat),
                            SizedBox(width: 6),
                            Text(
                              'Ganti foto',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
