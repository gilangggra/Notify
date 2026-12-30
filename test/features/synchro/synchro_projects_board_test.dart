import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

void main() {
  group('Synchro Projects Board (Spreadsheet | Timeline | Kanban)', () {
    Future<({AppDatabase db, SynchroProjectModel p1, SynchroProjectModel p2})>
        seedWorkspace() async {
      final db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final synchroRepo = SynchroRepository(db: db);

      final ws = await wsRepo.createWorkspace(
        ownerId: WorkspaceRepository.localGuestOwnerId,
        name: 'Synchro',
      );
      final p1 = await synchroRepo.createProject(
        workspaceId: ws.id,
        title: 'ABC Projects - Dashboard',
        description: 'Dashboard utama klien ABC',
        status: SynchroTaskStatus.inProgress,
        priority: SynchroPriority.urgent,
        progress: 65,
        assignees: const ['Kiara Laras', 'Joe Tesla'],
        actorName: 'Gilang',
      );
      await synchroRepo.updateProject(id: p1.id, isFavorite: true);
      final p2 = await synchroRepo.createProject(
        workspaceId: ws.id,
        title: 'DEF Projects - Mobile',
        description: 'Aplikasi mobile DEF',
        status: SynchroTaskStatus.todo,
        priority: SynchroPriority.medium,
        progress: 20,
        assignees: const ['Tania'],
        actorName: 'Gilang',
      );

      final today = DateTime.now();
      await synchroRepo.createTask(
        workspaceId: ws.id,
        projectId: p1.id,
        title: 'Research & Discovery',
        description: 'User interview dan benchmark',
        status: SynchroTaskStatus.inProgress,
        priority: SynchroPriority.urgent,
        progress: 40,
        dueDate: today,
        timeSlot: '09:00 AM',
        assignees: const ['Kiara Laras', 'Joe Tesla'],
        tags: const ['Wireframing'],
        actorName: 'Gilang',
      );
      await synchroRepo.createTask(
        workspaceId: ws.id,
        projectId: p1.id,
        title: 'Build Component Library',
        description: 'Token warna & komponen Synchro',
        status: SynchroTaskStatus.review,
        priority: SynchroPriority.normal,
        progress: 80,
        dueDate: today,
        timeSlot: '11:00 AM',
        assignees: const ['Tania'],
        tags: const ['Hi-Fi Design'],
        actorName: 'Gilang',
      );
      await synchroRepo.createTask(
        workspaceId: ws.id,
        projectId: p2.id,
        title: 'Mobile Onboarding Flow',
        description: 'Desain splash & onboarding',
        status: SynchroTaskStatus.todo,
        priority: SynchroPriority.medium,
        progress: 10,
        dueDate: today,
        assignees: const ['Tania'],
        tags: const ['Mobile App'],
        actorName: 'Gilang',
      );
      await synchroRepo.createMeeting(
        workspaceId: ws.id,
        title: 'Sprint Sync ABC',
        meetingDate: today,
        timeRange: '10:00 AM',
        participants: const ['Kiara Laras', 'Joe Tesla'],
        actorName: 'Gilang',
      );

      return (db: db, p1: p1, p2: p2);
    }

    testWidgets(
      'renders grouped Spreadsheet, hourly Timeline, and Kanban cleanly on mobile (390x844)',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final seeded = await seedWorkspace();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(seeded.db),
            ],
            child: const NotifyApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        // Pindah ke tab Projects
        await tester.tap(find.text('Projects').last);
        await tester.pumpAndSettle();

        // Breadcrumb & header proyek aktif (ABC Projects - Dashboard)
        expect(find.text('ABC Projects - Dashboard'), findsWidgets);
        expect(find.text('Spreadsheet'), findsOneWidget);
        expect(find.text('Timeline'), findsOneWidget);
        expect(find.text('Kanban'), findsOneWidget);

        // Default view: Spreadsheet terkelompok per status & sub-grup section
        expect(find.text('Mark All'), findsNWidgets(2));
        expect(find.text('Wireframing'), findsOneWidget);
        expect(find.text('Hi-Fi Design'), findsOneWidget);
        expect(find.text('Research & Discovery'), findsOneWidget);
        expect(find.text('Build Component Library'), findsOneWidget);
        expect(find.text('Add Section'), findsNWidgets(2));

        // Beralih ke Timeline per jam (09:00 AM .. 03:00 PM) + tugas & meeting
        await tester.tap(find.text('Timeline'));
        await tester.pumpAndSettle();
        expect(find.text('09:00 AM'), findsWidgets);
        expect(find.text('10:00 AM'), findsWidgets);
        expect(find.text('Research & Discovery'), findsOneWidget);
        expect(find.text('Sprint Sync ABC'), findsOneWidget);

        // Ketuk kolom jam 09:00 AM untuk memindahkan indikator aktif
        await tester.tap(find.text('09:00 AM').first);
        await tester.pumpAndSettle();

        // Beralih ke Kanban Board
        await tester.tap(find.text('Kanban'));
        await tester.pumpAndSettle();
        expect(find.text('Research & Discovery'), findsOneWidget);

        // Ganti proyek melalui Project Switcher di breadcrumb
        await tester.tap(find.byTooltip('Pilih proyek'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('DEF Projects - Mobile'));
        await tester.pumpAndSettle();
        expect(find.text('Mobile Onboarding Flow'), findsOneWidget);
        expect(find.text('Research & Discovery'), findsNothing);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(seeded.db.close);
      },
    );

    testWidgets(
      'Mark All in Spreadsheet marks all tasks in status group as Completed',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1024, 768));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final seeded = await seedWorkspace();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(seeded.db),
            ],
            child: const NotifyApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Projects').last);
        await tester.pumpAndSettle();

        // Ketuk Mark All pertama (grup In Progress -> Research & Discovery)
        await tester.tap(find.text('Mark All').first);
        await tester.pumpAndSettle();

        final updatedTasks = await seeded.db.select(seeded.db.synchroTasks).get();
        final research = updatedTasks.firstWhere(
          (t) => t.title == 'Research & Discovery',
        );
        expect(research.status, SynchroTaskStatus.done.value);
        expect(research.progress, 100);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(seeded.db.close);
      },
    );
  });
}
