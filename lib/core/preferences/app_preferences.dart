import 'dart:async';
import 'dart:convert';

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

/// Bus event lokal (per ProviderContainer) setiap kali pengguna mengubah status Inbox
/// secara lokal, agar koordinator cloud sync bisa langsung mendorong perubahan ke Supabase
/// tanpa memicu loop saat menerapkan data dari cloud/Realtime.
final _inboxLocalMutationBusProvider = Provider<StreamController<Set<String>>>((ref) {
  final controller = StreamController<Set<String>>.broadcast();
  ref.onDispose(() => unawaited(controller.close()));
  return controller;
});

/// Stream daftar `activityId` yang status Inbox-nya baru diubah secara lokal oleh pengguna.
final inboxLocalMutationStreamProvider = Provider<Stream<Set<String>>>((ref) {
  return ref.watch(_inboxLocalMutationBusProvider).stream;
});

/// Helper dasar untuk menyimpan `Set<String>` secara persisten di [PreferencesGateway].
abstract class _PersistedStringSetNotifier extends Notifier<Set<String>> {
  String get storageKey;
  bool get emitInboxMutation => false;
  bool _updatedByUser = false;

  @override
  Set<String> build() {
    _updatedByUser = false;
    unawaited(_load());
    return const {};
  }

  Future<void> _load() async {
    final ids =
        await ref.read(preferencesGatewayProvider).getStringList(storageKey);
    if (!ref.mounted || _updatedByUser) return;
    state = Set.unmodifiable(ids.toSet());
  }

  Future<void> _save(
    Set<String> next, {
    Set<String> locallyMutatedIds = const {},
  }) async {
    _updatedByUser = true;
    state = Set.unmodifiable(next);
    await ref
        .read(preferencesGatewayProvider)
        .setStringList(storageKey, next.toList(growable: false));
    if (emitInboxMutation && locallyMutatedIds.isNotEmpty && ref.mounted) {
      final bus = ref.read(_inboxLocalMutationBusProvider);
      if (!bus.isClosed) {
        bus.add(locallyMutatedIds);
      }
    }
  }

  Future<void> addId(String id) async {
    if (state.contains(id)) return;
    await _save({...state, id}, locallyMutatedIds: {id});
  }

  Future<void> addAllIds(Iterable<String> ids) async {
    final added = <String>{};
    final next = Set<String>.from(state);
    for (final id in ids) {
      if (next.add(id)) added.add(id);
    }
    if (added.isEmpty) return;
    await _save(next, locallyMutatedIds: added);
  }

  Future<void> removeId(String id) async {
    if (!state.contains(id)) return;
    final next = Set<String>.from(state)..remove(id);
    await _save(next, locallyMutatedIds: {id});
  }

  Future<void> toggleId(String id) async {
    final next = Set<String>.from(state);
    if (!next.add(id)) {
      next.remove(id);
    }
    await _save(next, locallyMutatedIds: {id});
  }

  /// Menerapkan perubahan dari cloud/Realtime ke cache lokal tanpa memicu push ulang.
  Future<void> applyRemoteBatch({
    Set<String> add = const {},
    Set<String> remove = const {},
  }) async {
    if (add.isEmpty && remove.isEmpty) return;
    final next = Set<String>.from(state)
      ..addAll(add)
      ..removeAll(remove);
    if (next.length == state.length && next.containsAll(state)) return;
    await _save(next);
  }
}

/// Daftar ID aktivitas Inbox yang sudah dibaca oleh pengguna.
class InboxReadActivityIdsNotifier extends _PersistedStringSetNotifier {
  @override
  String get storageKey => 'notify_inbox_read_ids_v1';

  @override
  bool get emitInboxMutation => true;
}

final inboxReadActivityIdsProvider =
    NotifierProvider<InboxReadActivityIdsNotifier, Set<String>>(
  InboxReadActivityIdsNotifier.new,
);

/// Daftar ID aktivitas Inbox yang ditandai Bookmark (ikon kuning).
class InboxBookmarkedActivityIdsNotifier extends _PersistedStringSetNotifier {
  @override
  String get storageKey => 'notify_inbox_bookmarked_ids_v1';

  @override
  bool get emitInboxMutation => true;
}

final inboxBookmarkedActivityIdsProvider =
    NotifierProvider<InboxBookmarkedActivityIdsNotifier, Set<String>>(
  InboxBookmarkedActivityIdsNotifier.new,
);

/// Daftar ID aktivitas Inbox yang diarsipkan dari tampilan utama.
class InboxArchivedActivityIdsNotifier extends _PersistedStringSetNotifier {
  @override
  String get storageKey => 'notify_inbox_archived_ids_v1';

  @override
  bool get emitInboxMutation => true;
}

final inboxArchivedActivityIdsProvider =
    NotifierProvider<InboxArchivedActivityIdsNotifier, Set<String>>(
  InboxArchivedActivityIdsNotifier.new,
);

/// Peta `taskId -> coverPathOrUrl` untuk banner cover di Detail Task.
class TaskCoverImagesNotifier extends Notifier<Map<String, String>> {
  static const String _key = 'notify_task_cover_images_v1';
  bool _updatedByUser = false;

  @override
  Map<String, String> build() {
    _updatedByUser = false;
    unawaited(_load());
    return const {};
  }

  Future<void> _load() async {
    final raw = await ref.read(preferencesGatewayProvider).getString(_key);
    if (!ref.mounted || _updatedByUser || raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        state = Map.unmodifiable({
          for (final entry in decoded.entries)
            if (entry.value is String && (entry.value as String).isNotEmpty)
              entry.key.toString(): entry.value as String,
        });
      }
    } catch (_) {}
  }

  Future<void> setCover(String taskId, String pathOrUrl) async {
    _updatedByUser = true;
    final next = Map<String, String>.from(state)..[taskId] = pathOrUrl;
    state = Map.unmodifiable(next);
    await ref.read(preferencesGatewayProvider).setString(_key, jsonEncode(next));
  }

  Future<void> removeCover(String taskId) async {
    if (!state.containsKey(taskId)) return;
    _updatedByUser = true;
    final next = Map<String, String>.from(state)..remove(taskId);
    state = Map.unmodifiable(next);
    await ref.read(preferencesGatewayProvider).setString(_key, jsonEncode(next));
  }
}

final taskCoverImagesProvider =
    NotifierProvider<TaskCoverImagesNotifier, Map<String, String>>(
  TaskCoverImagesNotifier.new,
);

/// Preferensi notifikasi lokal & pengingat deadline/meeting/mention.
class NotificationSettingsModel {
  const NotificationSettingsModel({
    this.enabled = true,
    this.taskRemindersEnabled = true,
    this.meetingRemindersEnabled = true,
    this.mentionAlertsEnabled = true,
    this.leadMinutes = 30,
  });

  final bool enabled;
  final bool taskRemindersEnabled;
  final bool meetingRemindersEnabled;
  final bool mentionAlertsEnabled;

  /// Berapa menit sebelum deadline/rapat pengingat dikirim (15, 30, 60, 1440).
  final int leadMinutes;

  String get leadLabel => switch (leadMinutes) {
        15 => '15 menit sebelumnya',
        30 => '30 menit sebelumnya',
        60 => '1 jam sebelumnya',
        1440 => '1 hari sebelumnya',
        _ => '$leadMinutes menit sebelumnya',
      };

  NotificationSettingsModel copyWith({
    bool? enabled,
    bool? taskRemindersEnabled,
    bool? meetingRemindersEnabled,
    bool? mentionAlertsEnabled,
    int? leadMinutes,
  }) {
    return NotificationSettingsModel(
      enabled: enabled ?? this.enabled,
      taskRemindersEnabled: taskRemindersEnabled ?? this.taskRemindersEnabled,
      meetingRemindersEnabled:
          meetingRemindersEnabled ?? this.meetingRemindersEnabled,
      mentionAlertsEnabled: mentionAlertsEnabled ?? this.mentionAlertsEnabled,
      leadMinutes: leadMinutes ?? this.leadMinutes,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'taskRemindersEnabled': taskRemindersEnabled,
        'meetingRemindersEnabled': meetingRemindersEnabled,
        'mentionAlertsEnabled': mentionAlertsEnabled,
        'leadMinutes': leadMinutes,
      };

  factory NotificationSettingsModel.fromJson(Map<String, dynamic> json) {
    final rawLead = json['leadMinutes'];
    final lead = rawLead is int
        ? rawLead
        : (rawLead is num ? rawLead.toInt() : 30);
    return NotificationSettingsModel(
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      taskRemindersEnabled: json['taskRemindersEnabled'] is bool
          ? json['taskRemindersEnabled'] as bool
          : true,
      meetingRemindersEnabled: json['meetingRemindersEnabled'] is bool
          ? json['meetingRemindersEnabled'] as bool
          : true,
      mentionAlertsEnabled: json['mentionAlertsEnabled'] is bool
          ? json['mentionAlertsEnabled'] as bool
          : true,
      leadMinutes: lead > 0 ? lead : 30,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is NotificationSettingsModel &&
            runtimeType == other.runtimeType &&
            enabled == other.enabled &&
            taskRemindersEnabled == other.taskRemindersEnabled &&
            meetingRemindersEnabled == other.meetingRemindersEnabled &&
            mentionAlertsEnabled == other.mentionAlertsEnabled &&
            leadMinutes == other.leadMinutes;
  }

  @override
  int get hashCode => Object.hash(
        enabled,
        taskRemindersEnabled,
        meetingRemindersEnabled,
        mentionAlertsEnabled,
        leadMinutes,
      );
}

class NotificationSettingsNotifier extends Notifier<NotificationSettingsModel> {
  static const String _key = 'notify_notification_settings_v1';
  bool _updatedByUser = false;

  @override
  NotificationSettingsModel build() {
    _updatedByUser = false;
    unawaited(_load());
    return const NotificationSettingsModel();
  }

  Future<void> _load() async {
    final raw = await ref.read(preferencesGatewayProvider).getString(_key);
    if (!ref.mounted || _updatedByUser || raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        state = NotificationSettingsModel.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
  }

  Future<void> update(NotificationSettingsModel next) async {
    _updatedByUser = true;
    state = next;
    await ref
        .read(preferencesGatewayProvider)
        .setString(_key, jsonEncode(next.toJson()));
  }
}

final notificationSettingsProvider =
    NotifierProvider<NotificationSettingsNotifier, NotificationSettingsModel>(
  NotificationSettingsNotifier.new,
);
