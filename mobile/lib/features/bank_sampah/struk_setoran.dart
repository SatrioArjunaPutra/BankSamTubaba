import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/models/transaksi.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Teks struk untuk dibagikan ke warga (WhatsApp atau salin).
String teksStruk({required Setoran setoran, required double saldo, required String namaWarga, required String namaBank}) {
  final donasi = setoran.tipe == 'donasi';
  final baris = [
    '*STRUK ${donasi ? 'DONASI' : 'SETORAN'} SAMPAH*',
    namaBank,
    'No. #${setoran.id} · ${tanggalJam(setoran.createdAt ?? DateTime.now())}',
    'Nasabah: $namaWarga',
    '',
    for (final i in setoran.items)
      donasi ? '• ${i.nama} ${kg(i.beratKg)}' : '• ${i.nama} ${kg(i.beratKg)} × ${rupiah(i.hargaPerKg)} = ${rupiah(i.subtotal)}',
    '',
    'Total berat: ${kg(setoran.totalKg)}',
    if (!donasi) ...['Nilai: ${rupiah(setoran.totalNilai)}', 'Saldo setelah setoran: ${rupiah(saldo)}'],
    if (donasi) 'Terima kasih atas donasimu.',
  ];
  return baris.join('\n');
}

/// Struk digital setelah setoran tercatat, dengan pilihan kirim ke WhatsApp warga.
Future<void> tampilkanStruk(
  BuildContext context, {
  required Setoran setoran,
  required double saldo,
  required String namaWarga,
  required String namaBank,
  String? hpWarga,
}) {
  final teks = teksStruk(setoran: setoran, saldo: saldo, namaWarga: namaWarga, namaBank: namaBank);
  final donasi = setoran.tipe == 'donasi';
  return tampilkanSheet<void>(
    context,
    (lembar) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle, color: TemaAplikasi.hijau),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  donasi ? 'Donasi tercatat' : 'Setoran tercatat',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: TemaAplikasi.latar,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: TemaAplikasi.garis),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(namaWarga, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  'No. #${setoran.id} · ${tanggalJam(setoran.createdAt ?? DateTime.now())}',
                  style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup),
                ),
                const Divider(height: 18),
                for (final i in setoran.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Expanded(child: Text('${i.nama} · ${kg(i.beratKg)}', style: const TextStyle(fontSize: 13))),
                        if (!donasi) Text(rupiah(i.subtotal), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                const Divider(height: 18),
                Row(
                  children: [
                    const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.w800))),
                    Text(
                      donasi ? kg(setoran.totalKg) : rupiah(setoran.totalNilai),
                      style: const TextStyle(fontWeight: FontWeight.w800, color: TemaAplikasi.hijauPekat),
                    ),
                  ],
                ),
                if (!donasi)
                  Text('Saldo setelah setoran ${rupiah(saldo)}', style: const TextStyle(fontSize: 12, color: TemaAplikasi.redup)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () async {
              final nomor = hpWarga == null || hpWarga.isEmpty ? '' : nomorWhatsApp(hpWarga);
              final ok = await launchUrl(
                Uri.parse('https://wa.me/$nomor?text=${Uri.encodeComponent(teks)}'),
                mode: LaunchMode.externalApplication,
              ).catchError((_) => false);
              if (!ok && lembar.mounted) tampilPesan(lembar, 'Tidak bisa membuka WhatsApp.', gagal: true);
            },
            icon: const Icon(Icons.chat_outlined),
            label: Text(hpWarga == null || hpWarga.isEmpty ? 'Bagikan lewat WhatsApp' : 'Kirim ke WhatsApp warga'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: teks));
                    tampilPesan(lembar, 'Struk disalin.');
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Salin'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(onPressed: () => Navigator.pop(lembar), child: const Text('Selesai')),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
