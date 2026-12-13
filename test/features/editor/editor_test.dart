import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/editor/application/editor_service.dart';
import 'package:notify/features/editor/data/editor_repository.dart';
import 'package:notify/features/editor/presentation/widgets/page_editor_view.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

void main() {
  group('EditorService & Repository', () {
    late AppDatabase db;
    late WorkspaceRepository workspaceRepo;
    late EditorRepository editorRepo;
    late EditorService editorService;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      workspaceRepo = WorkspaceRepository(db: db, sync: sync);
      editorRepo = EditorRepository(db: db, sync: sync);
      editorService = EditorService(editorRepo);
    });

    tearDown(() async {
      await db.close();
    });

    test('creates blank EditorState for empty JSON and saves edited document',
        () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Catatan Baru',
      );

      final editorState = editorService.createEditorState(page.contentJson);
      expect(editorState.document.root.children, isNotEmpty);

      final firstNode = editorState.document.root.children.first;
      final tx = editorState.transaction
        ..insertText(firstNode, 0, 'Halo AppFlowy');
      await editorState.apply(tx);

      final synced = await editorService.saveContent(
        pageId: page.id,
        editorState: editorState,
      );
      expect(synced, isFalse);

      final pages = await workspaceRepo.watchPages(ws.id).first;
      expect(pages.first.contentJson, contains('Halo AppFlowy'));

      final reloaded = editorService.createEditorState(pages.first.contentJson);
      expect(
        reloaded.document.root.children.first.delta?.toPlainText(),
        'Halo AppFlowy',
      );
      editorState.dispose();
      reloaded.dispose();
    });
  });

  group('PageEditorView UI', () {
    testWidgets('renders AppFlowyEditor and sync status chip',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final workspaceRepo = WorkspaceRepository(
        db: db,
        sync: SyncService(db: db),
      );
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Halaman Editor',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: PageEditorView(page: page),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Halaman Editor'), findsOneWidget);
      expect(find.byType(AppFlowyEditor), findsOneWidget);
      expect(find.text('Lokal'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
