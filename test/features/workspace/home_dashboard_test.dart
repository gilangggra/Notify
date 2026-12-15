import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

void main() {
  group('TodayActivitiesService', () {
    test(
        'collects today database events and page checklist items while ignoring past dates',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final dbRepo = DatabaseRepository(db: db, sync: sync);

      final ws = await wsRepo.createWorkspace(
        ownerId: 'user-1',
        name: 'Workspace Kerja',
      );
      final database = await dbRepo.createDatabase(
        workspaceId: ws.id,
        title: 'Jadwal Harian',
      );
      final fields = await dbRepo.watchFields(database.id).first;
      final titleField =
          fields.firstWhere((f) => f.type == DatabaseFieldType.text);
      final dateField = await dbRepo.addField(
        databaseId: database.id,
        name: 'Tanggal',
        type: DatabaseFieldType.date,
      );
      final doneField = await dbRepo.addField(
        databaseId: database.id,
        name: 'Selesai',
        type: DatabaseFieldType.checkbox,
      );

      final now = DateTime(2026, 12, 15, 9, 0);
      final todayStr = '2026-12-15';
      final yesterdayStr = '2026-12-14';

      await dbRepo.addRow(
        databaseId: database.id,
        cells: {
          titleField.id: 'Standup Tim',
          dateField.id: todayStr,
          doneField.id: true,
        },
      );
      await dbRepo.addRow(
        databaseId: database.id,
        cells: {
          titleField.id: 'Agenda Kemarin',
          dateField.id: yesterdayStr,
          doneField.id: false,
        },
      );

      final pageContent = jsonEncode({
        'document': {
          'type': 'page',
          'children': [
            {
              'type': 'todo_list',
              'data': {
                'checked': false,
                'delta': [
                  {'insert': 'Kirim Laporan Harian'},
                ],
              },
            },
            {
              'type': 'todo_list',
              'data': {
                'checked': true,
                'delta': [
                  {'insert': 'Sinkronkan Repo'},
                ],
              },
            },
          ],
        },
      });
      await wsRepo.createPage(
        workspaceId: ws.id,
        title: 'Catatan Harian',
        contentJson: pageContent,
      );

      final pages = await wsRepo.watchPages(ws.id).first;
      final summary = await buildTodayActivitiesSummary(
        db: db,
        workspaceId: ws.id,
        pages: pages,
        now: now,
      );

      expect(summary.dateLabel, '15 Des 2026');
      expect(summary.totalCount, 3);
      expect(summary.completedCount, 2);
      expect(summary.pendingCount, 1);
      expect(
        summary.items.map((item) => item.title).toList(),
        containsAll(['Standup Tim', 'Kirim Laporan Harian', 'Sinkronkan Repo']),
      );
      expect(
        summary.items.any((item) => item.title == 'Agenda Kemarin'),
        isFalse,
      );

      await db.close();
    });
  });

  group('HomeDashboardView & Synchro My Task Page UI', () {
    testWidgets(
        'renders Dashboard Home (Kegiatan Hari Ini, KPI, Quick Create, Bottom Nav)',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);

      final ws = await wsRepo.createWorkspace(
        ownerId: WorkspaceRepository.localGuestOwnerId,
        name: 'Workspace Pribadi',
      );
      final content = jsonEncode({
        'document': {
          'type': 'page',
          'children': [
            {
              'type': 'todo_list',
              'data': {
                'checked': false,
                'delta': [
                  {'insert': 'Review Desain Home UI'},
                ],
              },
            },
          ],
        },
      });
      await wsRepo.createPage(
        workspaceId: ws.id,
        title: 'To Do Hari Ini',
        contentJson: content,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // Dashboard Synchro tetap menjadi halaman Home utama
      expect(find.text('Workspace Pribadi'), findsOneWidget);
      expect(find.text('Kegiatan Hari Ini'), findsOneWidget);
      expect(find.textContaining('Review Desain Home UI'), findsWidgets);
      expect(find.text('0/1 Selesai'), findsOneWidget);

      // Buka Detail Modal dari kartu To Do Hari Ini & kirim komentar @mention
      await tester.tap(find.text('To Do Hari Ini').first);
      await tester.pumpAndSettle();
      expect(find.text('Assignee'), findsOneWidget);
      expect(find.text('Priority'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Add a comment... (ketik @mention)',
        ),
        'Cek progres @kiaralaras',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Cek progres @kiaralaras'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      // Buka detail daftar kegiatan hari ini via CTA 'Lihat Agenda'
      await tester.tap(find.text('Lihat Agenda'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Kegiatan Hari Ini ('), findsOneWidget);
      expect(find.text('To Do Hari Ini'), findsWidgets);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Buka Center (+) Quick Create Sheet dari Bottom Nav
      await tester.tap(find.byTooltip('Buat Baru'));
      await tester.pumpAndSettle();
      expect(find.text('Buat Baru'), findsOneWidget);
      expect(find.text('Halaman Baru'), findsWidgets);
      expect(find.text('Database Baru'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Pindah ke tab Pages, buka editor, lalu kembali via 'Semua Halaman'
      await tester.tap(find.text('Pages').last);
      await tester.pumpAndSettle();
      expect(find.text('SEMUA CATATAN (1)'), findsOneWidget);
      expect(find.text('To Do Hari Ini'), findsOneWidget);

      await tester.tap(find.text('To Do Hari Ini'));
      await tester.pumpAndSettle();
      expect(find.text('Semua Halaman'), findsOneWidget);

      await tester.tap(find.text('Semua Halaman'));
      await tester.pumpAndSettle();
      expect(find.text('SEMUA CATATAN (1)'), findsOneWidget);

      // Pindah ke tab Databases lalu buka Settings dari Drawer
      await tester.tap(find.text('Databases'));
      await tester.pumpAndSettle();
      expect(find.text('Belum Ada Database'), findsOneWidget);

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Settings'),
        120,
        scrollable: find.descendant(
          of: find.byType(Drawer),
          matching: find.byType(Scrollable),
        ).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Setelan'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets(
        'opens separate My Task page with Task Calendar & All Task (Kanban/Spreadsheet/Timeline), creates task with subtasks, opens Detail Screen, and updates progress',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final synchroRepo = SynchroRepository(db: db);

      final ws = await wsRepo.createWorkspace(
        ownerId: WorkspaceRepository.localGuestOwnerId,
        name: 'Synchro',
      );
      await synchroRepo.createProject(
        workspaceId: ws.id,
        title: 'Sosro Mobile App',
        description: 'Replikasi UI & UX Synchro',
        priority: SynchroPriority.urgent,
        progress: 40,
        actorName: 'Gilang',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // Dari Dashboard -> ketuk tab 'My Task' langsung di Bottom Navbar (navbar tetap tampil!)
      expect(find.text('Kegiatan Hari Ini'), findsOneWidget);
      await tester.tap(find.text('My Task').last);
      await tester.pumpAndSettle();

      // Verifikasi Bottom Navbar tetap terlihat & tab My Task aktif
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Databases'), findsOneWidget);
      expect(find.text('Task Calendar'), findsOneWidget);
      expect(find.text('All Task'), findsOneWidget);
      expect(find.text('Kanban'), findsOneWidget);

      await tester.tap(find.text('Spreadsheet'));
      await tester.pumpAndSettle();
      expect(
        find.text('Belum ada tugas untuk ditampilkan di Spreadsheet.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();
      expect(
        find.text('Belum ada tugas untuk ditampilkan di Timeline.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Kanban'));
      await tester.pumpAndSettle();

      // Buka Create Task modal dari halaman My Task + tambahkan 2 subtasks
      await tester.tap(find.text('Create Task'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Judul tugas (mis. ABC Dashboard)'),
        'ABC Dashboard',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Create wireframe for Dashboard page',
      );

      await tester.ensureVisible(find.text('Add Section'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Section'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Tambahkan subtask'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Tambah subtask...'),
        'Meeting & Video Mapping',
      );
      await tester.tap(find.byTooltip('Tambahkan subtask'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Tambahkan subtask'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Tambah subtask...'),
        'Collect moodboards',
      );
      await tester.tap(find.byTooltip('Tambahkan subtask'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Ketuk kartu Kanban 'ABC Dashboard' -> buka SynchroTaskDetailScreen
      await tester.ensureVisible(find.text('ABC Dashboard').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ABC Dashboard').last);
      await tester.pumpAndSettle();
      expect(find.text('Attachment (0)'), findsOneWidget);
      expect(find.text('Subtasks'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -260));
      await tester.pumpAndSettle();
      expect(find.text('Our Design Process'), findsOneWidget);

      // Centang 1 dari 2 subtask -> progress otomatis 50%
      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(find.text('Progress : 50%'), findsOneWidget);

      // Tab Comments -> @mention -> Like
      await tester.ensureVisible(find.text('Comments'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comments'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Add a comment... (ketik @mention)',
        ),
        'Cek wireframe @kiaralaras',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Cek wireframe @kiaralaras'), findsOneWidget);

      await tester.tap(find.text('Like'));
      await tester.pumpAndSettle();
      expect(find.text('Liked (1)'), findsOneWidget);

      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      final savedTasks = await db.select(db.synchroTasks).get();
      expect(savedTasks.single.title, 'ABC Dashboard');
      expect(savedTasks.single.progress, 50);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
