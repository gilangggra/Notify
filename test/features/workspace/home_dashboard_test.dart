import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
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

      // Hero card menampilkan Kegiatan Hari Ini & agenda utama
      expect(find.text('Kegiatan Hari Ini'), findsOneWidget);
      expect(find.textContaining('Review Desain Home UI'), findsWidgets);
      expect(find.text('0/1 Selesai'), findsOneWidget);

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
      expect(find.text('Halaman Baru'), findsOneWidget);
      expect(find.text('Database Baru'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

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
  });
}
