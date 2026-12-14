import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Konfigurasi dan inisialisasi Supabase dari `.env` (via `flutter_dotenv`)
/// atau `--dart-define`.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String _defineUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _defineAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static String get url => _defineUrl.isNotEmpty
      ? _defineUrl
      : (dotenv.isInitialized ? (dotenv.env['SUPABASE_URL'] ?? '') : '');

  static String get anonKey => _defineAnonKey.isNotEmpty
      ? _defineAnonKey
      : (dotenv.isInitialized ? (dotenv.env['SUPABASE_ANON_KEY'] ?? '') : '');

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;

  static Future<void> initialize() async {
    try {
      await dotenv.load(fileName: '.env');
    } catch (_) {
      // Aman jika `.env` tidak ada (misalnya saat unit test atau pakai --dart-define).
    }

    if (!isConfigured) {
      debugPrint(
        '[SupabaseConfig] SUPABASE_URL / SUPABASE_ANON_KEY belum diisi. '
        'Menjalankan mode lokal sementara.',
      );
      return;
    }

    await Supabase.initialize(
      url: url,
      publishableKey: anonKey,
    );
  }
}
