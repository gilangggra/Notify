import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

void main() {
  group('TodayActivitiesService', () {
    test(
        'collects today Synchro tasks and meetings while ignoring past dates',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final synchroRepo = SynchroRepository(db: db);

      final ws = await wsRepo.createWorkspace(
        ownerId: 'user-1',
        name: 'Workspace Kerja',
      );

      final now = DateTime(2026, 12, 15, 9, 0);
      final yesterday = DateTime(2026, 12, 14, 9, 0);

      await synchroRepo.createTask(
        workspaceId: ws.id,
        title: 'Standup Tim',
        status: SynchroTaskStatus.done,
        dueDate: now,
        actorName: 'Gilang',
      );
      await synchroRepo.createTask(
        workspaceId: ws.id,
        title: 'Agenda Kemarin',
        dueDate: yesterday,
        actorName: 'Gilang',
      );
      await synchroRepo.createMeeting(
        workspaceId: ws.id,
        title: 'Client Feedback',
        meetingDate: now,
        timeRange: '01:00 PM',
        actorName: 'Gilang',
      );

      final summary = await buildTodayActivitiesSummary(
        db: db,
        workspaceId: ws.id,
        now: now,
      );

      expect(summary.dateLabel, '15 Des 2026');
      expect(summary.totalCount, 2);
      expect(summary.completedCount, 1);
      expect(summary.pendingCount, 1);
      expect(
        summary.items.map((item) => item.title).toList(),
        containsAll(['Standup Tim', 'Client Feedback']),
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
      final synchroRepo = SynchroRepository(db: db);

      final ws = await wsRepo.createWorkspace(
        ownerId: WorkspaceRepository.localGuestOwnerId,
        name: 'Workspace Pribadi',
      );
      await synchroRepo.createTask(
        workspaceId: ws.id,
        title: 'Review Desain Home UI',
        description: 'Cek komponen Synchro',
        dueDate: DateTime.now(),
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

      // Dashboard Synchro tetap menjadi halaman Home utama
      expect(find.text('Workspace Pribadi'), findsOneWidget);
      expect(find.text('Kegiatan Hari Ini'), findsOneWidget);
      expect(find.textContaining('Review Desain Home UI'), findsWidgets);
      expect(find.text('0/1 Selesai'), findsOneWidget);

      // Buka SynchroTaskDetailScreen terpadu dari kartu Review Desain Home UI & kirim komentar @mention + Reply ber-thread
      await tester.ensureVisible(find.text('Review Desain Home UI').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review Desain Home UI').first);
      await tester.pumpAndSettle();
      expect(find.text('Assignee'), findsOneWidget);
      expect(find.byTooltip('Priority'), findsOneWidget);
      expect(find.byTooltip('Menu Tugas'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Subtasks'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Subtasks'), findsOneWidget);

      // Pindah ke tab Comments lalu kirim komentar @mention
      await tester.ensureVisible(find.text('Comments'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comments'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Save'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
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

      // Uji Reply ber-thread & banner Membalas
      await tester.ensureVisible(find.text('Reply').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reply').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Membalas '), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Add a comment... (ketik @mention)',
        ),
        'Siap dicek!',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Siap dicek!'), findsOneWidget);

      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      // Footer card kini menampilkan jumlah komentar (2)
      expect(find.text('2'), findsWidgets);

      // Buka detail daftar kegiatan hari ini via CTA 'Lihat Agenda'
      await tester.ensureVisible(find.text('Lihat Agenda'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lihat Agenda'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Kegiatan Hari Ini ('), findsOneWidget);
      expect(find.text('Review Desain Home UI'), findsWidgets);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Buka Center (+) Quick Create Sheet dari Bottom Nav (termasuk AI Assistant)
      await tester.tap(find.byTooltip('Buat Baru'));
      await tester.pumpAndSettle();
      expect(find.text('Buat Baru'), findsOneWidget);
      expect(find.text('AI Assistant (Gemini)'), findsOneWidget);
      expect(find.text('Tanya Workspace (AI Q&A)'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Pindah ke tab Projects lalu Settings
      await tester.tap(find.text('Projects'));
      await tester.pumpAndSettle();
      expect(find.text('Belum Ada Proyek'), findsOneWidget);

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
      expect(find.text('Projects'), findsOneWidget);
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
      await tester.scrollUntilVisible(
        find.text('Subtasks'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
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

    testWidgets(
        'renders My Task cleanly on mobile viewport (390x844) and uses centered popups instead of bottom sheets',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final synchroRepo = SynchroRepository(db: db);

      final ws = await wsRepo.createWorkspace(
        ownerId: WorkspaceRepository.localGuestOwnerId,
        name: 'Synchro',
      );
      final task = await synchroRepo.createTask(
        workspaceId: ws.id,
        title: 'Sirien Dashboard',
        description: 'UI Testing',
        status: SynchroTaskStatus.inProgress,
        priority: SynchroPriority.urgent,
        progress: 25,
        dueDate: DateTime.now(),
        actorName: 'Gilang',
      );
      final tempDir = Directory.systemTemp.createTempSync('notify_att_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final sampleFile =
          File('${tempDir.path}${Platform.pathSeparator}design_notes.md');
      sampleFile.writeAsStringSync('# Design Notes\nWireframe siap ditinjau.');
      await synchroRepo.addAttachment(
        targetType: 'task',
        targetId: task.id,
        workspaceId: ws.id,
        fileName: 'design_notes.md',
        fileSize: '1 KB',
        filePath: sampleFile.path,
      );
      await synchroRepo.createMeeting(
        workspaceId: ws.id,
        title: 'Design Review',
        meetingDate: DateTime.now(),
        timeRange: '10:00 AM',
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

      await tester.tap(find.text('My Task').last);
      await tester.pumpAndSettle();

      // Verifikasi halaman My Task & Kanban card tampil rapi tanpa overflow
      expect(find.text('Task Calendar'), findsOneWidget);
      expect(find.text('All Task'), findsOneWidget);
      expect(find.text('Progress : '), findsWidgets);
      expect(find.text('25%'), findsWidgets);

      // 1. Inbox menggunakan popup (bukan BottomSheet)
      await tester.tap(find.byTooltip('Inbox aktivitas'));
      await tester.pumpAndSettle();
      expect(find.text('Inbox'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      // 2. Invite menggunakan popup (bukan BottomSheet)
      await tester.tap(find.text('Invite'));
      await tester.pumpAndSettle();
      expect(find.text('Anggota Synchro'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      // 3. Global Search menggunakan popup (bukan BottomSheet)
      await tester.tap(find.byTooltip('Cari global'));
      await tester.pumpAndSettle();
      expect(find.text('Cari di Workspace'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      // 4. Create Task dari tombol + di kolom Kanban menggunakan popup (bukan BottomSheet)
      await tester.ensureVisible(find.byTooltip('Tambah ke To-do'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tambah ke To-do'));
      await tester.pumpAndSettle();
      expect(find.text('Create Task'), findsWidgets);
      expect(find.text('Opsi Lanjutan'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // 5. Scroll kembali ke atas lalu Share Board menggunakan popup
      await tester.drag(find.byType(ListView).first, const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Bagikan My Task'));
      await tester.pumpAndSettle();
      expect(find.text('Bagikan My Task'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      // 6. Tap pill Meeting di Task Calendar membuka Detail Meeting popup & edit judul
      await tester.ensureVisible(find.text('Design Review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Design Review'));
      await tester.pumpAndSettle();
      expect(find.text('Detail Meeting'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextField, 'Design Review'),
        'Design Sync',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Design Sync'), findsOneWidget);

      // 7. Spreadsheet & Timeline tampil rapi dengan data nyata di viewport mobile
      await tester.ensureVisible(find.text('Spreadsheet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spreadsheet'));
      await tester.pumpAndSettle();
      expect(find.text('Task Name'), findsOneWidget);

      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();
      expect(find.text('Sirien Dashboard'), findsWidgets);

      // 8. Buka Detail Task dan ketuk lampiran untuk langsung melihat isi file bergaya Google Drive
      await tester.tap(find.text('Sirien Dashboard').last);
      await tester.pumpAndSettle();
      expect(find.text('Attachment (1)'), findsOneWidget);
      await tester.ensureVisible(find.text('design_notes.md'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('design_notes.md'));
      await tester.pumpAndSettle();
      expect(find.text('MD · 1 KB'), findsOneWidget);
      expect(find.textContaining('Wireframe siap ditinjau.'), findsOneWidget);
      expect(find.byTooltip('Simpan Salinan'), findsOneWidget);
      expect(find.byTooltip('Opsi lainnya'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
