import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Konfigurasi dan inisialisasi Supabase menggunakan `--dart-define`.
///
/// Jalankan aplikasi dengan:
/// `flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;

  static Future<void> initialize() async {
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
