import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_inbox_screen.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

void main() {
  testWidgets(
      'SynchroInboxScreen mobile (390x844): search, filter, bookmark, mark read & open task detail + inline subtask composer',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase(NativeDatabase.memory());
    final prefs = InMemoryPreferencesGateway();
    final wsRepo = WorkspaceRepository(db: db, sync: SyncService(db: db));
    final synchroRepo = SynchroRepository(db: db);

    final ws = await wsRepo.createWorkspace(
      ownerId: WorkspaceRepository.localGuestOwnerId,
      name: 'Synchro',
    );
    final task = await synchroRepo.createTask(
      workspaceId: ws.id,
      title: 'ABC Dashboard',
      description: 'Create wireframe for Dashboard page',
      priority: SynchroPriority.urgent,
      status: SynchroTaskStatus.inProgress,
      actorName: 'Nando Endae',
    );
    await synchroRepo.addComment(
      workspaceId: ws.id,
      targetType: 'task',
      targetId: task.id,
      targetTitle: task.title,
      authorName: 'Joe Doe',
      authorEmail: 'joe@notify.app',
      content: 'Cek wireframe @sarah',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          preferencesGatewayProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: SynchroInboxScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('Inbox'), findsOneWidget);
    expect(find.text('All Inbox'), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // 2 unread activities

    // Bookmark item pertama lalu uji filter Bookmark
    await tester.tap(find.byTooltip('Bookmark').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filter Bookmark'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Hapus bookmark'), findsOneWidget);

    // Kembali ke filter Semua & uji Search Inbox
    await tester.tap(find.text('Semua'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Search Inbox...'),
      'Joe Doe',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('mentioned in comment on'), findsOneWidget);
    expect(find.textContaining('Nando Endae'), findsNothing);

    // Ketuk item untuk menandai dibaca dan langsung membuka Detail Task
    await tester.tap(find.textContaining('mentioned in comment on'));
    await tester.pumpAndSettle();
    expect(find.text('ABC Dashboard'), findsWidgets);
    expect(find.byTooltip('Menu Tugas'), findsOneWidget);

    // Uji Inline Subtask Composer (+ New subtask -> ketik judul & deskripsi -> Simpan)
    await tester.drag(find.byType(ListView).first, const Offset(0, -320));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('New subtask').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('New subtask').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'New subtask'),
      'Prepare Feedback for Homepage',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Description'),
      'Discuss Homepage v2',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Prepare Feedback for Homepage'), findsOneWidget);
    expect(find.textContaining('Discuss Homepage v2'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(db.close);
  });

  testWidgets(
      'SynchroInboxScreen wide (1024x768): renders split-view All Inbox + embedded Detail Task',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase(NativeDatabase.memory());
    final prefs = InMemoryPreferencesGateway();
    final wsRepo = WorkspaceRepository(db: db, sync: SyncService(db: db));
    final synchroRepo = SynchroRepository(db: db);

    final ws = await wsRepo.createWorkspace(
      ownerId: WorkspaceRepository.localGuestOwnerId,
      name: 'Synchro',
    );
    await synchroRepo.createTask(
      workspaceId: ws.id,
      title: 'ABC Dashboard',
      description: 'Create wireframe for Dashboard page',
      priority: SynchroPriority.urgent,
      actorName: 'Nando Endae',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          preferencesGatewayProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: SynchroInboxScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    // Kedua panel tampil bersamaan dalam split-view
    expect(find.text('All Inbox'), findsOneWidget);
    expect(find.text('ABC Dashboard'), findsOneWidget);
    expect(find.text('Subtasks'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(db.close);
  });
}
