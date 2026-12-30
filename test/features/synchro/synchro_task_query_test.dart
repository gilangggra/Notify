import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/connectivity_sync_service.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/domain/auth_model.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/domain/synchro_task_query.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

SynchroTaskModel _makeTask({
  required String id,
  required String title,
  required DateTime dueDate,
  required DateTime updatedAt,
  SynchroTaskStatus status = SynchroTaskStatus.todo,
  SynchroPriority priority = SynchroPriority.medium,
  List<String> assignees = const [],
  List<String> tags = const ['Task'],
}) {
  return SynchroTaskModel(
    id: id,
    workspaceId: 'ws-1',
    title: title,
    description: '',
    status: status,
    priority: priority,
    progress: status == SynchroTaskStatus.done ? 100 : 20,
    tags: tags,
    assignees: assignees,
    dueDate: dueDate,
    createdAt: updatedAt,
    updatedAt: updatedAt,
  );
}

void main() {
  group('applySynchroTaskQuery', () {
    final now = DateTime(2026, 12, 30, 10, 0); // Wednesday
    final tasks = [
      _makeTask(
        id: 'overdue-1',
        title: 'Beta Fix Crash',
        dueDate: DateTime(2026, 12, 28),
        updatedAt: DateTime(2026, 12, 28, 9),
        priority: SynchroPriority.urgent,
        assignees: const ['Gilang'],
      ),
      _makeTask(
        id: 'done-past',
        title: 'Alpha Old Done',
        dueDate: DateTime(2026, 12, 27),
        updatedAt: DateTime(2026, 12, 27, 9),
        status: SynchroTaskStatus.done,
        priority: SynchroPriority.normal,
        assignees: const ['Gilang'],
      ),
      _makeTask(
        id: 'today-1',
        title: 'Gamma Sprint Review',
        dueDate: DateTime(2026, 12, 30),
        updatedAt: DateTime(2026, 12, 30, 8),
        priority: SynchroPriority.medium,
        assignees: const ['budi@notify.app'],
      ),
      _makeTask(
        id: 'future-1',
        title: 'Delta Roadmap',
        dueDate: DateTime(2027, 1, 10),
        updatedAt: DateTime(2026, 12, 30, 9),
        priority: SynchroPriority.normal,
        assignees: const ['gilang@notify.app'],
      ),
    ];

    test('filters assignedToMeOnly across displayName, email, and prefix', () {
      final res = applySynchroTaskQuery(
        tasks,
        spec: const SynchroTaskFilterSpec(assignedToMeOnly: true),
        currentUserIdentifiers: const ['Gilang', 'gilang@notify.app'],
        now: now,
      );
      expect(
        res.map((t) => t.id).toSet(),
        {'overdue-1', 'done-past', 'future-1'},
      );
    });

    test('filters overdue tasks while excluding completed tasks', () {
      final res = applySynchroTaskQuery(
        tasks,
        spec: const SynchroTaskFilterSpec(
          dateFilter: SynchroDateFilter.overdue,
        ),
        now: now,
      );
      expect(res.map((t) => t.id).toList(), ['overdue-1']);
    });

    test('filters today and thisWeek accurately', () {
      final todayRes = applySynchroTaskQuery(
        tasks,
        spec: const SynchroTaskFilterSpec(dateFilter: SynchroDateFilter.today),
        now: now,
      );
      expect(todayRes.map((t) => t.id).toList(), ['today-1']);

      final weekRes = applySynchroTaskQuery(
        tasks,
        spec: const SynchroTaskFilterSpec(
          dateFilter: SynchroDateFilter.thisWeek,
        ),
        now: now,
      );
      expect(weekRes.map((t) => t.id).toSet(), {'overdue-1', 'today-1'});
    });

    test('sorts by dueDateAsc, priorityDesc, and titleAsc', () {
      final byDue = applySynchroTaskQuery(
        tasks,
        spec: const SynchroTaskFilterSpec(
          sortBy: SynchroTaskSortOption.dueDateAsc,
        ),
        now: now,
      );
      expect(
        byDue.map((t) => t.id).toList(),
        ['done-past', 'overdue-1', 'today-1', 'future-1'],
      );

      final byPriority = applySynchroTaskQuery(
        tasks,
        spec: const SynchroTaskFilterSpec(
          sortBy: SynchroTaskSortOption.priorityDesc,
        ),
        now: now,
      );
      expect(
        byPriority.map((t) => t.id).toList(),
        ['overdue-1', 'today-1', 'done-past', 'future-1'],
      );

      final byTitle = applySynchroTaskQuery(
        tasks,
        spec: const SynchroTaskFilterSpec(
          sortBy: SynchroTaskSortOption.titleAsc,
        ),
        now: now,
      );
      expect(
        byTitle.map((t) => t.id).toList(),
        ['done-past', 'overdue-1', 'future-1', 'today-1'],
      );
    });
  });

  group('My Task Quick Filters & Sort UI', () {
    testWidgets(
      'filters by Tugas Saya, Terlambat, Urgent, and sorts tasks in My Task',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final db = AppDatabase(NativeDatabase.memory());
        final sync = SyncService(db: db);
        final wsRepo = WorkspaceRepository(db: db, sync: sync);
        final synchroRepo = SynchroRepository(db: db);
        final ws = await wsRepo.createWorkspace(
          ownerId: 'user-1',
          name: 'Workspace Filter',
        );

        final today = DateTime.now();
        await synchroRepo.createTask(
          workspaceId: ws.id,
          title: 'Tugas Terlambat Gilang',
          priority: SynchroPriority.urgent,
          dueDate: today.subtract(const Duration(days: 2)),
          assignees: const ['Gilang'],
          actorName: 'Gilang',
        );
        await synchroRepo.createTask(
          workspaceId: ws.id,
          title: 'Tugas Hari Ini Budi',
          priority: SynchroPriority.normal,
          dueDate: today,
          assignees: const ['Budi'],
          actorName: 'Budi',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              preferencesGatewayProvider.overrideWithValue(
                InMemoryPreferencesGateway(),
              ),
              notificationGatewayProvider.overrideWithValue(
                InMemoryNotificationGateway(),
              ),
              connectivityGatewayProvider.overrideWithValue(
                InMemoryConnectivityGateway(),
              ),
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

        // Pindah ke tab My Task
        await tester.tap(find.text('My Task'));
        await tester.pumpAndSettle();

        expect(find.text('Tugas Saya'), findsOneWidget);
        expect(find.text('Terlambat (1)'), findsOneWidget);

        // 1. Filter Tugas Saya -> hanya tugas Gilang tampil
        await tester.tap(find.text('Tugas Saya'));
        await tester.pumpAndSettle();
        expect(find.text('Tugas Terlambat Gilang'), findsWidgets);
        expect(find.text('Tugas Hari Ini Budi'), findsNothing);

        // 2. Kombinasi dengan Hari Ini -> kosong + tombol Reset Filter muncul
        final hariIniChip = find.text('Hari Ini');
        await tester.ensureVisible(hariIniChip);
        await tester.pumpAndSettle();
        await tester.tap(hariIniChip);
        await tester.pumpAndSettle();

        final resetBtn = find.text('Reset Filter');
        await tester.scrollUntilVisible(
          resetBtn,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(resetBtn, findsOneWidget);

        // 3. Reset Filter -> kedua tugas tampil kembali
        await tester.tap(resetBtn);
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView).first, const Offset(0, 600));
        await tester.pumpAndSettle();
        expect(find.text('Tugas Terlambat Gilang'), findsWidgets);
        expect(find.text('Tugas Hari Ini Budi'), findsWidgets);

        // 4. Urutkan berdasarkan Deadline Terdekat
        await tester.tap(find.byTooltip('Urutkan tugas'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Deadline Terdekat'));
        await tester.pumpAndSettle();
        expect(find.text('Deadline'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(db.close);
      },
    );
  });
}
