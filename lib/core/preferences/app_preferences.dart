import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Abstraksi penyimpanan preferensi lokal agar mudah diuji tanpa plugin native.
abstract class PreferencesGateway {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
  Future<List<String>> getStringList(String key);
  Future<void> setStringList(String key, List<String> values);
}

/// Implementasi berbasis `SharedPreferences` dengan fallback memori aman untuk test.
class SharedPreferencesGateway implements PreferencesGateway {
  SharedPreferencesGateway();

  final Map<String, Object> _fallback = {};

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> getString(String key) async {
    final prefs = await _prefs();
    if (prefs != null) return prefs.getString(key);
    final raw = _fallback[key];
    return raw is String ? raw : null;
  }

  @override
  Future<void> setString(String key, String value) async {
    _fallback[key] = value;
    final prefs = await _prefs();
    await prefs?.setString(key, value);
  }

  @override
  Future<List<String>> getStringList(String key) async {
    final prefs = await _prefs();
    if (prefs != null) return prefs.getStringList(key) ?? const [];
    final raw = _fallback[key];
    return raw is List<String> ? raw : const [];
  }

  @override
  Future<void> setStringList(String key, List<String> values) async {
    _fallback[key] = List<String>.from(values);
    final prefs = await _prefs();
    await prefs?.setStringList(key, values);
  }
}

/// Implementasi in-memory murni untuk unit/widget testing.
class InMemoryPreferencesGateway implements PreferencesGateway {
  final Map<String, Object> _store = {};

  @override
  Future<String?> getString(String key) async {
    final raw = _store[key];
    return raw is String ? raw : null;
  }

  @override
  Future<void> setString(String key, String value) async {
    _store[key] = value;
  }

  @override
  Future<List<String>> getStringList(String key) async {
    final raw = _store[key];
    return raw is List<String> ? List<String>.from(raw) : const [];
  }

  @override
  Future<void> setStringList(String key, List<String> values) async {
    _store[key] = List<String>.from(values);
  }
}

final preferencesGatewayProvider = Provider<PreferencesGateway>((ref) {
  return SharedPreferencesGateway();
});

/// State & persistensi mode tema aplikasi (`system` / `light` / `dark`).
class AppThemeModeNotifier extends Notifier<ThemeMode> {
  static const String _key = 'notify_theme_mode';
  bool _updatedByUser = false;

  @override
  ThemeMode build() {
    _updatedByUser = false;
    unawaited(_load());
    return ThemeMode.system;
  }

  Future<void> _load() async {
    final raw = await ref.read(preferencesGatewayProvider).getString(_key);
    if (!ref.mounted || _updatedByUser || raw == null) return;
    state = switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _updatedByUser = true;
    state = mode;
    final serialized = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await ref.read(preferencesGatewayProvider).setString(_key, serialized);
  }
}

final themeModeProvider = NotifierProvider<AppThemeModeNotifier, ThemeMode>(
  AppThemeModeNotifier.new,
);

/// State & persistensi daftar ID halaman yang ditandai favorit.
class FavoritePageIdsNotifier extends Notifier<Set<String>> {
  static const String _key = 'notify_favorite_page_ids';
  bool _updatedByUser = false;

  @override
  Set<String> build() {
    _updatedByUser = false;
    unawaited(_load());
    return const {};
  }

  Future<void> _load() async {
    final ids = await ref.read(preferencesGatewayProvider).getStringList(_key);
    if (!ref.mounted || _updatedByUser) return;
    state = ids.toSet();
  }

  Future<void> toggle(String pageId) async {
    _updatedByUser = true;
    final next = Set<String>.from(state);
    if (!next.add(pageId)) {
      next.remove(pageId);
    }
    state = Set.unmodifiable(next);
    await ref
        .read(preferencesGatewayProvider)
        .setStringList(_key, next.toList(growable: false));
  }
}

final favoritePageIdsProvider =
    NotifierProvider<FavoritePageIdsNotifier, Set<String>>(
  FavoritePageIdsNotifier.new,
);

/// State & persistensi lokal Gemini API Key opsional (BYOK) di perangkat.
class GeminiApiKeyNotifier extends Notifier<String> {
  static const String _key = 'notify_gemini_api_key';
  bool _updatedByUser = false;

  @override
  String build() {
    _updatedByUser = false;
    unawaited(_load());
    return '';
  }

  Future<void> _load() async {
    final raw = await ref.read(preferencesGatewayProvider).getString(_key);
    if (!ref.mounted || _updatedByUser || raw == null) return;
    state = raw.trim();
  }

  Future<void> setApiKey(String apiKey) async {
    _updatedByUser = true;
    final clean = apiKey.trim();
    state = clean;
    await ref.read(preferencesGatewayProvider).setString(_key, clean);
  }
}

final geminiApiKeyProvider = NotifierProvider<GeminiApiKeyNotifier, String>(
  GeminiApiKeyNotifier.new,
);
