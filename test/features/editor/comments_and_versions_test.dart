import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/editor/application/editor_service.dart';
import 'package:notify/features/editor/data/editor_repository.dart';
import 'package:notify/features/editor/presentation/controllers/editor_controller.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

void main() {
  group('Comments & Version History Service', () {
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

    test('adds, resolves, and deletes comments on a page', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Spec',
      );

      final comment = await editorService.addComment(
        pageId: page.id,
        authorEmail: 'gilang@example.com',
        content: 'Perlu tambahan detail',
      );
      expect(comment.isResolved, isFalse);

      await editorService.toggleCommentResolved(
        commentId: comment.id,
        isResolved: true,
      );
      var comments = await editorRepo.watchComments(page.id).first;
      expect(comments.length, 1);
      expect(comments.first.isResolved, isTrue);

      await editorService.deleteComment(comment.id);
      comments = await editorRepo.watchComments(page.id).first;
      expect(comments, isEmpty);
    });

    test('saves version snapshot and restores previous page content', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Draft v1',
      );

      final stateV1 = editorService.createEditorState(page.contentJson);
      final tx1 = stateV1.transaction
        ..insertText(stateV1.document.root.children.first, 0, 'Konten V1');
      await stateV1.apply(tx1);
      await editorService.saveContent(pageId: page.id, editorState: stateV1);

      final snapshot = await editorService.createVersionSnapshot(
        pageId: page.id,
        title: 'Draft v1',
        editorState: stateV1,
        createdByEmail: 'gilang@example.com',
      );

      final tx2 = stateV1.transaction
        ..insertText(stateV1.document.root.children.first, 9, ' + V2');
      await stateV1.apply(tx2);
      await editorService.saveContent(pageId: page.id, editorState: stateV1);

      var pages = await workspaceRepo.watchPages(ws.id).first;
      expect(pages.first.contentJson, contains('Konten V1 + V2'));

      await editorService.restoreVersion(snapshot);
      pages = await workspaceRepo.watchPages(ws.id).first;
      expect(pages.first.contentJson, isNot(contains('+ V2')));
      expect(pages.first.contentJson, contains('Konten V1'));

      stateV1.dispose();
    });

    test('restoreVersion membatalkan pending auto-save agar versi tidak tertimpa',
        () async {
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Draft',
      );

      final stateV1 = editorService.createEditorState(page.contentJson);
      final tx1 = stateV1.transaction
        ..insertText(stateV1.document.root.children.first, 0, 'Versi Aman');
      await stateV1.apply(tx1);
      final snapshot = await editorService.createVersionSnapshot(
        pageId: page.id,
        title: 'Draft',
        editorState: stateV1,
        createdByEmail: 'gilang@example.com',
      );

      final tx2 = stateV1.transaction
        ..insertText(stateV1.document.root.children.first, 10, ' Corrupted');
      await stateV1.apply(tx2);

      final controller = container.read(editorControllerProvider.notifier);
      controller.scheduleAutoSave(pageId: page.id, editorState: stateV1);
      expect(controller.hasPendingSaveFor(page.id), isTrue);

      await controller.restoreVersion(snapshot);
      expect(controller.hasPendingSaveFor(page.id), isFalse);

      // Tunggu melebihi debounce 600ms
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final pages = await workspaceRepo.watchPages(ws.id).first;
      expect(pages.first.contentJson, contains('Versi Aman'));
      expect(pages.first.contentJson, isNot(contains('Corrupted')));

      stateV1.dispose();
    });
  });

  group('Comments & Version History UI', () {
    testWidgets('posts a comment and saves/restores a version from editor',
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

      // Buat halaman pertama
      await tester.tap(find.text('Buat Halaman Pertama'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Buka sheet Komentar dan kirim komentar
      await tester.tap(find.byTooltip('Komentar'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Tulis komentar'),
        'Review catatan ini',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Kirim'));
      await tester.pumpAndSettle();

      expect(find.text('Review catatan ini'), findsOneWidget);

      // Tutup sheet komentar
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Buka sheet Riwayat Versi dan simpan snapshot
      await tester.tap(find.byTooltip('Riwayat versi'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simpan Versi'));
      await tester.pumpAndSettle();

      expect(find.text('Pulihkan'), findsOneWidget);

      await tester.tap(find.text('Pulihkan'));
      await tester.pumpAndSettle();

      final versions = await db.select(db.pageVersions).get();
      expect(versions.length, 1);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
