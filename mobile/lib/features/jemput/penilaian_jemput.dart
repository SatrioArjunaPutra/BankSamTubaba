import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

const _warnaBintang = Color(0xFFF59E0B);

/// Bintang 1–5 untuk menampilkan penilaian penjemputan.
class BintangNilai extends StatelessWidget {
  const BintangNilai({super.key, required this.rating, this.ukuran = 16});

  final int rating;
  final double ukuran;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Nilai $rating dari 5',
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 1; i <= 5; i++)
                Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, size: ukuran, color: _warnaBintang),
            ],
          ),
        ),
      );
}

/// Nilai dan ulasan yang sudah diberikan warga, untuk kartu penjemputan.
class RingkasPenilaian extends StatelessWidget {
  const RingkasPenilaian({super.key, required this.rating, this.ulasan});

  final int rating;
  final String? ulasan;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BintangNilai(rating: rating),
            if (ulasan != null && ulasan!.isNotEmpty)
              Text('"$ulasan"', style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic, color: TemaAplikasi.redup)),
          ],
        ),
      );
}

/// Lembar penilaian; null bila warga menutupnya tanpa mengirim.
Future<({int rating, String? ulasan})?> mintaPenilaian(BuildContext context) =>
    tampilkanSheet<({int rating, String? ulasan})>(context, (_) => const _FormPenilaian());

class _FormPenilaian extends StatefulWidget {
  const _FormPenilaian();

  @override
  State<_FormPenilaian> createState() => _FormPenilaianState();
}

class _FormPenilaianState extends State<_FormPenilaian> {
  static const _arti = ['', 'Sangat kurang', 'Kurang', 'Cukup', 'Baik', 'Sangat baik'];

  int _rating = 0;
  final _ulasan = TextEditingController();

  @override
  void dispose() {
    _ulasan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Bagaimana penjemputannya?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text(
              'Penilaianmu membantu bank sampah dan DLH memperbaiki layanan.',
              style: TextStyle(fontSize: 12.5, color: TemaAplikasi.redup),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    tooltip: 'Nilai $i',
                    iconSize: 38,
                    onPressed: () => setState(() => _rating = i),
                    icon: Icon(i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded, color: _warnaBintang),
                  ),
              ],
            ),
            Text(
              _rating == 0 ? 'Ketuk bintang' : _arti[_rating],
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _ulasan,
              maxLength: 255,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Ulasan (opsional)', hintText: 'Misalnya bentor ramah, datang tepat waktu'),
            ),
            FilledButton(
              onPressed: _rating == 0
                  ? null
                  : () => Navigator.pop(context, (rating: _rating, ulasan: _ulasan.text.trim().isEmpty ? null : _ulasan.text.trim())),
              child: const Text('Kirim penilaian'),
            ),
          ],
        ),
      );
}
