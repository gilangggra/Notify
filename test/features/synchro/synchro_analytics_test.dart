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
import 'package:notify/features/synchro/domain/synchro_analytics.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_analytics_screen.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

SynchroTaskModel _task({
  required String id,
  required String title,
  String? projectId,
  required SynchroTaskStatus status,
  required SynchroPriority priority,
  required DateTime dueDate,
  required DateTime updatedAt,
  List<String> assignees = const [],
}) {
  return SynchroTaskModel(
    id: id,
    workspaceId: 'ws-1',
    projectId: projectId,
    title: title,
    description: '',
    status: status,
    priority: priority,
    progress: status == SynchroTaskStatus.done ? 100 : 40,
    tags: const ['Task'],
    assignees: assignees,
    dueDate: dueDate,
    createdAt: updatedAt,
    updatedAt: updatedAt,
  );
}

void main() {
  group('computeSynchroAnalytics', () {
    test('calculates completion %, on-time %, streak, workload, and project health',
        () {
      final now = DateTime(2027, 1, 10, 14, 0);
      final project = SynchroProjectModel(
        id: 'p1',
        workspaceId: 'ws-1',
        title: 'Notify Mobile',
        description: '',
        status: SynchroTaskStatus.inProgress,
        priority: SynchroPriority.urgent,
        progress: 50,
        tags: const ['Mobile'],
        assignees: const ['Gilang'],
        dueDate: DateTime(2027, 1, 20),
        isFavorite: true,
        createdAt: DateTime(2027, 1, 1),
        updatedAt: now,
      );

      final tasks = [
        // Selesai tepat waktu hari ini
        _task(
          id: 't1',
          title: 'Setup Realtime',
          projectId: 'p1',
          status: SynchroTaskStatus.done,
          priority: SynchroPriority.urgent,
          dueDate: DateTime(2027, 1, 10),
          updatedAt: DateTime(2027, 1, 10, 9),
          assignees: const ['Gilang'],
        ),
        // Selesai tepat waktu kemarin -> streak 2 hari
        _task(
          id: 't2',
          title: 'Setup Notifikasi',
          projectId: 'p1',
          status: SynchroTaskStatus.done,
          priority: SynchroPriority.medium,
          dueDate: DateTime(2027, 1, 10),
          updatedAt: DateTime(2027, 1, 9, 16),
          assignees: const ['Gilang'],
        ),
        // Selesai terlambat (updatedAt > dueDate)
        _task(
          id: 't3',
          title: 'Fix Auth',
          projectId: 'p1',
          status: SynchroTaskStatus.done,
          priority: SynchroPriority.normal,
          dueDate: DateTime(2027, 1, 5),
          updatedAt: DateTime(2027, 1, 7, 10),
          assignees: const ['Budi'],
        ),
        // Aktif & overdue
        _task(
          id: 't4',
          title: 'Release APK',
          projectId: 'p1',
          status: SynchroTaskStatus.inProgress,
          priority: SynchroPriority.urgent,
          dueDate: DateTime(2027, 1, 8),
          updatedAt: DateTime(2027, 1, 9, 11),
          assignees: const ['Budi'],
        ),
      ];

      final stats = computeSynchroAnalytics(
        tasks: tasks,
        projects: [project],
        meetings: const [],
        range: AnalyticsTimeRange.days7,
        now: now,
      );

      expect(stats.totalTasks, 4);
      expect(stats.completedTasks, 3);
      expect(stats.activeTasks, 1);
      expect(stats.completionPercent, 75);
      expect(stats.overdueTasks, 1);
      expect(stats.urgentOpenTasks, 1);
      expect(stats.onTimeCompletedCount, 2);
      expect(stats.lateCompletedCount, 1);
      expect(stats.onTimePercent, 67);
      expect(stats.currentStreakDays, 2);
      expect(stats.dailyTrend.length, 7);

      // Budi punya 1 aktif (lebih tinggi dari Gilang 0 aktif), jadi di urutan pertama
      expect(stats.workloadByAssignee.first.name, 'Budi');
      expect(stats.workloadByAssignee.first.overdue, 1);
      expect(stats.workloadByAssignee[1].name, 'Gilang');
      expect(stats.workloadByAssignee[1].completed, 2);

      // Kesehatan proyek p1: 3/4 selesai = 75%, 1 terlambat
      expect(stats.projectHealth.single.effectiveProgress, 75);
      expect(stats.projectHealth.single.overdueTasks, 1);
    });
  });

  group('SynchroAnalyticsScreen UI', () {
    testWidgets('renders metrics, switches 7H/14H/30H range, and shows workload',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      final wsRepo = WorkspaceRepository(db: db, sync: SyncService(db: db));
      final synchroRepo = SynchroRepository(db: db);
      final ws = await wsRepo.ensureDefaultWorkspace(guestOwnerId);

      final proj = await synchroRepo.createProject(
        workspaceId: ws.id,
        title: 'Notify v2',
        actorName: 'Gilang',
      );
      final today = DateTime.now();
      await synchroRepo.createTask(
        workspaceId: ws.id,
        projectId: proj.id,
        title: 'Selesai Hari Ini',
        status: SynchroTaskStatus.done,
        priority: SynchroPriority.medium,
        dueDate: today,
        assignees: const ['Gilang'],
        actorName: 'Gilang',
      );
      await synchroRepo.createTask(
        workspaceId: ws.id,
        projectId: proj.id,
        title: 'Masih Overdue',
        status: SynchroTaskStatus.inProgress,
        priority: SynchroPriority.urgent,
        dueDate: today.subtract(const Duration(days: 2)),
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
          ],
          child: const MaterialApp(home: SynchroAnalyticsScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(find.text('Statistik Produktivitas'), findsOneWidget);
      expect(find.text('7 Hari Terakhir'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);

      // Ganti rentang ke 30H
      await tester.tap(find.text('30H'));
      await tester.pumpAndSettle();
      expect(find.text('30 Hari Terakhir'), findsOneWidget);

      // Scroll ke Beban Kerja Tim & Kesehatan Proyek
      await tester.scrollUntilVisible(
        find.text('Kesehatan Proyek'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Beban Kerja Tim'), findsOneWidget);
      expect(find.text('Budi'), findsOneWidget);
      expect(find.text('Gilang'), findsOneWidget);
      expect(find.text('Notify v2'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
