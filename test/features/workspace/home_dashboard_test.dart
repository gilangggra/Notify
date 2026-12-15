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

  group('HomeDashboardView & Modern Bottom Navigation UI', () {
    testWidgets(
        'renders Today Activities Hero Card, opens agenda sheet, switches tabs, and opens Quick Create sheet',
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

      // Hero / Today Projects Synchro menampilkan Kegiatan Hari Ini & agenda utama
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Kegiatan Hari Ini'), findsOneWidget);
      expect(find.textContaining('Review Desain Home UI'), findsWidgets);
      expect(find.text('0/1 Selesai'), findsOneWidget);

      // Buka Synchro Detail Modal dari kartu To Do Hari Ini & kirim komentar @mention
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

      // Pindah ke tab Pages (Apple Notes Master List), buka editor, lalu kembali via 'Semua Halaman'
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

      // Pindah ke tab Settings lalu Databases
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Setelan'), findsOneWidget);

      await tester.tap(find.text('Databases'));
      await tester.pumpAndSettle();
      expect(find.text('Belum Ada Database'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets(
        'creates Synchro task, opens persisted Detail Modal, posts @mention comment, likes it, and toggles My Task completion',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final synchroRepo = SynchroRepository(db: db);

      final ws = await wsRepo.createWorkspace(
        ownerId: WorkspaceRepository.localGuestOwnerId,
        name: 'Synchro Team',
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

      // Buat Tugas Synchro via tombol Quick Actions 'Create Task'
      await tester.tap(find.text('Create Task'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Judul tugas'),
        'Setup Wireframe',
      );
      await tester.tap(find.text('Save Task'));
      await tester.pumpAndSettle();

      // Tugas tampil di Kegiatan Hari Ini & Today Projects
      expect(find.text('Setup Wireframe'), findsWidgets);

      // Buka Detail Modal untuk Setup Wireframe, tulis komentar @mention & Like
      await tester.tap(find.text('Setup Wireframe').first);
      await tester.pumpAndSettle();
      expect(find.text('Assignee'), findsOneWidget);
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

      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      // Buka Drawer -> My Task -> tandai tugas selesai
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My Task'));
      await tester.pumpAndSettle();

      expect(find.text('Setup Wireframe'), findsOneWidget);
      await tester.tap(find.byTooltip('Tandai selesai'));
      await tester.pumpAndSettle();

      final savedTasks = await db.select(db.synchroTasks).get();
      expect(savedTasks.single.status, SynchroTaskStatus.done.value);
      expect(savedTasks.single.progress, 100);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
