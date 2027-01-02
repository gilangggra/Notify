import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/connectivity_sync_service.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_task_detail_modal.dart';

void main() {
  testWidgets(
    'Mobile-first Project Detail Sheet renders cleanly on 390x844, shows linked tasks, saves description, toggles favorite, and posts @mention comments',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final synchroRepo = SynchroRepository(db: db);

      final ws = await wsRepo.createWorkspace(
        ownerId: WorkspaceRepository.localGuestOwnerId,
        name: 'Workspace Mobile',
      );
      final project = await synchroRepo.createProject(
        workspaceId: ws.id,
        title: 'Notify Mobile v2',
        description: 'Perombakan UX mobile-first',
        status: SynchroTaskStatus.inProgress,
        priority: SynchroPriority.urgent,
        tags: const ['Mobile App'],
        assignees: const ['Gilang'],
        dueDate: DateTime(2027, 2, 10),
        actorName: 'Gilang',
      );
      final linkedTask = await synchroRepo.createTask(
        workspaceId: ws.id,
        projectId: project.id,
        title: 'Rapikan Detail Proyek',
        description: 'Pastikan nyaman di layar 390px',
        dueDate: DateTime(2027, 2, 5),
        actorName: 'Gilang',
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
          child: MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: ThemeMode.dark,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showSynchroProjectDetailModal(
                      context: ctx,
                      project: project,
                    ),
                    child: const Text('Buka Proyek'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka Proyek'));
      await tester.pumpAndSettle();

      // Verifikasi elemen utama mobile-first sheet (tanpa overflow & tanpa slider manual)
      expect(find.text('Notify Mobile v2'), findsOneWidget);
      expect(find.text('Progres Proyek'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('0 dari 1 tugas selesai • otomatis'), findsOneWidget);
      expect(find.text('Tugas di Proyek (1)'), findsOneWidget);
      expect(find.text('Rapikan Detail Proyek'), findsOneWidget);

      // Tandai tugas proyek selesai -> progres proyek otomatis menjadi 100%
      await synchroRepo.updateTask(
        id: linkedTask.id,
        status: SynchroTaskStatus.done,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('1 dari 1 tugas selesai • otomatis'), findsOneWidget);

      // Toggle Favorit
      await tester.tap(find.byTooltip('Favoritkan'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hapus dari favorit'), findsOneWidget);

      // Edit deskripsi dan simpan
      await tester.enterText(
        find.widgetWithText(TextField, 'Perombakan UX mobile-first'),
        'UX mobile-first siap rilis',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      // Pindah ke tab Komentar dan kirim komentar @mention
      await tester.tap(find.text('Komentar'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Add a comment... (ketik @mention)'),
        'Mantap @gilang progresnya!',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim'));
      await tester.pumpAndSettle();
      expect(find.text('Mantap @gilang progresnya!'), findsOneWidget);

      // Tutup sheet & verifikasi persistensi ke Drift
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      final savedProjects = await db.select(db.synchroProjects).get();
      expect(savedProjects.single.isFavorite, isTrue);
      expect(savedProjects.single.description, 'UX mobile-first siap rilis');
      expect(savedProjects.single.progress, 100);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    },
  );
}
