import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/foto_profil.dart';
import '../../core/models/pesan_jemput.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Pesan baru diambil tiap 3 detik selama layar chat terbuka (polling, bukan WebSocket).
const _intervalChat = Duration(seconds: 3);

/// Balasan cepat agar bentor tidak perlu mengetik sambil menyetir.
const _balasanCepat = {
  'bentor': ['Saya sudah di depan', 'Mohon tunggu sebentar', 'Sampah sudah saya ambil, terima kasih'],
  'warga': ['Sampah di depan pagar', 'Saya segera keluar', 'Mohon tunggu sebentar'],
};

/// Chat warga dengan bentor dalam satu penjemputan, tanpa bertukar nomor HP.
class ChatJemputPage extends ConsumerStatefulWidget {
  const ChatJemputPage({super.key, required this.penjemputanId, required this.peranSaya});

  final int penjemputanId;

  /// 'warga' atau 'bentor', untuk memilih balasan cepat.
  final String peranSaya;

  @override
  ConsumerState<ChatJemputPage> createState() => _ChatJemputPageState();
}

class _ChatJemputPageState extends ConsumerState<ChatJemputPage> with WidgetsBindingObserver {
  final _isi = TextEditingController();
  final _gulir = ScrollController();
  final _pesan = <PesanJemput>[];
  bool _bisaKirim = false;
  String? _namaLawan;
  String? _fotoLawan;
  String? _alamat;
  String? _status;
  String? _galat;
  bool _memuat = true;
  bool _mengirim = false;
  Timer? _timer;

  int? get _idTerakhir => _pesan.isEmpty ? null : _pesan.last.id;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _muat(awal: true);
    _timer = Timer.periodic(_intervalChat, (_) => _muat());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _timer?.cancel();
    _timer = state == AppLifecycleState.resumed ? Timer.periodic(_intervalChat, (_) => _muat()) : null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _isi.dispose();
    _gulir.dispose();
    super.dispose();
  }

  UmumRepository get _repo => ref.read(umumRepositoryProvider);

  Future<void> _muat({bool awal = false}) async {
    try {
      final hasil = await _repo.percakapanJemput(widget.penjemputanId, setelahId: awal ? null : _idTerakhir);
      if (!mounted) return;
      final baru = hasil.pesan.where((p) => !_pesan.any((lama) => lama.id == p.id)).toList();
      setState(() {
        if (awal) _pesan.clear();
        _pesan.addAll(baru);
        _bisaKirim = hasil.bisaKirim;
        _namaLawan = hasil.namaLawan ?? _namaLawan;
        _fotoLawan = hasil.fotoLawan ?? (hasil.namaLawan == null ? _fotoLawan : null);
        _alamat = hasil.alamat ?? _alamat;
        _status = hasil.status ?? _status;
        _galat = null;
        _memuat = false;
      });
      if (awal || baru.any((p) => !p.milikSaya)) {
        _keBawah();
        unawaited(_repo.bacaPesanJemput(widget.penjemputanId).catchError((_) {}));
      }
    } catch (e) {
      if (mounted && awal) {
        setState(() {
          _galat = pesanDari(e);
          _memuat = false;
        });
      }
    }
  }

  void _keBawah() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_gulir.hasClients) _gulir.jumpTo(_gulir.position.maxScrollExtent);
      });

  Future<void> _kirim([String? teks]) async {
    final isi = (teks ?? _isi.text).trim();
    if (isi.isEmpty || _mengirim) return;
    setState(() => _mengirim = true);
    try {
      final pesan = await _repo.kirimPesanJemput(widget.penjemputanId, isi);
      if (!mounted) return;
      if (teks == null) _isi.clear();
      setState(() {
        if (!_pesan.any((p) => p.id == pesan.id)) _pesan.add(pesan);
      });
      _keBawah();
    } catch (e) {
      if (mounted) tampilPesan(context, pesanDari(e), gagal: true);
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lawan = _namaLawan ?? (widget.peranSaya == 'warga' ? 'Bentor' : 'Warga');
    // Warga melihat tahap bentornya; bentor melihat alamat warga yang dijemput
    final subjudul = widget.peranSaya == 'warga'
        ? switch (_status) {
            'dijadwalkan' => 'Bentor · terjadwal menjemputmu',
            'menuju' => 'Bentor · sedang menuju lokasimu',
            'diambil' => 'Bentor · sampah sudah diambil',
            'selesai' => 'Bentor · penjemputan selesai',
            _ => 'Bentor penjemputmu',
          }
        : (_alamat ?? 'Warga yang kamu jemput');
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            FotoProfil(nama: lawan, url: _fotoLawan, ukuran: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lawan,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    subjudul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: TemaAplikasi.redup),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            // Latar bermotif tapis tipis, seperti wallpaper ruang chat
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: Color(0xFFF3F6F2),
                image: DecorationImage(
                  image: AssetImage('assets/branding/corak-tapis.png'),
                  repeat: ImageRepeat.repeat,
                  scale: 2.4,
                  colorFilter: ColorFilter.mode(TemaAplikasi.hijauPekat, BlendMode.srcIn),
                  opacity: .06,
                ),
              ),
              child: _memuat
                  ? const Center(child: CircularProgressIndicator())
                  : _galat != null
                      ? PesanGagal(pesan: _galat!, onUlang: () => _muat(awal: true))
                      : _pesan.isEmpty
                          ? Kosong(
                              pesan: widget.peranSaya == 'warga'
                                  ? 'Belum ada pesan\nSapa bentormu di sini. Nomor HP tidak perlu dibagikan.'
                                  : 'Belum ada pesan\nKabari warga di sini, mis. saat kamu sudah dekat.',
                              ikon: Icons.forum_outlined,
                            )
                          : ListView.builder(
                              controller: _gulir,
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                              itemCount: _pesan.length,
                              itemBuilder: (_, i) => _Gelembung(pesan: _pesan[i]),
                            ),
            ),
          ),
          if (!_memuat && _galat == null)
            _bisaKirim
                ? _KotakKirim(
                    isi: _isi,
                    mengirim: _mengirim,
                    balasanCepat: _balasanCepat[widget.peranSaya] ?? const [],
                    onKirim: _kirim,
                  )
                : Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(20, 14, 20, 14 + MediaQuery.paddingOf(context).bottom),
                    color: TemaAplikasi.hijauLembut,
                    child: const Text(
                      'Percakapan ditutup karena penjemputan tidak sedang berjalan.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: TemaAplikasi.hijauPekat),
                    ),
                  ),
        ],
      ),
    );
  }
}

class _Gelembung extends StatelessWidget {
  const _Gelembung({required this.pesan});

  final PesanJemput pesan;

  @override
  Widget build(BuildContext context) {
    final saya = pesan.milikSaya;
    return Align(
      alignment: saya ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .75),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: saya ? TemaAplikasi.hijau : Colors.white,
          border: saya ? null : Border.all(color: TemaAplikasi.garis),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(saya ? 16 : 4),
            bottomRight: Radius.circular(saya ? 4 : 16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(pesan.isi, style: TextStyle(color: saya ? Colors.white : TemaAplikasi.teks, height: 1.35)),
            const SizedBox(height: 3),
            Text(
              '${tanggalRingkas(pesan.waktu)}${saya && pesan.dibaca ? ' · dibaca' : ''}',
              style: TextStyle(fontSize: 10.5, color: saya ? Colors.white70 : TemaAplikasi.redup),
            ),
          ],
        ),
      ),
    );
  }
}

class _KotakKirim extends StatelessWidget {
  const _KotakKirim({required this.isi, required this.mengirim, required this.balasanCepat, required this.onKirim});

  final TextEditingController isi;
  final bool mengirim;
  final List<String> balasanCepat;
  final Future<void> Function([String? teks]) onKirim;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        elevation: 6,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: balasanCepat.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, i) => ActionChip(
                      label: Text(balasanCepat[i], style: const TextStyle(fontSize: 12)),
                      onPressed: mengirim ? null : () => onKirim(balasanCepat[i]),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: isi,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 500,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => onKirim(),
                        decoration: const InputDecoration(hintText: 'Tulis pesan…', counterText: '', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filled(
                      tooltip: 'Kirim pesan',
                      onPressed: mengirim ? null : () => onKirim(),
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}
