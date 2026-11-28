import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/router.dart';
import 'core/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');

  // retry: null → error API langsung ditampilkan, bukan dicoba ulang diam-diam
  runApp(
    ProviderScope(retry: (_, _) => null, child: const AplikasiBankSampah()),
  );
}

class AplikasiBankSampah extends ConsumerWidget {
  const AplikasiBankSampah({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Bank Sampah Tubaba',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => _BingkaiHp(
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark,
          child: child!,
        ),
      ),
      theme: TemaAplikasi.terang(),
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

/// Di layar lebar (browser laptop) aplikasi tampil selebar HP di tengah layar,
/// bukan melebar sampai tepi. Aplikasi Android tidak terpengaruh.
class _BingkaiHp extends StatelessWidget {
  const _BingkaiHp({required this.child});

  final Widget child;

  static const _lebarMaks = 440.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (!kIsWeb || mq.size.width <= 600) return child;
    return ColoredBox(
      color: const Color(0xFFDDE5DF),
      child: Center(
        child: Container(
          width: _lebarMaks,
          decoration: BoxDecoration(
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 40, offset: const Offset(0, 12))],
          ),
          child: ClipRect(
            child: MediaQuery(
              data: mq.copyWith(size: Size(_lebarMaks, mq.size.height)),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
