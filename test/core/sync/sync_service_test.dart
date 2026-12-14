import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/domain/auth_model.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/editor/data/editor_repository.dart';
import 'package:notify/features/editor/domain/editor_models.dart';
import 'package:notify/features/editor/presentation/controllers/editor_controller.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Gateway palsu yang meniru aturan foreign key di server.
class FakeGateway implements RemoteGateway {
  FakeGateway({this.userId = 'user-1', this.userEmail = 'user1@example.com'});

  @override
  String? userId;

  @override
  String? userEmail;

  int fetchWorkspacesCalls = 0;

  bool failPageUpsert = false;
  bool failWorkspaceUpsert = false;
  bool failDelete = false;

  final workspaces = <String, Map<String, dynamic>>{};
  final workspaceMembers = <String, Map<String, dynamic>>{};
  final pages = <String, Map<String, dynamic>>{};
  final pageComments = <String, Map<String, dynamic>>{};
  final pageVersions = <String, Map<String, dynamic>>{};
  final databases = <String, Map<String, dynamic>>{};
  final databaseFields = <String, Map<String, dynamic>>{};
  final databaseRows = <String, Map<String, dynamic>>{};
  final calls = <String>[];

  @override
  Future<Map<String, dynamic>?> fetchSharedPage(String token) async {
    for (final p in pages.values) {
      if (p['share_token'] == token &&
          p['is_public'] == true &&
          p['is_archived'] != true) {
        return p;
      }
    }
    return null;
  }

  @override
  Future<void> upsertWorkspace(Map<String, dynamic> row) async {
    if (failWorkspaceUpsert) throw Exception('network down');
    calls.add('ws:${row['id']}');
    workspaces[row['id'] as String] = row;
  }

  @override
  Future<void> upsertWorkspaceMember(Map<String, dynamic> row) async {
    if (!workspaces.containsKey(row['workspace_id'])) {
      throw Exception('FK violation: workspace belum ada');
    }
    calls.add('member:${row['id']}');
    workspaceMembers[row['id'] as String] = row;
  }

  @override
  Future<void> deleteWorkspaceMember(String id) async {
    workspaceMembers.remove(id);
  }

  @override
  Future<void> upsertPage(Map<String, dynamic> row) async {
    if (failPageUpsert) throw Exception('network down');
    if (!workspaces.containsKey(row['workspace_id'])) {
      throw Exception('FK violation: workspace belum ada');
    }
    final parentId = row['parent_id'];
    if (parentId != null && !pages.containsKey(parentId)) {
      throw Exception('FK violation: parent belum ada');
    }
    calls.add('page:${row['id']}');
    pages[row['id'] as String] = row;
  }

  @override
  Future<void> deletePage(String id) async {
    if (failDelete) throw Exception('network down');
    pages.remove(id);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchWorkspaces(String ownerId) async {
    fetchWorkspacesCalls++;
    final normalizedEmail = userEmail?.trim().toLowerCase();
    final joinedWsIds = workspaceMembers.values
        .where(
          (m) =>
              m['user_id'] == ownerId ||
              (normalizedEmail != null &&
                  normalizedEmail.isNotEmpty &&
                  (m['email'] as String).toLowerCase() == normalizedEmail),
        )
        .map((m) => m['workspace_id'] as String)
        .toSet();
    return workspaces.values
        .where(
          (w) => w['owner_id'] == ownerId || joinedWsIds.contains(w['id']),
        )
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> fetchWorkspaceMembers(
    String workspaceId,
  ) async =>
      workspaceMembers.values
          .where((m) => m['workspace_id'] == workspaceId)
          .toList();

  @override
  Future<List<Map<String, dynamic>>> fetchPages(String workspaceId) async =>
      pages.values.where((p) => p['workspace_id'] == workspaceId).toList();

  @override
  Future<void> upsertPageComment(Map<String, dynamic> row) async {
    if (!pages.containsKey(row['page_id'])) {
      throw Exception('FK violation: page belum ada');
    }
    calls.add('comment:${row['id']}');
    pageComments[row['id'] as String] = row;
  }

  @override
  Future<void> deletePageComment(String id) async {
    pageComments.remove(id);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPageComments(String pageId) async =>
      pageComments.values.where((c) => c['page_id'] == pageId).toList();

  @override
  Future<void> upsertPageVersion(Map<String, dynamic> row) async {
    if (!pages.containsKey(row['page_id'])) {
      throw Exception('FK violation: page belum ada');
    }
    calls.add('version:${row['id']}');
    pageVersions[row['id'] as String] = row;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPageVersions(String pageId) async =>
      pageVersions.values.where((v) => v['page_id'] == pageId).toList();

  @override
  Future<void> upsertDatabase(Map<String, dynamic> row) async {
    if (!workspaces.containsKey(row['workspace_id'])) {
      throw Exception('FK violation: workspace belum ada');
    }
    calls.add('db:${row['id']}');
    databases[row['id'] as String] = row;
  }

  @override
  Future<void> upsertDatabaseField(Map<String, dynamic> row) async {
    if (!databases.containsKey(row['database_id'])) {
      throw Exception('FK violation: database belum ada');
    }
    calls.add('field:${row['id']}');
    databaseFields[row['id'] as String] = row;
  }

  @override
  Future<void> upsertDatabaseRow(Map<String, dynamic> row) async {
    if (!databases.containsKey(row['database_id'])) {
      throw Exception('FK violation: database belum ada');
    }
    calls.add('row:${row['id']}');
    databaseRows[row['id'] as String] = row;
  }

  @override
  Future<void> deleteDatabase(String id) async {
    databases.remove(id);
  }

  @override
  Future<void> deleteDatabaseField(String id) async {
    databaseFields.remove(id);
  }

  @override
  Future<void> deleteDatabaseRow(String id) async {
    databaseRows.remove(id);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDatabases(String workspaceId) async =>
      databases.values.where((d) => d['workspace_id'] == workspaceId).toList();

  @override
  Future<List<Map<String, dynamic>>> fetchDatabaseFields(
    String databaseId,
  ) async =>
      databaseFields.values
          .where((f) => f['database_id'] == databaseId)
          .toList();

  @override
  Future<List<Map<String, dynamic>>> fetchDatabaseRows(
    String databaseId,
  ) async =>
      databaseRows.values
          .where((r) => r['database_id'] == databaseId)
          .toList();
}

void main() {
  late AppDatabase db;
  late FakeGateway gateway;
  late SyncService sync;
  late WorkspaceRepository workspaceRepo;
  late EditorRepository editorRepo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    gateway = FakeGateway();
    sync = SyncService(db: db, gateway: gateway);
    workspaceRepo = WorkspaceRepository(db: db, sync: sync);
    editorRepo = EditorRepository(db: db, sync: sync);
  });

  tearDown(() async {
    await db.close();
  });

  Future<Page> readPage(String id) {
    return (db.select(db.pages)..where((t) => t.id.equals(id))).getSingle();
  }

  group('SyncService push', () {
    test('mengirim workspace sebelum halaman dan induk sebelum anak', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final parent = await workspaceRepo.createPage(workspaceId: ws.id);
      final child = await workspaceRepo.createPage(
        workspaceId: ws.id,
        parentId: parent.id,
      );

      final allSynced = await sync.pushPending();

      expect(allSynced, isTrue);
      expect(gateway.calls.first, 'ws:${ws.id}');
      expect(
        gateway.calls.indexOf('page:${parent.id}'),
        lessThan(gateway.calls.indexOf('page:${child.id}')),
      );
      expect((await readPage(parent.id)).isSynced, isTrue);
      expect((await readPage(child.id)).isSynced, isTrue);
    });

    test('baris yang gagal tetap tertunda lalu terkirim pada retry', () async {
      gateway.failPageUpsert = true;
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(workspaceId: ws.id);

      expect(await sync.pushPending(), isFalse);
      expect((await readPage(page.id)).isSynced, isFalse);
      expect(gateway.pages, isEmpty);

      gateway.failPageUpsert = false;
      expect(await sync.pushPending(), isTrue);
      expect((await readPage(page.id)).isSynced, isTrue);
      expect(gateway.pages.containsKey(page.id), isTrue);
    });

    test('data mode lokal (guest) tidak dikirim ke cloud', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace(guestOwnerId);
      await workspaceRepo.createPage(workspaceId: ws.id);

      await sync.pushPending();

      expect(gateway.workspaces, isEmpty);
      expect(gateway.pages, isEmpty);
    });
  });

  group('EditorRepository save', () {
    test('menyimpan konten ke cloud dan melaporkan status sebenarnya', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(workspaceId: ws.id);

      final synced = await editorRepo.savePageContent(
        pageId: page.id,
        contentJson: '{"document":{"type":"page","children":[]}}',
      );

      expect(synced, isTrue);
      expect(gateway.pages[page.id]?['content'], isA<Map>());
    });

    test('tidak melaporkan Saved saat cloud gagal', () async {
      gateway.failPageUpsert = true;
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(workspaceId: ws.id);

      final synced = await editorRepo.savePageContent(
        pageId: page.id,
        contentJson: '{"document":{"type":"page","children":[]}}',
      );

      expect(synced, isFalse);
      final row = await readPage(page.id);
      expect(row.isSynced, isFalse);
      expect(row.contentJson, contains('document'));
    });
  });

  group('SyncService pull', () {
    test('tidak menimpa perubahan lokal yang belum terkirim', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Remote',
      );
      await sync.pushPending();

      gateway.failPageUpsert = true;
      await workspaceRepo.renamePage(pageId: page.id, title: 'Lokal Baru');
      await sync.pushPending();
      expect((await readPage(page.id)).isSynced, isFalse);

      await sync.pullFromRemote('user-1');

      expect((await readPage(page.id)).title, 'Lokal Baru');
    });
  });

  group('Hapus permanen', () {
    test('halaman tetap ada jika penghapusan cloud gagal', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(workspaceId: ws.id);
      await sync.pushPending();

      gateway.failDelete = true;
      await expectLater(
        workspaceRepo.deletePagePermanently(page.id),
        throwsException,
      );
      expect((await readPage(page.id)).id, page.id);

      gateway.failDelete = false;
      await workspaceRepo.deletePagePermanently(page.id);
      expect(gateway.pages.containsKey(page.id), isFalse);
      final rows = await db.select(db.pages).get();
      expect(rows.where((p) => p.id == page.id), isEmpty);
    });

    test('anak naik ke root saat induk dihapus', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final parent = await workspaceRepo.createPage(workspaceId: ws.id);
      final child = await workspaceRepo.createPage(
        workspaceId: ws.id,
        parentId: parent.id,
      );
      await sync.pushPending();

      await workspaceRepo.deletePagePermanently(parent.id);

      expect((await readPage(child.id)).parentId, isNull);
    });
  });

  group('Data mode lokal setelah login', () {
    test('workspace lokal diadopsi jika akun belum punya workspace', () async {
      final guestWs = await workspaceRepo.ensureDefaultWorkspace(guestOwnerId);
      final page = await workspaceRepo.createPage(
        workspaceId: guestWs.id,
        title: 'Catatan Tamu',
      );

      final ws = await workspaceRepo.prepareWorkspace('user-1');

      expect(ws.id, guestWs.id);
      expect(ws.ownerId, 'user-1');
      expect((await readPage(page.id)).workspaceId, guestWs.id);
      await sync.pushPending();
      expect(gateway.pages.containsKey(page.id), isTrue);
    });

    test('halaman lokal digabung ke workspace akun yang sudah ada', () async {
      final guestWs = await workspaceRepo.ensureDefaultWorkspace(guestOwnerId);
      final page = await workspaceRepo.createPage(
        workspaceId: guestWs.id,
        title: 'Catatan Tamu',
      );
      gateway.workspaces['ws-remote'] = {
        'id': 'ws-remote',
        'owner_id': 'user-1',
        'name': 'Workspace Cloud',
        'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
      };

      final ws = await workspaceRepo.prepareWorkspace('user-1');

      expect(ws.id, 'ws-remote');
      expect((await readPage(page.id)).workspaceId, 'ws-remote');
      final guestRows = await (db.select(db.workspaces)
            ..where((t) => t.ownerId.equals(guestOwnerId)))
          .get();
      expect(guestRows, isEmpty);
    });
  });

  group('EditorController flush', () {
    test('flush menyimpan edit terakhir tanpa menunggu debounce', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(workspaceId: ws.id);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          remoteGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(container.dispose);

      final editorState = EditorState.blank(withInitialText: true);
      final tx = editorState.transaction
        ..insertText(editorState.document.root.children.first, 0, 'Edit akhir');
      await editorState.apply(tx);

      final controller = container.read(editorControllerProvider.notifier);
      controller.scheduleAutoSave(pageId: page.id, editorState: editorState);
      expect(container.read(editorControllerProvider), EditorSyncStatus.saving);

      // Simulasi halaman ditutup: flush lalu dispose editor.
      final flushing = controller.flush();
      editorState.dispose();
      await flushing;

      expect((await readPage(page.id)).contentJson, contains('Edit akhir'));
      expect(container.read(editorControllerProvider), EditorSyncStatus.saved);
    });

    test('flush tanpa perubahan tertunda tidak melakukan apa pun', () async {
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      await container.read(editorControllerProvider.notifier).flush();

      expect(container.read(editorControllerProvider), EditorSyncStatus.saved);
    });
  });

  group('Database sync', () {
    test('push mengirim workspace -> database -> field -> row sesuai urutan FK',
        () async {
      final dbRepo = DatabaseRepository(db: db, sync: sync);
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final database = await dbRepo.createDatabase(
        workspaceId: ws.id,
        title: 'Project DB',
      );
      final field = await dbRepo.addField(
        databaseId: database.id,
        name: 'Catatan',
        type: DatabaseFieldType.text,
      );
      final row = await dbRepo.addRow(
        databaseId: database.id,
        cells: {field.id: 'Halo'},
      );

      final allSynced = await sync.pushPending();

      expect(allSynced, isTrue);
      expect(gateway.databases.containsKey(database.id), isTrue);
      expect(gateway.databaseFields.containsKey(field.id), isTrue);
      expect(gateway.databaseRows.containsKey(row.id), isTrue);
      expect(
        gateway.calls.indexOf('db:${database.id}'),
        lessThan(gateway.calls.indexOf('field:${field.id}')),
      );
      expect(
        gateway.calls.indexOf('db:${database.id}'),
        lessThan(gateway.calls.indexOf('row:${row.id}')),
      );
    });

    test('push mengirim workspace_members setelah workspace dibuat', () async {
      final ws = await workspaceRepo.createWorkspace(
        ownerId: 'user-1',
        ownerEmail: 'owner@example.com',
        name: 'Tim Produk',
      );
      final member = await workspaceRepo.inviteMember(
        workspaceId: ws.id,
        email: 'editor@example.com',
      );

      final allSynced = await sync.pushPending();

      expect(allSynced, isTrue);
      expect(gateway.workspaces.containsKey(ws.id), isTrue);
      expect(gateway.workspaceMembers.containsKey(member.id), isTrue);
      expect(
        gateway.calls.indexOf('ws:${ws.id}'),
        lessThan(gateway.calls.indexOf('member:${member.id}')),
      );
    });

    test('anggota undangan (userId null, cocok email) tetap bisa push edit',
        () async {
      // Simulasi workspace milik user-1, tetapi user-2 diundang via email saja.
      gateway.workspaces['ws-shared'] = {
        'id': 'ws-shared',
        'owner_id': 'user-1',
        'name': 'Shared',
        'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
      };
      await db.into(db.workspaces).insert(
            WorkspacesCompanion.insert(
              id: 'ws-shared',
              ownerId: 'user-1',
              name: 'Shared',
              createdAt: DateTime.utc(2026, 1, 1),
            ),
          );
      await db.into(db.workspaceMembers).insert(
            WorkspaceMembersCompanion.insert(
              id: 'm-2',
              workspaceId: 'ws-shared',
              email: 'invitee@example.com',
              createdAt: DateTime.utc(2026, 1, 1),
              // userId sengaja null (belum ditautkan ke auth.uid di lokal)
            ),
          );

      gateway.userId = 'user-2';
      gateway.userEmail = 'Invitee@Example.com';

      final page = await workspaceRepo.createPage(
        workspaceId: 'ws-shared',
        title: 'Catatan Bersama',
      );
      final allSynced = await sync.pushPending();

      expect(allSynced, isTrue);
      expect(gateway.pages.containsKey(page.id), isTrue);
      expect((await readPage(page.id)).isSynced, isTrue);
    });

    test('berpindah workspace tidak memicu pull ulang dari cloud', () async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          remoteGatewayProvider.overrideWithValue(gateway),
          currentUserProvider.overrideWithValue(
            const AppUser(id: 'user-1', email: 'user1@example.com'),
          ),
        ],
      );
      addTearDown(container.dispose);

      final first = await container.read(activeWorkspaceProvider.future);
      final callsAfterInit = gateway.fetchWorkspacesCalls;
      expect(callsAfterInit, 1);

      final second = await workspaceRepo.createWorkspace(
        ownerId: 'user-1',
        ownerEmail: 'user1@example.com',
        name: 'Workspace Dua',
      );
      container.read(selectedWorkspaceIdProvider.notifier).select(second.id);
      await container.read(activeWorkspaceProvider.future);

      expect(gateway.fetchWorkspacesCalls, callsAfterInit);
      expect(first.id, isNot(second.id));
    });

    test('push mengirim page_comments dan page_versions setelah pages',
        () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Dokumen',
      );
      final comment = await editorRepo.addComment(
        pageId: page.id,
        authorId: 'user-1',
        authorEmail: 'user1@example.com',
        content: 'Cek paragraf 1',
      );
      final version = await editorRepo.createVersionSnapshot(
        pageId: page.id,
        title: page.title,
        contentJson: page.contentJson,
        createdByEmail: 'user1@example.com',
      );

      final allSynced = await sync.pushPending();

      expect(allSynced, isTrue);
      expect(gateway.pageComments.containsKey(comment.id), isTrue);
      expect(gateway.pageVersions.containsKey(version.id), isTrue);
      expect(
        gateway.calls.indexOf('page:${page.id}'),
        lessThan(gateway.calls.indexOf('comment:${comment.id}')),
      );
      expect(
        gateway.calls.indexOf('page:${page.id}'),
        lessThan(gateway.calls.indexOf('version:${version.id}')),
      );
    });

    test('editor dapat menghapus halaman permanen dari cloud dan komentar/versi lokal ikut bersih',
        () async {
      final now = DateTime.now().toUtc().toIso8601String();
      gateway.workspaces['ws-team'] = {
        'id': 'ws-team',
        'owner_id': 'owner-1',
        'name': 'Team WS',
        'created_at': now,
      };
      gateway.workspaceMembers['mem-editor'] = {
        'id': 'mem-editor',
        'workspace_id': 'ws-team',
        'user_id': 'user-2',
        'email': 'editor@example.com',
        'role': 'editor',
        'created_at': now,
      };

      gateway.userId = 'user-2';
      gateway.userEmail = 'editor@example.com';
      await sync.pullFromRemote('user-2');

      final page = await workspaceRepo.createPage(
        workspaceId: 'ws-team',
        title: 'Halaman Tim',
      );
      await editorRepo.addComment(
        pageId: page.id,
        authorId: 'user-2',
        authorEmail: 'editor@example.com',
        content: 'Komentar sementara',
      );
      await editorRepo.createVersionSnapshot(
        pageId: page.id,
        title: page.title,
        contentJson: page.contentJson,
        createdByEmail: 'editor@example.com',
      );
      await sync.pushPending();
      expect(gateway.pages.containsKey(page.id), isTrue);

      await workspaceRepo.deletePagePermanently(page.id);

      expect(gateway.pages.containsKey(page.id), isFalse);
      expect(await db.select(db.pageComments).get(), isEmpty);
      expect(await db.select(db.pageVersions).get(), isEmpty);
    });

    test('pullFromRemote menghapus data synced yang sudah dihapus di cloud sambil menjaga data unsynced',
        () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final syncedPage = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Akan Dihapus Cloud',
      );
      await sync.pushPending();

      // Buat halaman lokal yang gagal terkirim (isSynced = false)
      gateway.failPageUpsert = true;
      final unsyncedPage = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Belum Terkirim',
      );
      await sync.pushPending();
      gateway.failPageUpsert = false;

      // Hapus syncedPage langsung di server saat device offline
      gateway.pages.remove(syncedPage.id);

      await sync.pullFromRemote('user-1');

      final remaining = await workspaceRepo.watchPages(ws.id).first;
      expect(remaining.map((p) => p.id), [unsyncedPage.id]);
    });

    test('adoptGuestData ikut memindahkan database tamu ke workspace akun yang sudah ada',
        () async {
      final guestWs = await workspaceRepo.ensureDefaultWorkspace(guestOwnerId);
      final dbRepo = DatabaseRepository(db: db, sync: sync);
      final guestDb = await dbRepo.createDatabase(
        workspaceId: guestWs.id,
        title: 'Tracker Offline',
      );

      final accountWs = await workspaceRepo.ensureDefaultWorkspace(
        'user-1',
        ownerEmail: 'user1@example.com',
      );

      await workspaceRepo.adoptGuestData(
        'user-1',
        ownerEmail: 'user1@example.com',
      );

      final dbs = await dbRepo.watchDatabases(accountWs.id).first;
      expect(dbs.map((d) => d.id), contains(guestDb.id));
    });
  });
}
