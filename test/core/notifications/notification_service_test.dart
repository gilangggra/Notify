import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/realtime_models.dart';
import 'package:notify/core/sync/realtime_sync_service.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/domain/auth_model.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

class _FakeRealtimeSub implements RealtimeWorkspaceSubscription {
  final eventsController = StreamController<RealtimeTableEvent>.broadcast();
  final presenceController = StreamController<List<OnlineMember>>.broadcast();
  final connectedController = StreamController<bool>.broadcast();

  @override
  Stream<RealtimeTableEvent> get events => eventsController.stream;

  @override
  Stream<List<OnlineMember>> get presence => presenceController.stream;

  @override
  Stream<bool> get connected => connectedController.stream;

  @override
  Future<void> updateActivePage(String? pageId) async {}

  @override
  Future<void> close() async {
    await eventsController.close();
    await presenceController.close();
    await connectedController.close();
  }
}

class _FakeRealtimeGateway implements RealtimeGateway {
  _FakeRealtimeSub? subscription;

  @override
  RealtimeWorkspaceSubscription subscribeWorkspace({
    required String workspaceId,
    required OnlineMember self,
  }) {
    final sub = _FakeRealtimeSub();
    subscription = sub;
    return sub;
  }
}

SynchroTaskModel _task({
  required String id,
  required String title,
  required DateTime dueDate,
  String? timeSlot,
  SynchroTaskStatus status = SynchroTaskStatus.todo,
  SynchroPriority priority = SynchroPriority.urgent,
}) {
  return SynchroTaskModel(
    id: id,
    workspaceId: 'ws-1',
    title: title,
    description: '',
    status: status,
    priority: priority,
    progress: status == SynchroTaskStatus.done ? 100 : 20,
    tags: const ['Task'],
    assignees: const ['Gilang'],
    dueDate: dueDate,
    timeSlot: timeSlot,
    createdAt: DateTime(2026, 12, 30, 8),
    updatedAt: DateTime(2026, 12, 30, 8),
  );
}

SynchroMeetingModel _meeting({
  required String id,
  required String title,
  required DateTime date,
  required String timeRange,
}) {
  return SynchroMeetingModel(
    id: id,
    workspaceId: 'ws-1',
    title: title,
    meetingDate: date,
    timeRange: timeRange,
    participants: const ['Gilang', 'Budi'],
    attachmentCount: 0,
    createdAt: DateTime(2026, 12, 30, 8),
  );
}

void main() {
  group('SynchroReminderCalculator', () {
    test('parses single slots and time ranges accurately', () {
      expect(
        SynchroReminderCalculator.parseStartTime('09:00 AM'),
        (hour: 9, minute: 0),
      );
      expect(
        SynchroReminderCalculator.parseStartTime('2:30 PM'),
        (hour: 14, minute: 30),
      );
      expect(
        SynchroReminderCalculator.parseStartTime('10:00 - 10:30 AM'),
        (hour: 10, minute: 0),
      );
      expect(
        SynchroReminderCalculator.parseStartTime('2:00 - 3:00 PM'),
        (hour: 14, minute: 0),
      );
      expect(
        SynchroReminderCalculator.parseStartTime('11:30 - 12:30 PM'),
        (hour: 11, minute: 30),
      );
      expect(
        SynchroReminderCalculator.parseStartTime('14.45'),
        (hour: 14, minute: 45),
      );
      expect(SynchroReminderCalculator.parseStartTime('invalid'), isNull);
    });

    test('computes task reminder time and skips completed or past tasks', () {
      final now = DateTime(2026, 12, 30, 10, 0);

      final upcoming = _task(
        id: 't1',
        title: 'Review PR',
        dueDate: DateTime(2026, 12, 30),
        timeSlot: '02:00 PM',
      );
      expect(
        SynchroReminderCalculator.computeTaskReminderTime(
          upcoming,
          leadMinutes: 30,
          now: now,
        ),
        DateTime(2026, 12, 30, 13, 30),
      );

      // Lead window passed (10:15 - 30m < 10:00) -> falls back to exact time (10:15)
      final soon = _task(
        id: 't2',
        title: 'Soon Task',
        dueDate: DateTime(2026, 12, 30),
        timeSlot: '10:15 AM',
      );
      expect(
        SynchroReminderCalculator.computeTaskReminderTime(
          soon,
          leadMinutes: 30,
          now: now,
        ),
        DateTime(2026, 12, 30, 10, 15),
      );

      // Completed task -> null
      final completed = _task(
        id: 't3',
        title: 'Done Task',
        dueDate: DateTime(2026, 12, 31),
        status: SynchroTaskStatus.done,
      );
      expect(
        SynchroReminderCalculator.computeTaskReminderTime(
          completed,
          leadMinutes: 30,
          now: now,
        ),
        isNull,
      );

      // Past task -> null
      final past = _task(
        id: 't4',
        title: 'Old Task',
        dueDate: DateTime(2026, 12, 29),
        timeSlot: '09:00 AM',
      );
      expect(
        SynchroReminderCalculator.computeTaskReminderTime(
          past,
          leadMinutes: 30,
          now: now,
        ),
        isNull,
      );
    });

    test('computes meeting reminder time from range', () {
      final now = DateTime(2026, 12, 30, 10, 0);
      final meeting = _meeting(
        id: 'm1',
        title: 'Sprint Review',
        date: DateTime(2026, 12, 30),
        timeRange: '2:00 - 3:00 PM',
      );
      expect(
        SynchroReminderCalculator.computeMeetingReminderTime(
          meeting,
          leadMinutes: 15,
          now: now,
        ),
        DateTime(2026, 12, 30, 13, 45),
      );
    });
  });

  group('NotificationService', () {
    test('schedules upcoming tasks & meetings and cancels completed/disabled',
        () async {
      final gateway = InMemoryNotificationGateway();
      final fixedNow = DateTime(2026, 12, 30, 10, 0);
      final service = NotificationService(
        gateway: gateway,
        clock: () => fixedNow,
      );
      const settings = NotificationSettingsModel(leadMinutes: 30);

      final t1 = _task(
        id: 'task-1',
        title: 'Desain UI',
        dueDate: DateTime(2026, 12, 30),
        timeSlot: '02:00 PM',
      );
      final m1 = _meeting(
        id: 'meet-1',
        title: 'Sync Tim',
        date: DateTime(2026, 12, 30),
        timeRange: '03:00 - 03:30 PM',
      );

      await service.syncTaskReminders(tasks: [t1], settings: settings);
      await service.syncMeetingReminders(meetings: [m1], settings: settings);

      final t1Id = SynchroReminderCalculator.notificationIdFor('task', 'task-1');
      final m1Id =
          SynchroReminderCalculator.notificationIdFor('meeting', 'meet-1');
      expect(gateway.scheduled.containsKey(t1Id), isTrue);
      expect(gateway.scheduled[t1Id]!.scheduledAt, DateTime(2026, 12, 30, 13, 30));
      expect(gateway.scheduled.containsKey(m1Id), isTrue);
      expect(gateway.scheduled[m1Id]!.scheduledAt, DateTime(2026, 12, 30, 14, 30));

      // Menandai task selesai membatalkan pengingatnya
      await service.syncTaskReminders(
        tasks: [
          _task(
            id: 'task-1',
            title: 'Desain UI',
            dueDate: DateTime(2026, 12, 30),
            timeSlot: '02:00 PM',
            status: SynchroTaskStatus.done,
          ),
        ],
        settings: settings,
      );
      expect(gateway.scheduled.containsKey(t1Id), isFalse);
      expect(gateway.cancelledIds, contains(t1Id));

      // Menonaktifkan pengingat rapat membatalkan pengingat rapat
      await service.syncMeetingReminders(
        meetings: [m1],
        settings: settings.copyWith(meetingRemindersEnabled: false),
      );
      expect(gateway.scheduled.containsKey(m1Id), isFalse);
    });

    test('deduplicates and filters realtime activity alerts', () async {
      final gateway = InMemoryNotificationGateway();
      final service = NotificationService(gateway: gateway);
      const settings = NotificationSettingsModel();

      // Aktivitas sendiri (non-mention) diabaikan
      expect(
        await service.notifyRealtimeActivity(
          activityId: 'act-self',
          actorName: 'Gilang',
          actionText: 'membuat tugas',
          targetTitle: 'Testing',
          targetType: 'task',
          targetId: 't-1',
          isMention: false,
          settings: settings,
          currentActorName: 'Gilang',
        ),
        isFalse,
      );
      expect(gateway.shown, isEmpty);

      // @Mention dari rekan dikirim
      expect(
        await service.notifyRealtimeActivity(
          activityId: 'act-mention-1',
          actorName: 'Budi',
          actionText: 'menyebut Anda di',
          targetTitle: 'Sprint Realtime',
          targetType: 'task',
          targetId: 't-2',
          isMention: true,
          settings: settings,
          currentActorName: 'Gilang',
        ),
        isTrue,
      );
      expect(gateway.shown.length, 1);
      expect(gateway.shown.first.title, 'Budi menyebut Anda');

      // Duplikat ID yang sama tidak dikirim dua kali
      expect(
        await service.notifyRealtimeActivity(
          activityId: 'act-mention-1',
          actorName: 'Budi',
          actionText: 'menyebut Anda di',
          targetTitle: 'Sprint Realtime',
          targetType: 'task',
          targetId: 't-2',
          isMention: true,
          settings: settings,
          currentActorName: 'Gilang',
        ),
        isFalse,
      );
      expect(gateway.shown.length, 1);
    });
  });

  group('Notification Settings UI & Realtime Alert Integration', () {
    testWidgets(
      'opens notification settings dialog, sends test alert, and receives realtime mention',
      (WidgetTester tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        final sync = SyncService(db: db);
        final wsRepo = WorkspaceRepository(db: db, sync: sync);
        final ws = await wsRepo.createWorkspace(
          ownerId: 'user-1',
          name: 'Tim Notify',
        );
        final gateway = InMemoryNotificationGateway();
        final fakeRealtime = _FakeRealtimeGateway();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              preferencesGatewayProvider.overrideWithValue(
                InMemoryPreferencesGateway(),
              ),
              notificationGatewayProvider.overrideWithValue(gateway),
              realtimeGatewayProvider.overrideWithValue(fakeRealtime),
              currentUserProvider.overrideWithValue(
                const AppUser(
                  id: 'user-1',
                  email: 'gilang@notify.app',
                  displayName: 'Gilang',
                ),
              ),
            ],
            child: const NotifyApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // 1. Pindah ke tab Settings dan buka Notifikasi & Pengingat
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();

        final notifTile = find.text('Notifikasi & Pengingat');
        await tester.scrollUntilVisible(notifTile, 200);
        await tester.drag(find.byType(ListView).first, const Offset(0, -140));
        await tester.pumpAndSettle();
        expect(notifTile, findsOneWidget);
        await tester.tap(notifTile);
        await tester.pumpAndSettle();

        // 2. Pilih 1 jam & kirim notifikasi uji
        final oneHourChip = find.text('1 jam');
        await tester.ensureVisible(oneHourChip);
        await tester.pumpAndSettle();
        await tester.tap(oneHourChip);
        await tester.pumpAndSettle();

        final testBtn = find.text('Kirim Notifikasi Uji');
        await tester.ensureVisible(testBtn);
        await tester.pumpAndSettle();
        await tester.tap(testBtn);
        await tester.pumpAndSettle();

        expect(
          gateway.shown.any((n) => n.title == 'Notify · Pengingat Aktif'),
          isTrue,
        );

        // Tutup dialog
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.text('Aktif · 1 jam sebelumnya'), findsOneWidget);

        // 3. Emit event Realtime @mention dari rekan tim
        final now = DateTime.now().toUtc().toIso8601String();
        fakeRealtime.subscription!.eventsController.add(
          RealtimeTableEvent(
            table: 'synchro_activity_logs',
            action: RealtimeEventAction.upsert,
            record: {
              'id': 'act-live-mention-1',
              'workspace_id': ws.id,
              'actor_name': 'Budi',
              'action_text': 'menyebut Anda di',
              'target_title': 'Release v1.1',
              'target_type': 'task',
              'target_id': 'task-99',
              'is_mention': true,
              'created_at': now,
            },
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump();

        expect(
          gateway.shown.any((n) => n.title == 'Budi menyebut Anda'),
          isTrue,
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(db.close);
      },
    );
  });
}
