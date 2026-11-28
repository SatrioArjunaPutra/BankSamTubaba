import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/foto_profil.dart';
import '../../core/models/operasional.dart';
import '../../core/repositories.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'bs_providers.dart';
import 'reset_password.dart';

/// Label status armada yang mudah dibaca pengelola.
String labelStatusArmada(String status) => switch (status) {
      'siaga' => 'Siaga',
      'bertugas' => 'Bertugas',
      'nonaktif' => 'Istirahat',
      _ => status,
    };

/// Armada dan akun bentor milik bank sampah: tambah akun, beri armada, ubah status, reset password.
class KelolaBentorPage extends ConsumerWidget {
  const KelolaBentorPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(armadaBsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola bentor'),
        actions: [
          IconButton(
            tooltip: 'Peta armada',
            onPressed: () => context.push('/bs/armada'),
            icon: const Icon(Icons.radar_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          if (await context.push<bool>('/bs/bentor/baru') == true) {
            ref.invalidate(armadaBsProvider);
          }
        },
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Tambah akun bentor'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(armadaBsProvider);
          await ref.read(armadaBsProvider.future);
        },
        child: TampilanAsync(
          nilai: data,
          onUlang: () => ref.invalidate(armadaBsProvider),
          data: (d) {
            final (armada, tanpaArmada) = d;
            int jumlah(String s) => armada.where((a) => a.driverAktif && a.status == s).length;
            return ListView(
              padding: paddingAman(context, dasar: const EdgeInsets.fromLTRB(16, 8, 16, 16), adaFab: true),
              children: [
                Row(
                  children: [
                    Expanded(child: _AngkaArmada(label: 'Siaga', nilai: jumlah('siaga'), warna: TemaAplikasi.hijau)),
                    const SizedBox(width: 8),
                    Expanded(child: _AngkaArmada(label: 'Bertugas', nilai: jumlah('bertugas'), warna: TemaAplikasi.kuningTua)),
                    const SizedBox(width: 8),
                    Expanded(child: _AngkaArmada(label: 'Istirahat', nilai: jumlah('nonaktif'), warna: TemaAplikasi.redup)),
                  ],
                ),
                const SizedBox(height: 10),
                Material(
                  color: TemaAplikasi.hijauLembut,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => context.push('/bs/kinerja-bentor'),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Icon(Icons.leaderboard_rounded, color: TemaAplikasi.hijau),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Lihat kinerja bulan ini: jemput selesai, ketepatan, dan nilai warga',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: TemaAplikasi.hijauPekat),
                            ),
                          ),
                          Icon(Icons.chevron_right, color: TemaAplikasi.hijau),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (armada.isEmpty)
                  const Kosong(
                    pesan: 'Belum ada armada\nTambahkan akun bentor lalu beri armada dengan plat nomornya.',
                    ikon: Icons.two_wheeler,
                    gambar: 'jemput',
                  )
                else
                  for (final a in armada) _KartuArmada(armada: a),
                if (tanpaArmada.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Bentor tanpa armada', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  for (final u in tanpaArmada)
                    Card(
                      child: ListTile(
                        leading: FotoProfil(nama: u.name, url: u.fotoUrl),
                        title: Text(u.name),
                        subtitle: Text(u.phone ?? u.email),
                        trailing: TextButton(
                          onPressed: () async {
                            final plat = await _mintaPlat(context);
                            if (plat == null || !context.mounted) return;
                            final ok = await jalankan(
                              context,
                              () => ref.read(bankSampahRepositoryProvider).tambahArmada(u.id, plat, null),
                              sukses: 'Armada ditambahkan.',
                            );
                            if (ok) ref.invalidate(armadaBsProvider);
                          },
                          child: const Text('Beri armada'),
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Future<String?> _mintaPlat(BuildContext context) {
    final teks = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => DialogAplikasi(
        judul: 'Plat nomor bentor',
        isi: TextField(
          controller: teks,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'BE 1234 AB'),
        ),
        aksi: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.pop(c, teks.text.trim().isEmpty ? null : teks.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}

class _AngkaArmada extends StatelessWidget {
  const _AngkaArmada({required this.label, required this.nilai, required this.warna});

  final String label;
  final int nilai;
  final Color warna;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: TemaAplikasi.garis),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: warna, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Flexible(child: Text(label, style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup))),
              ],
            ),
            const SizedBox(height: 4),
            Text(angka(nilai), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ],
        ),
      );
}

class _KartuArmada extends ConsumerWidget {
  const _KartuArmada({required this.armada});

  final Armada armada;

  Future<void> _pilih(BuildContext context, WidgetRef ref, String pilihan) async {
    final a = armada;
    final repo = ref.read(bankSampahRepositoryProvider);
    if (pilihan == 'reset-password') {
      await resetPasswordAkun(
        context,
        nama: a.driver?.name ?? 'driver',
        reset: () => repo.resetPasswordBentor(a.driver!.id),
      );
      return;
    }
    final bool ok;
    if (pilihan.startsWith('akun-')) {
      final aktif = pilihan == 'akun-aktif';
      if (!aktif &&
          !await konfirmasi(
            context,
            'Nonaktifkan akun ${a.driver?.name}?',
            'Driver langsung keluar dari aplikasi di semua perangkat dan armadanya ikut nonaktif.',
            ya: 'Nonaktifkan',
          )) {
        return;
      }
      if (!context.mounted) return;
      ok = await jalankan(
        context,
        () => repo.ubahStatusAkunBentor(a.driver!.id, aktif),
        sukses: aktif ? 'Akun driver diaktifkan. Aktifkan juga armadanya (Siaga).' : 'Akun driver dinonaktifkan.',
      );
    } else {
      ok = await jalankan(context, () => repo.ubahArmada(a.id, {'status': pilihan}), sukses: 'Status armada diubah.');
    }
    if (ok) ref.invalidate(armadaBsProvider);
  }

  Future<void> _buka(BuildContext context, Uri uri, String gagal) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && context.mounted) tampilPesan(context, gagal, gagal: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = armada;
    final status = a.driverAktif ? a.status : 'nonaktif';
    final warna = warnaStatus(status);
    final hp = a.driver?.phone;
    final nilai = a.rata2Rating;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // Titik status di pojok avatar, seperti daftar driver di aplikasi armada
                SizedBox.square(
                  dimension: 48,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      FotoProfil(nama: a.driver?.name ?? 'Bentor', url: a.driver?.fotoUrl, ukuran: 48),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: warna,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.driver?.name ?? '-', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(
                        [
                          a.platNomor,
                          if (a.kapasitasKg != null) 'muat ${kg(a.kapasitasKg)}',
                          if (a.tugasAktif > 0) '${a.tugasAktif} tugas berjalan',
                          if (!a.driverAktif) 'AKUN NONAKTIF',
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Ubah status',
                  onSelected: (pilihan) => _pilih(context, ref, pilihan),
                  itemBuilder: (_) => [
                    if (a.driverAktif) const PopupMenuItem(value: 'siaga', child: Text('Armada: Siaga')),
                    const PopupMenuItem(value: 'nonaktif', child: Text('Armada: Nonaktif')),
                    const PopupMenuDivider(),
                    if (a.driverAktif && a.driver != null)
                      const PopupMenuItem(value: 'reset-password', child: Text('Reset password driver')),
                    if (a.driverAktif)
                      const PopupMenuItem(value: 'akun-nonaktif', child: Text('Nonaktifkan akun driver'))
                    else
                      const PopupMenuItem(value: 'akun-aktif', child: Text('Aktifkan akun driver')),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: LabelStatus(a.driverAktif ? labelStatusArmada(a.status) : 'Akun nonaktif', warna: warna),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(color: TemaAplikasi.latar, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  const Icon(Icons.today_outlined, size: 16, color: TemaAplikasi.hijau),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Hari ini ${angka(a.selesaiHariIni)} jemput · ${kg(a.kgHariIni)}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    nilai == null ? 'Belum dinilai' : '★ ${nilai.toStringAsFixed(1).replaceAll('.', ',')} (${a.jumlahRating})',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: nilai == null ? TemaAplikasi.redup : TemaAplikasi.kuningTua,
                    ),
                  ),
                ],
              ),
            ),
            if (hp != null && hp.isNotEmpty && a.driverAktif) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                        onPressed: () => _buka(context, Uri(scheme: 'tel', path: hp), 'Tidak bisa membuka telepon.'),
                        icon: const Icon(Icons.call_outlined, size: 18),
                        label: const Text('Telepon'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                        onPressed: () => _buka(
                          context,
                          Uri.parse('https://wa.me/${nomorWhatsApp(hp)}'),
                          'Tidak bisa membuka WhatsApp.',
                        ),
                        icon: const Icon(Icons.chat_outlined, size: 18),
                        label: const Text('WhatsApp'),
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
