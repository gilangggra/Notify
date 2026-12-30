import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';

/// ID channel notifikasi Android untuk Notify.
abstract final class NotifyNotificationChannels {
  static const String taskRemindersId = 'notify_task_reminders';
  static const String taskRemindersName = 'Pengingat Deadline Tugas';
  static const String taskRemindersDesc =
      'Pengingat sebelum tenggat waktu tugas Synchro';

  static const String meetingRemindersId = 'notify_meeting_reminders';
  static const String meetingRemindersName = 'Pengingat Jadwal Rapat';
  static const String meetingRemindersDesc =
      'Pengingat sebelum rapat dimulai';

  static const String mentionAlertsId = 'notify_mention_alerts';
  static const String mentionAlertsName = 'Notifikasi @Mention & Aktivitas';
  static const String mentionAlertsDesc =
      'Pemberitahuan saat Anda disebut atau ada pembaruan tim';
}

/// Representasi permintaan notifikasi (terjadwal atau instan), berguna juga untuk pengujian.
class NotificationRecord {
  const NotificationRecord({
    required this.id,
    required this.title,
    required this.body,
    required this.channelId,
    this.scheduledAt,
    this.payload,
  });

  final int id;
  final String title;
  final String body;
  final String channelId;
  final DateTime? scheduledAt;
  final String? payload;
}

/// Abstraksi gateway notifikasi lokal agar layanan mudah diuji tanpa plugin platform native.
abstract class NotificationGateway {
  Future<bool> initialize({void Function(String? payload)? onTap});
  Future<bool> requestPermissions();
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    String? channelDescription,
    String? payload,
  });
  Future<void> schedule({
    required int id,
    required DateTime scheduledAt,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    String? channelDescription,
    String? payload,
  });
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

/// Implementasi in-memory untuk pengujian unit & widget tanpa channel OS.
class InMemoryNotificationGateway implements NotificationGateway {
  bool initialized = false;
  bool permissionGranted = true;
  final List<NotificationRecord> shown = [];
  final Map<int, NotificationRecord> scheduled = {};
  final List<int> cancelledIds = [];

  @override
  Future<bool> initialize({void Function(String? payload)? onTap}) async {
    initialized = true;
    return true;
  }

  @override
  Future<bool> requestPermissions() async => permissionGranted;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    String? channelDescription,
    String? payload,
  }) async {
    shown.add(
      NotificationRecord(
        id: id,
        title: title,
        body: body,
        channelId: channelId,
        payload: payload,
      ),
    );
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime scheduledAt,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    String? channelDescription,
    String? payload,
  }) async {
    scheduled[id] = NotificationRecord(
      id: id,
      title: title,
      body: body,
      channelId: channelId,
      scheduledAt: scheduledAt,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    cancelledIds.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    scheduled.clear();
  }
}

/// Implementasi produksi menggunakan `flutter_local_notifications` + `timezone`.
class LocalNotificationGateway implements NotificationGateway {
  LocalNotificationGateway([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  static bool _initialized = false;
  static bool _unsupportedPlatform = false;
  static bool _tzInitialized = false;

  static void _ensureTimeZonesInitialized() {
    if (_tzInitialized) return;
    tz_data.initializeTimeZones();
    _tzInitialized = true;
  }

  NotificationDetails _buildDetails({
    required String channelId,
    required String channelName,
    String? channelDescription,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
      macOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
      windows: const WindowsNotificationDetails(),
    );
  }

  @override
  Future<bool> initialize({void Function(String? payload)? onTap}) async {
    if (_initialized) return true;
    if (_unsupportedPlatform) return false;
    try {
      _ensureTimeZonesInitialized();
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        linux: LinuxInitializationSettings(
          defaultActionName: 'Buka Notify',
        ),
        windows: WindowsInitializationSettings(
          appName: 'Notify',
          appUserModelId: 'com.gilang.notify',
          guid: '7a42b8e5-4f3d-4c8d-9f02-2c9c5e74b1a0',
        ),
      );

      final result = await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: onTap == null
            ? null
            : (response) => onTap(response.payload),
      );
      _initialized = result ?? true;
      return _initialized;
    } catch (_) {
      _unsupportedPlatform = true;
      return false;
    }
  }

  @override
  Future<bool> requestPermissions() async {
    try {
      await initialize();
      if (kIsWeb) return true;
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return (await android?.requestNotificationsPermission()) ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return (await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            )) ??
            true;
      }
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        final macos = _plugin.resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin>();
        return (await macos?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            )) ??
            true;
      }
      return true;
    } catch (error) {
      debugPrint('[Notifications] Gagal meminta izin notifikasi: $error');
      return false;
    }
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    String? channelDescription,
    String? payload,
  }) async {
    if (!await initialize()) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _buildDetails(
          channelId: channelId,
          channelName: channelName,
          channelDescription: channelDescription,
        ),
        payload: payload,
      );
    } catch (error) {
      debugPrint('[Notifications] Gagal menampilkan notifikasi #$id: $error');
    }
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime scheduledAt,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    String? channelDescription,
    String? payload,
  }) async {
    if (!await initialize()) return;
    try {
      _ensureTimeZonesInitialized();
      final tzTime = tz.TZDateTime.from(scheduledAt.toUtc(), tz.UTC);
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: tzTime,
        notificationDetails: _buildDetails(
          channelId: channelId,
          channelName: channelName,
          channelDescription: channelDescription,
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
        payload: payload,
      );
    } catch (error) {
      debugPrint('[Notifications] Gagal menjadwalkan notifikasi #$id: $error');
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: id);
    } catch (error) {
      debugPrint('[Notifications] Gagal membatalkan notifikasi #$id: $error');
    }
  }

  @override
  Future<void> cancelAll() async {
    if (!_initialized) return;
    try {
      await _plugin.cancelAll();
    } catch (error) {
      debugPrint('[Notifications] Gagal membatalkan semua notifikasi: $error');
    }
  }
}

/// Utilitas murni untuk parsing waktu dan menghitung jadwal pengingat tugas & rapat.
abstract final class SynchroReminderCalculator {
  /// Batas maksimal alarm lokal yang dijadwalkan serentak agar aman dari limit OS.
  static const int maxScheduledPerCategory = 25;

  /// Menghasilkan ID integer 31-bit positif yang stabil (FNV-1a) dari prefix + entityId.
  static int notificationIdFor(String prefix, String entityId) {
    const int fnvPrime = 0x01000193;
    int hash = 0x811c9dc5;
    final input = '$prefix:$entityId';
    for (var i = 0; i < input.length; i++) {
      hash ^= input.codeUnitAt(i);
      hash = (hash * fnvPrime) & 0xffffffff;
    }
    final positive = hash & 0x7fffffff;
    return positive == 0 ? 1 : positive;
  }

  /// Mem-parsing string jam awal dari `timeSlot` (mis. `"09:00 AM"`, `"14:30"`)
  /// atau `timeRange` (mis. `"10:00 - 10:30 AM"`, `"2:00 - 3:00 PM"`).
  static ({int hour, int minute})? parseStartTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final text = raw.trim();

    // Ambil bagian sebelum tanda '-' / '–' bila berupa rentang waktu.
    final parts = text.split(RegExp(r'\s*[-–]\s*'));
    final startPart = parts.first.trim();
    final trailingPart = parts.length > 1 ? parts.last.trim() : '';

    final match = RegExp(
      r'(\d{1,2})[:.](\d{2})\s*(AM|PM)?',
      caseSensitive: false,
    ).firstMatch(startPart);
    if (match == null) return null;

    var hour = int.tryParse(match.group(1) ?? '');
    final minute = int.tryParse(match.group(2) ?? '');
    if (hour == null || minute == null || minute < 0 || minute > 59) {
      return null;
    }

    var period = match.group(3)?.toUpperCase();
    // Jika bagian awal tidak mencantumkan AM/PM, warisi dari bagian akhir
    // (kecuali kasus 11:30 - 12:30 PM yang mulai pagi).
    if (period == null && trailingPart.isNotEmpty) {
      final trailingMatch = RegExp(
        r'(\d{1,2})[:.](\d{2})\s*(AM|PM)',
        caseSensitive: false,
      ).firstMatch(trailingPart);
      if (trailingMatch != null) {
        final endHour = int.tryParse(trailingMatch.group(1) ?? '');
        final endPeriod = trailingMatch.group(3)?.toUpperCase();
        if (endPeriod == 'PM' && endHour == 12 && hour < 12) {
          period = 'AM';
        } else if (hour <= 12) {
          period = endPeriod;
        }
      }
    }

    if (period != null) {
      if (hour < 1 || hour > 12) return null;
      if (period == 'AM') {
        hour = hour == 12 ? 0 : hour;
      } else {
        hour = hour == 12 ? 12 : hour + 12;
      }
    } else if (hour < 0 || hour > 23) {
      return null;
    }

    return (hour: hour, minute: minute);
  }

  /// Menghitung kapan pengingat deadline tugas harus dikirim, atau `null` bila tidak perlu.
  static DateTime? computeTaskReminderTime(
    SynchroTaskModel task, {
    required int leadMinutes,
    required DateTime now,
  }) {
    if (task.status == SynchroTaskStatus.done) return null;

    final dueLocal = task.dueDate.toLocal();
    final parsedSlot = parseStartTime(task.timeSlot);
    final DateTime targetMoment;
    if (parsedSlot != null) {
      targetMoment = DateTime(
        dueLocal.year,
        dueLocal.month,
        dueLocal.day,
        parsedSlot.hour,
        parsedSlot.minute,
      );
    } else if (dueLocal.hour != 0 || dueLocal.minute != 0) {
      targetMoment = dueLocal;
    } else {
      // Deadline tanggal-saja: default pukul 09:00 waktu lokal.
      targetMoment = DateTime(dueLocal.year, dueLocal.month, dueLocal.day, 9);
    }

    return _applyLeadTime(
      targetMoment: targetMoment,
      leadMinutes: leadMinutes,
      now: now,
    );
  }

  /// Menghitung kapan pengingat jadwal rapat harus dikirim, atau `null` bila sudah lewat.
  static DateTime? computeMeetingReminderTime(
    SynchroMeetingModel meeting, {
    required int leadMinutes,
    required DateTime now,
  }) {
    final dateLocal = meeting.meetingDate.toLocal();
    final parsedStart = parseStartTime(meeting.timeRange);
    final targetMoment = parsedStart != null
        ? DateTime(
            dateLocal.year,
            dateLocal.month,
            dateLocal.day,
            parsedStart.hour,
            parsedStart.minute,
          )
        : DateTime(dateLocal.year, dateLocal.month, dateLocal.day, 9);

    return _applyLeadTime(
      targetMoment: targetMoment,
      leadMinutes: leadMinutes,
      now: now,
    );
  }

  static DateTime? _applyLeadTime({
    required DateTime targetMoment,
    required int leadMinutes,
    required DateTime now,
  }) {
    final candidate = targetMoment.subtract(Duration(minutes: leadMinutes));
    if (candidate.isAfter(now)) return candidate;
    // Jika waktu pengingat sudah lewat namun acara/deadline sendiri masih akan datang,
    // kirim pengingat tepat pada waktunya (minimal 1 menit dari sekarang).
    if (targetMoment.isAfter(now.add(const Duration(minutes: 1)))) {
      return targetMoment;
    }
    return null;
  }
}

/// Layanan utama penjadwalan pengingat tugas/rapat & pengiriman notifikasi instan `@mention`.
class NotificationService {
  NotificationService({
    required NotificationGateway gateway,
    DateTime Function()? clock,
  })  : _gateway = gateway,
        _clock = clock ?? DateTime.now;

  final NotificationGateway _gateway;
  final DateTime Function() _clock;

  final Set<int> _scheduledTaskIds = {};
  final Set<int> _scheduledMeetingIds = {};
  final Set<String> _notifiedActivityIds = {};
  Future<void> _tail = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _tail.then((_) => action());
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<bool> initialize({void Function(String? payload)? onTap}) {
    return _gateway.initialize(onTap: onTap);
  }

  Future<bool> requestPermissions() => _gateway.requestPermissions();

  /// Menyelaraskan seluruh pengingat deadline tugas dengan daftar tugas aktif & preferensi user.
  Future<void> syncTaskReminders({
    required List<SynchroTaskModel> tasks,
    required NotificationSettingsModel settings,
  }) {
    return _serialized(() async {
      final desired = <int, ({SynchroTaskModel task, DateTime fireAt})>{};
      if (settings.enabled && settings.taskRemindersEnabled) {
        final now = _clock();
        final candidates = <({SynchroTaskModel task, DateTime fireAt})>[];
        for (final task in tasks) {
          final fireAt = SynchroReminderCalculator.computeTaskReminderTime(
            task,
            leadMinutes: settings.leadMinutes,
            now: now,
          );
          if (fireAt != null) {
            candidates.add((task: task, fireAt: fireAt));
          }
        }
        candidates.sort((a, b) => a.fireAt.compareTo(b.fireAt));
        for (final item
            in candidates.take(SynchroReminderCalculator.maxScheduledPerCategory)) {
          final id =
              SynchroReminderCalculator.notificationIdFor('task', item.task.id);
          desired[id] = item;
        }
      }

      // Batalkan pengingat tugas yang sudah selesai, dihapus, atau dimatikan.
      final toCancel = _scheduledTaskIds.difference(desired.keys.toSet());
      for (final id in toCancel) {
        await _gateway.cancel(id);
        _scheduledTaskIds.remove(id);
      }

      for (final entry in desired.entries) {
        final task = entry.value.task;
        final slotSuffix =
            (task.timeSlot != null && task.timeSlot!.trim().isNotEmpty)
                ? ' (${task.timeSlot!.trim()})'
                : '';
        await _gateway.schedule(
          id: entry.key,
          scheduledAt: entry.value.fireAt,
          title: 'Pengingat Deadline: ${task.title}',
          body: 'Prioritas ${task.priority.label}$slotSuffix · ${settings.leadLabel}',
          channelId: NotifyNotificationChannels.taskRemindersId,
          channelName: NotifyNotificationChannels.taskRemindersName,
          channelDescription: NotifyNotificationChannels.taskRemindersDesc,
          payload: 'task:${task.id}',
        );
        _scheduledTaskIds.add(entry.key);
      }
    });
  }

  /// Menyelaraskan seluruh pengingat jadwal rapat dengan daftar meeting aktif & preferensi user.
  Future<void> syncMeetingReminders({
    required List<SynchroMeetingModel> meetings,
    required NotificationSettingsModel settings,
  }) {
    return _serialized(() async {
      final desired = <int, ({SynchroMeetingModel meeting, DateTime fireAt})>{};
      if (settings.enabled && settings.meetingRemindersEnabled) {
        final now = _clock();
        final candidates = <({SynchroMeetingModel meeting, DateTime fireAt})>[];
        for (final meeting in meetings) {
          final fireAt = SynchroReminderCalculator.computeMeetingReminderTime(
            meeting,
            leadMinutes: settings.leadMinutes,
            now: now,
          );
          if (fireAt != null) {
            candidates.add((meeting: meeting, fireAt: fireAt));
          }
        }
        candidates.sort((a, b) => a.fireAt.compareTo(b.fireAt));
        for (final item in candidates
            .take(SynchroReminderCalculator.maxScheduledPerCategory)) {
          final id = SynchroReminderCalculator.notificationIdFor(
            'meeting',
            item.meeting.id,
          );
          desired[id] = item;
        }
      }

      final toCancel = _scheduledMeetingIds.difference(desired.keys.toSet());
      for (final id in toCancel) {
        await _gateway.cancel(id);
        _scheduledMeetingIds.remove(id);
      }

      for (final entry in desired.entries) {
        final meeting = entry.value.meeting;
        await _gateway.schedule(
          id: entry.key,
          scheduledAt: entry.value.fireAt,
          title: 'Rapat Segera Dimulai: ${meeting.title}',
          body: '${meeting.timeRange} · ${settings.leadLabel}',
          channelId: NotifyNotificationChannels.meetingRemindersId,
          channelName: NotifyNotificationChannels.meetingRemindersName,
          channelDescription: NotifyNotificationChannels.meetingRemindersDesc,
          payload: 'meeting:${meeting.id}',
        );
        _scheduledMeetingIds.add(entry.key);
      }
    });
  }

  /// Menampilkan notifikasi sistem instan saat ada `@mention` atau aktivitas baru dari Realtime.
  Future<bool> notifyRealtimeActivity({
    required String activityId,
    required String actorName,
    required String actionText,
    required String targetTitle,
    required String targetType,
    required String targetId,
    required bool isMention,
    required NotificationSettingsModel settings,
    String? currentActorName,
  }) {
    return _serialized(() async {
      if (!settings.enabled || !settings.mentionAlertsEnabled) return false;
      if (activityId.isEmpty || !_notifiedActivityIds.add(activityId)) {
        return false;
      }

      // Jangan kirim notifikasi untuk aksi yang dilakukan sendiri, kecuali @mention eksplisit.
      final selfName = currentActorName?.trim().toLowerCase();
      final incomingActor = actorName.trim().toLowerCase();
      if (!isMention &&
          selfName != null &&
          selfName.isNotEmpty &&
          incomingActor == selfName) {
        return false;
      }

      final title = isMention
          ? '$actorName menyebut Anda'
          : '$actorName · Aktivitas Workspace';
      final body = '$actorName $actionText "$targetTitle"'.trim();
      final id = SynchroReminderCalculator.notificationIdFor(
        'activity',
        activityId,
      );

      await _gateway.show(
        id: id,
        title: title,
        body: body,
        channelId: NotifyNotificationChannels.mentionAlertsId,
        channelName: NotifyNotificationChannels.mentionAlertsName,
        channelDescription: NotifyNotificationChannels.mentionAlertsDesc,
        payload: '$targetType:$targetId',
      );
      return true;
    });
  }

  /// Mengirim notifikasi uji instan dari halaman Settings untuk memverifikasi izin & suara.
  Future<void> sendTestNotification() {
    return _serialized(() async {
      await _gateway.requestPermissions();
      await _gateway.show(
        id: SynchroReminderCalculator.notificationIdFor('test', 'notify'),
        title: 'Notify · Pengingat Aktif',
        body: 'Notifikasi deadline tugas, jadwal rapat, dan @mention siap digunakan.',
        channelId: NotifyNotificationChannels.mentionAlertsId,
        channelName: NotifyNotificationChannels.mentionAlertsName,
        channelDescription: NotifyNotificationChannels.mentionAlertsDesc,
        payload: 'inbox',
      );
    });
  }

  Future<void> cancelAll() {
    return _serialized(() async {
      _scheduledTaskIds.clear();
      _scheduledMeetingIds.clear();
      await _gateway.cancelAll();
    });
  }
}

final notificationGatewayProvider = Provider<NotificationGateway>((ref) {
  return LocalNotificationGateway();
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService(gateway: ref.watch(notificationGatewayProvider));
});

/// Koordinator reaktif yang otomatis menjadwalkan ulang pengingat tugas & rapat
/// setiap kali data Synchro atau preferensi notifikasi berubah.
final notificationReminderCoordinatorProvider = Provider<void>((ref) {
  final service = ref.watch(notificationServiceProvider);
  final settings = ref.watch(notificationSettingsProvider);
  final tasks = ref.watch(synchroTasksProvider).value;
  final meetings = ref.watch(synchroMeetingsProvider).value;

  if (tasks != null) {
    unawaited(service.syncTaskReminders(tasks: tasks, settings: settings));
  }
  if (meetings != null) {
    unawaited(
      service.syncMeetingReminders(meetings: meetings, settings: settings),
    );
  }
});
