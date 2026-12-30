import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

void main() {
  group('Automated Usability & Accessibility Testing', () {
    test('InputDecorationTheme tidak pernah menaruh teks label di garis border', () {
      expect(
        AppTheme.light.inputDecorationTheme.floatingLabelBehavior,
        FloatingLabelBehavior.never,
      );
      expect(
        AppTheme.dark.inputDecorationTheme.floatingLabelBehavior,
        FloatingLabelBehavior.never,
      );
    });
    Future<({AppDatabase db, String wsId, SynchroProjectModel p1, SynchroProjectModel p2})>
        seedUsabilityWorkspace() async {
      final db = AppDatabase(NativeDatabase.memory());
      final wsRepo = WorkspaceRepository(db: db, sync: SyncService(db: db));
      final synchroRepo = SynchroRepository(db: db);

      final ws = await wsRepo.createWorkspace(
        ownerId: WorkspaceRepository.localGuestOwnerId,
        name: 'Synchro Usability',
      );
      final p1 = await synchroRepo.createProject(
        workspaceId: ws.id,
        title: 'ABC Projects - Dashboard',
        description: 'Dashboard utama untuk pengujian usability',
        status: SynchroTaskStatus.inProgress,
        priority: SynchroPriority.urgent,
        progress: 50,
        assignees: const ['Kiara Laras', 'Joe Tesla'],
        actorName: 'Gilang',
      );
      final p2 = await synchroRepo.createProject(
        workspaceId: ws.id,
        title: 'Favorit Mobile App',
        description: 'Proyek favorit untuk uji navigasi Drawer',
        status: SynchroTaskStatus.todo,
        priority: SynchroPriority.medium,
        progress: 25,
        assignees: const ['Tania'],
        actorName: 'Gilang',
      );
      await synchroRepo.updateProject(id: p2.id, isFavorite: true);

      final today = DateTime.now();
      await synchroRepo.createTask(
        workspaceId: ws.id,
        projectId: p1.id,
        title: 'Wireframe Beranda',
        description: 'Sketsa struktur navigasi',
        status: SynchroTaskStatus.inProgress,
        priority: SynchroPriority.urgent,
        progress: 40,
        dueDate: today,
        timeSlot: '09:00 AM',
        assignees: const ['Kiara Laras'],
        tags: const ['Wireframing'],
        actorName: 'Gilang',
      );
      await synchroRepo.createTask(
        workspaceId: ws.id,
        projectId: p1.id,
        title: 'Audit Kontras Warna',
        description: 'Pastikan keterbacaan dark mode',
        status: SynchroTaskStatus.todo,
        priority: SynchroPriority.normal,
        progress: 0,
        dueDate: today.add(const Duration(days: 5)),
        timeSlot: '01:00 PM',
        assignees: const ['Joe Tesla'],
        tags: const ['QA'],
        actorName: 'Gilang',
      );
      await synchroRepo.createTask(
        workspaceId: ws.id,
        projectId: p2.id,
        title: 'Navigasi Tab Mobile',
        description: 'Alur proyek favorit',
        status: SynchroTaskStatus.inProgress,
        priority: SynchroPriority.medium,
        progress: 30,
        dueDate: today,
        assignees: const ['Tania'],
        tags: const ['Mobile'],
        actorName: 'Gilang',
      );
      await synchroRepo.createMeeting(
        workspaceId: ws.id,
        title: 'Usability Debrief',
        meetingDate: today,
        timeRange: '10:00 AM',
        participants: const ['Kiara Laras', 'Tania'],
        actorName: 'Gilang',
      );

      return (db: db, wsId: ws.id, p1: p1, p2: p2);
    }

    testWidgets(
      'Error Prevention: menghapus tugas dan meeting memerlukan konfirmasi sebelum terhapus',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final seeded = await seedUsabilityWorkspace();
        final prefs = InMemoryPreferencesGateway();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(seeded.db),
              preferencesGatewayProvider.overrideWithValue(prefs),
            ],
            child: const NotifyApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        // Buka tab My Task (default Kanban)
        await tester.tap(find.text('My Task').last);
        await tester.pumpAndSettle();

        // 1. Uji hapus tugas -> klik Batal -> tugas tetap ada!
        await tester.ensureVisible(find.byTooltip('Menu tugas').first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Menu tugas').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hapus Tugas'));
        await tester.pumpAndSettle();

        expect(find.text('Hapus Tugas?'), findsOneWidget);
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();

        var tasksAfterCancel =
            await seeded.db.select(seeded.db.synchroTasks).get();
        expect(tasksAfterCancel.length, 3);

        // 2. Uji hapus tugas -> klik Hapus -> tugas terhapus & SnackBar muncul
        await tester.tap(find.byTooltip('Menu tugas').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hapus Tugas'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();

        var tasksAfterDelete =
            await seeded.db.select(seeded.db.synchroTasks).get();
        expect(tasksAfterDelete.length, 2);

        // 3. Uji hapus meeting -> Batal menjaga meeting, Hapus menghapus meeting
        await tester.drag(find.byType(ListView).first, const Offset(0, 400));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Usability Debrief'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Usability Debrief'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        expect(find.text('Hapus Meeting?'), findsOneWidget);

        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(
          (await seeded.db.select(seeded.db.synchroMeetings).get()).length,
          1,
        );

        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();
        expect(
          await seeded.db.select(seeded.db.synchroMeetings).get(),
          isEmpty,
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(seeded.db.close);
      },
    );

    testWidgets(
      'Form Validation: Create Task menampilkan error jelas saat judul kosong lalu sukses saat diisi',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final seeded = await seedUsabilityWorkspace();
        final prefs = InMemoryPreferencesGateway();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(seeded.db),
              preferencesGatewayProvider.overrideWithValue(prefs),
            ],
            child: const NotifyApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Buat Baru'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create Task').last);
        await tester.pumpAndSettle();

        // Klik Save saat judul masih kosong -> modal tetap terbuka dan error muncul
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Judul tugas wajib diisi.'), findsOneWidget);
        expect(find.text('Create Task'), findsWidgets);

        // Isi judul valid -> simpan berhasil
        await tester.enterText(
          find.widgetWithText(TextField, 'Judul tugas (mis. ABC Dashboard)'),
          'Uji Validasi Tugas',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        final saved = await seeded.db.select(seeded.db.synchroTasks).get();
        expect(saved.any((t) => t.title == 'Uji Validasi Tugas'), isTrue);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(seeded.db.close);
      },
    );

    testWidgets(
      'Empty Search Recovery, Filter Priority/Today, & Drawer Favourite -> Projects Board',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final seeded = await seedUsabilityWorkspace();
        final prefs = InMemoryPreferencesGateway();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(seeded.db),
              preferencesGatewayProvider.overrideWithValue(prefs),
            ],
            child: const NotifyApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Projects').last);
        await tester.pumpAndSettle();

        // 1. Cari kata kunci tak cocok -> tampil banner empty-search + tombol Reset Filter
        await tester.enterText(
          find.widgetWithText(TextField, 'Search projects...'),
          'KataKunciTidakAda',
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Tidak ada tugas yang cocok dengan pencarian atau filter.'),
          findsOneWidget,
        );
        expect(find.text('Reset Filter'), findsOneWidget);

        // Klik Reset Filter -> tugas kembali tampil
        await tester.tap(find.text('Reset Filter'));
        await tester.pumpAndSettle();
        expect(find.text('Wireframe Beranda'), findsOneWidget);
        expect(find.text('Audit Kontras Warna'), findsOneWidget);

        // 2. Uji Date Scope "Today" -> hanya tugas hari ini tampil
        await tester.tap(find.byTooltip('Rentang tanggal'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Today'));
        await tester.pumpAndSettle();
        expect(find.text('Wireframe Beranda'), findsOneWidget);
        expect(find.text('Audit Kontras Warna'), findsNothing);

        // 3. Buka Drawer -> ketuk proyek Favourite -> pindah otomatis ke board proyek tersebut
        await tester.tap(find.byTooltip('Open navigation menu'));
        await tester.pumpAndSettle();
        expect(find.text('Favourite'), findsOneWidget);
        await tester.tap(find.text('Favorit Mobile App'));
        await tester.pumpAndSettle();
        expect(find.text('Navigasi Tab Mobile'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(seeded.db.close);
      },
    );

    testWidgets(
      'Dark Mode + Large Text (1.3x) + Accessibility Semantics Guideline pada mobile (390x844)',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final seeded = await seedUsabilityWorkspace();
        final prefs = InMemoryPreferencesGateway();
        await prefs.setString('notify_theme_mode', 'dark');

        final semanticsHandle = tester.ensureSemantics();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(seeded.db),
              preferencesGatewayProvider.overrideWithValue(prefs),
            ],
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                textScaler: TextScaler.linear(1.3),
              ),
              child: const NotifyApp(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        // Verifikasi Home Dashboard bebas overflow, memiliki Pull-to-Refresh, & memenuhi labeledTapTargetGuideline
        expect(find.text('Kegiatan Hari Ini'), findsOneWidget);
        expect(find.byType(RefreshIndicator), findsOneWidget);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Pindah ke tab My Task di Dark Mode + Large Text 1.3x
        await tester.tap(find.text('My Task').last);
        await tester.pumpAndSettle();
        expect(find.text('Task Calendar'), findsOneWidget);
        expect(find.byType(RefreshIndicator), findsOneWidget);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Pindah ke tab Projects Board -> Spreadsheet, Timeline, Kanban
        await tester.tap(find.text('Projects').last);
        await tester.pumpAndSettle();
        expect(find.text('Wireframe Beranda'), findsOneWidget);
        expect(find.byType(RefreshIndicator), findsOneWidget);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        await tester.tap(find.text('Timeline'));
        await tester.pumpAndSettle();
        expect(find.text('Usability Debrief'), findsOneWidget);

        await tester.ensureVisible(find.text('Kanban'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kanban'));
        await tester.pumpAndSettle();
        expect(find.text('Wireframe Beranda'), findsOneWidget);

        // Buka Inbox dari header
        await tester.tap(find.byTooltip('Inbox aktivitas'));
        await tester.pumpAndSettle();
        expect(find.text('All Inbox'), findsOneWidget);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        await tester.tap(find.byTooltip('Tutup'));
        await tester.pumpAndSettle();

        // Pindah ke tab Settings di Dark Mode + Large Text 1.3x
        await tester.tap(find.text('Settings').last);
        await tester.pumpAndSettle();
        expect(find.text('Setelan'), findsOneWidget);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        semanticsHandle.dispose();
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(seeded.db.close);
      },
    );
  });
}
