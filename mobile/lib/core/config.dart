import 'package:flutter/foundation.dart' show kReleaseMode;

/// Konfigurasi dari --dart-define saat build/run.
///
///   flutter run --dart-define=API_URL=https://staging.example.com/api/v1
///   flutter run --dart-define=USE_MOCK=true
class Config {
  /// Server online; dipakai build rilis (APK, web) bila API_URL tidak diberikan,
  /// agar APK yang dipasang di HP tidak mengarah ke localhost.
  static const apiProduksi = 'https://bank-sam-tubaba-dlyv.vercel.app/api/v1';

  /// Mode debug memakai server di laptop (lewat adb reverse untuk HP lewat USB).
  static const apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: kReleaseMode ? apiProduksi : 'http://127.0.0.1:8000/api/v1',
  );

  /// true → semua request dijawab backend palsu di memori (lib/core/api/mock_backend.dart).
  static const useMock = bool.fromEnvironment('USE_MOCK');
}

/// Versi yang tampil di menu Tentang; samakan dengan "version" di pubspec.yaml.
const versiAplikasi = '1.0.0';
