import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/presentation/screens/database_view_screen.dart';
import 'package:notify/features/editor/presentation/widgets/page_editor_view.dart';
import 'package:notify/features/workspace/application/workspace_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/main.dart';

void main() {
  group('Workspace RBAC & Multi-Workspace', () {
    late AppDatabase db;
    late WorkspaceRepository repo;
    late WorkspaceService service;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = WorkspaceRepository(db: db, sync: SyncService(db: db));
      service = WorkspaceService(repo);
    });

    tearDown(() async {
      await db.close();
    });

    test('WorkspaceRole permission flags work as expected', () {
      expect(WorkspaceRole.owner.canEdit, isTrue);
      expect(WorkspaceRole.owner.canManageMembers, isTrue);
      expect(WorkspaceRole.admin.canEdit, isTrue);
      expect(WorkspaceRole.admin.canManageMembers, isTrue);
      expect(WorkspaceRole.editor.canEdit, isTrue);
      expect(WorkspaceRole.editor.canManageMembers, isFalse);
      expect(WorkspaceRole.viewer.canEdit, isFalse);
      expect(WorkspaceRole.viewer.canManageMembers, isFalse);
    });

    test('creates multiple workspaces, invites, updates role, and resolves RBAC',
        () async {
      final ws1 = await service.createWorkspace(
        ownerId: 'user-1',
        ownerEmail: 'owner@example.com',
        name: 'Personal',
      );
      final ws2 = await service.createWorkspace(
        ownerId: 'user-1',
        ownerEmail: 'owner@example.com',
        name: 'Tim Engineering',
      );

      final visible = await repo
          .watchWorkspaces('user-1', email: 'owner@example.com')
          .first;
      expect(visible.map((w) => w.name), ['Personal', 'Tim Engineering']);

      final invited = await service.inviteMember(
        workspaceId: ws2.id,
        email: 'Rekan@Example.com',
        role: WorkspaceRole.viewer,
      );
      expect(invited.email, 'rekan@example.com');
      expect(invited.role, WorkspaceRole.viewer);

      var members = await repo.watchMembers(ws2.id).first;
      expect(
        repo.resolveUserRole(
          workspace: ws2,
          members: members,
          userId: 'user-2',
          email: 'rekan@example.com',
        ),
        WorkspaceRole.viewer,
      );

      await service.updateMemberRole(
        memberId: invited.id,
        role: WorkspaceRole.editor,
      );
      members = await repo.watchMembers(ws2.id).first;
      expect(
        repo.resolveUserRole(
          workspace: ws2,
          members: members,
          userId: 'user-2',
          email: 'rekan@example.com',
        ),
        WorkspaceRole.editor,
      );

      await service.removeMember(invited.id);
      members = await repo.watchMembers(ws2.id).first;
      expect(members.length, 1); // Hanya owner tersisa
      expect(ws1.id, isNot(ws2.id));
    });

    test('rejects invalid member email', () async {
      final ws = await service.createWorkspace(
        ownerId: 'user-1',
        name: 'Test',
      );

      expect(
        () => service.inviteMember(
          workspaceId: ws.id,
          email: 'bukan-email',
        ),
        throwsFormatException,
      );
    });
  });

  group('Multi-Workspace & Members UI', () {
    testWidgets('switches workspace via switcher and invites a member',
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

      // Buka drawer & buka Workspace Switcher
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('My Workspace'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pilih Workspace'), findsOneWidget);

      // Buat workspace kedua
      await tester.tap(find.text('Baru').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Nama workspace'),
        'Kantor',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Buat'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Kantor'),
        ),
        findsOneWidget,
      );

      // Buka sheet Anggota Workspace & undang member
      await tester.tap(find.byTooltip('Anggota workspace'));
      await tester.pumpAndSettle();

      expect(find.text('Anggota Kantor'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Undang via email'),
        'teman@notify.app',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Undang'));
      await tester.pumpAndSettle();

      expect(find.text('teman@notify.app'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets('viewer role enforces read-only in PageEditorView and DatabaseViewScreen',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final dbRepo = DatabaseRepository(db: db, sync: sync);

      final ws = await wsRepo.createWorkspace(
        ownerId: 'owner-1',
        name: 'Shared WS',
      );
      final page = await wsRepo.createPage(
        workspaceId: ws.id,
        title: 'Halaman Read Only',
      );
      final database = await dbRepo.createDatabase(
        workspaceId: ws.id,
        title: 'Tabel Read Only',
      );

      // 1. Cek PageEditorView dalam mode Viewer
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            activeWorkspaceRoleProvider.overrideWithValue(WorkspaceRole.viewer),
          ],
          child: MaterialApp(
            home: Scaffold(body: PageEditorView(page: page)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Read-only'), findsOneWidget);
      expect(find.byTooltip('Sisipkan database'), findsNothing);
      final editor = tester.widget<AppFlowyEditor>(find.byType(AppFlowyEditor));
      expect(editor.editable, isFalse);

      // 2. Cek DatabaseViewScreen dalam mode Viewer
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            activeWorkspaceRoleProvider.overrideWithValue(WorkspaceRole.viewer),
          ],
          child: MaterialApp(
            home: Scaffold(body: DatabaseViewScreen(database: database)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Read-only'), findsOneWidget);
      expect(find.text('Kolom'), findsNothing);
      expect(find.text('Tambah Baris'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets('viewer role hides Buat Halaman Pertama on empty workspace',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            activeWorkspaceRoleProvider.overrideWithValue(WorkspaceRole.viewer),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.text('Belum ada halaman yang tersedia di workspace ini.'),
        findsOneWidget,
      );
      expect(find.text('Buat Halaman Pertama'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
