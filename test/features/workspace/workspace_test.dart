import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/workspace/application/workspace_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

void main() {
  group('WorkspaceService & Repository', () {
    late AppDatabase db;
    late WorkspaceRepository repository;
    late WorkspaceService service;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repository = WorkspaceRepository(db: db, sync: SyncService(db: db));
      service = WorkspaceService(repository);
    });

    tearDown(() async {
      await db.close();
    });

    test('creates default workspace, nested pages, and builds tree', () async {
      final ws = await repository.ensureDefaultWorkspace('user-1');
      expect(ws.name, 'My Workspace');

      final root = await service.createPage(
        workspaceId: ws.id,
        title: 'Roadmap',
      );
      final child = await service.createPage(
        workspaceId: ws.id,
        parentId: root.id,
        title: 'Fase 1',
      );

      final pages = await repository.watchPages(ws.id).first;
      expect(pages.length, 2);

      final tree = service.buildPageTree(pages);
      expect(tree.length, 1);
      expect(tree.first.page.id, root.id);
      expect(tree.first.children.length, 1);
      expect(tree.first.children.first.page.id, child.id);
    });

    test('renames, archives, restores, and deletes pages', () async {
      final ws = await repository.ensureDefaultWorkspace('user-1');
      final page = await service.createPage(
        workspaceId: ws.id,
        title: 'Draft',
      );

      await service.renamePage(pageId: page.id, title: 'Final Note');
      var active = await repository.watchPages(ws.id).first;
      expect(active.first.title, 'Final Note');

      await service.moveToTrash(page.id);
      active = await repository.watchPages(ws.id).first;
      var archived = await repository.watchPages(ws.id, archived: true).first;
      expect(active, isEmpty);
      expect(archived.length, 1);

      await service.restoreFromTrash(page.id);
      active = await repository.watchPages(ws.id).first;
      expect(active.length, 1);

      await service.deletePermanently(page.id);
      active = await repository.watchPages(ws.id).first;
      expect(active, isEmpty);
    });
  });

  group('WorkspaceHomeScreen UI', () {
    testWidgets('creates a page from empty state and shows it in drawer',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('Buat Halaman Pertama'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Untitled'), findsAtLeastNWidgets(1));

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();

      expect(find.text('My Workspace'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
