import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/connectivity_sync_service.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/domain/synchro_recurrence.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

void main() {
  group('SynchroRecurrence calculations', () {
    test('computes daily, weekly, and month-end clamped monthly dates', () {
      final base = DateTime(2027, 1, 31, 9, 30);

      expect(
        computeNextRecurrenceDate(base, SynchroRecurrence.daily),
        DateTime(2027, 2, 1, 9, 30),
      );
      expect(
        computeNextRecurrenceDate(base, SynchroRecurrence.weekly),
        DateTime(2027, 2, 7, 9, 30),
      );
      // 2027 bukan tahun kabisat -> 31 Jan menjadi 28 Feb
      expect(
        computeNextRecurrenceDate(base, SynchroRecurrence.monthly),
        DateTime(2027, 2, 28, 9, 30),
      );
      // 2028 tahun kabisat -> 31 Jan menjadi 29 Feb
      expect(
        computeNextRecurrenceDate(
          DateTime(2028, 1, 31, 9, 30),
          SynchroRecurrence.monthly,
        ),
        DateTime(2028, 2, 29, 9, 30),
      );
      // 31 Mar -> 30 Apr
      expect(
        computeNextRecurrenceDate(
          DateTime(2027, 3, 31, 14, 0),
          SynchroRecurrence.monthly,
        ),
        DateTime(2027, 4, 30, 14, 0),
      );
    });

    test('generateRecurrenceSeries produces exact weekly schedule count', () {
      final dates = generateRecurrenceSeries(
        DateTime(2027, 1, 4, 10, 0),
        SynchroRecurrence.weekly,
        count: 4,
      );
      expect(dates, [
        DateTime(2027, 1, 4, 10, 0),
        DateTime(2027, 1, 11, 10, 0),
        DateTime(2027, 1, 18, 10, 0),
        DateTime(2027, 1, 25, 10, 0),
      ]);
    });
  });

  group('Recurring Task auto-spawning on completion', () {
    test('completing a recurring task spawns next occurrence with reset subtasks',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      final prefs = InMemoryPreferencesGateway();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          preferencesGatewayProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });

      final wsRepo = WorkspaceRepository(db: db, sync: SyncService(db: db));
      final ws = await wsRepo.ensureDefaultWorkspace(guestOwnerId);
      final repo = container.read(synchroRepositoryProvider);
      final recurrenceNotifier =
          container.read(synchroRecurrenceRulesProvider.notifier);

      final due = DateTime(2027, 1, 4, 9, 0);
      final task = await repo.createTask(
        workspaceId: ws.id,
        title: 'Laporan Mingguan',
        priority: SynchroPriority.urgent,
        dueDate: due,
        timeSlot: '09:00 AM',
        assignees: const ['Gilang'],
        actorName: 'Gilang',
      );
      await recurrenceNotifier.setTaskRule(task.id, SynchroRecurrence.weekly);

      await repo.addSubtask(
        taskId: task.id,
        workspaceId: ws.id,
        title: 'Kumpulkan metrik',
      );
      await repo.addSubtask(
        taskId: task.id,
        workspaceId: ws.id,
        title: 'Kirim ringkasan ke tim',
      );
      final initialSubtasks = await repo.watchSubtasks(task.id).first;
      await repo.toggleSubtask(initialSubtasks.first);

      // Tandai selesai -> siklus minggu berikutnya otomatis dibuat
      await repo.updateTask(
        id: task.id,
        status: SynchroTaskStatus.done,
        workspaceId: ws.id,
        actorName: 'Gilang',
        taskTitleForLog: task.title,
      );

      final allTasks = await repo.watchTasks(ws.id).first;
      expect(allTasks.length, 2);

      final completed = allTasks.firstWhere((t) => t.id == task.id);
      final next = allTasks.firstWhere((t) => t.id != task.id);

      expect(completed.status, SynchroTaskStatus.done);
      expect(recurrenceNotifier.ruleForTask(completed.id), SynchroRecurrence.none);

      expect(next.title, 'Laporan Mingguan');
      expect(next.status, SynchroTaskStatus.todo);
      expect(next.progress, 0);
      expect(next.dueDate.toLocal(), DateTime(2027, 1, 11, 9, 0));
      expect(recurrenceNotifier.ruleForTask(next.id), SynchroRecurrence.weekly);

      final nextSubtasks = await repo.watchSubtasks(next.id).first;
      expect(nextSubtasks.length, 2);
      expect(nextSubtasks.every((s) => !s.isDone), isTrue);
    });
  });

  group('Recurring Meeting UI', () {
    testWidgets('Schedule Meeting creates 4 weekly sessions when Mingguan selected',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final prefs = InMemoryPreferencesGateway();
      final wsRepo = WorkspaceRepository(db: db, sync: SyncService(db: db));
      final ws = await wsRepo.ensureDefaultWorkspace(guestOwnerId);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            preferencesGatewayProvider.overrideWithValue(prefs),
            notificationGatewayProvider.overrideWithValue(
              InMemoryNotificationGateway(),
            ),
            connectivityGatewayProvider.overrideWithValue(
              InMemoryConnectivityGateway(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => Center(
                  child: FilledButton(
                    onPressed: () => showScheduleSynchroMeetingSheet(
                      context: context,
                      ref: ref,
                    ),
                    child: const Text('Buka Jadwal'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka Jadwal'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).first,
        'Weekly Design Sync',
      );
      final weeklyChip = find.text('Mingguan');
      await tester.ensureVisible(weeklyChip);
      await tester.tap(weeklyChip);
      await tester.pumpAndSettle();

      // Default 4 sesi muncul dan langsung simpan
      expect(find.text('4 sesi'), findsOneWidget);
      await tester.tap(find.text('Save Meeting'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final meetings = await tester.runAsync(
        () => SynchroRepository(db: db).watchMeetings(ws.id).first,
      );
      expect(meetings?.length, 4);
      expect(
        meetings?.every((m) => m.title == 'Weekly Design Sync'),
        isTrue,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
