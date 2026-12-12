import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/database/app_database.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

/// Repositori local-first (Drift) dengan sinkronisasi opsional ke Supabase.
class WorkspaceRepository {
  WorkspaceRepository({
    required this._db,
    this._supabase,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final SupabaseClient? _supabase;
  final Uuid _uuid;

  static const String localGuestOwnerId = 'local-guest';

  Stream<List<WorkspaceModel>> watchWorkspaces(String ownerId) {
    final query = _db.select(_db.workspaces)
      ..where((t) => t.ownerId.equals(ownerId))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);

    return query.watch().map(
          (rows) => rows.map(_mapWorkspace).toList(),
        );
  }

  Future<WorkspaceModel> ensureDefaultWorkspace(String ownerId) async {
    final existing = await (_db.select(_db.workspaces)
          ..where((t) => t.ownerId.equals(ownerId))
          ..limit(1))
        .getSingleOrNull();

    if (existing != null) {
      return _mapWorkspace(existing);
    }

    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    const defaultName = 'My Workspace';

    await _db.into(_db.workspaces).insert(
          WorkspacesCompanion.insert(
            id: id,
            ownerId: ownerId,
            name: defaultName,
            createdAt: now,
          ),
        );

    final created = WorkspaceModel(
      id: id,
      ownerId: ownerId,
      name: defaultName,
      createdAt: now,
    );

    unawaited(_syncWorkspaceToRemote(created));
    return created;
  }

  Stream<List<PageNode>> watchPages(
    String workspaceId, {
    bool archived = false,
  }) {
    final query = _db.select(_db.pages)
      ..where(
        (t) =>
            t.workspaceId.equals(workspaceId) &
            t.isArchived.equals(archived),
      )
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);

    return query.watch().map((rows) => rows.map(_mapPage).toList());
  }

  Future<PageNode> createPage({
    required String workspaceId,
    String? parentId,
    String title = 'Untitled',
    String? icon,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final cleanTitle = title.trim().isEmpty ? 'Untitled' : title.trim();

    await _db.into(_db.pages).insert(
          PagesCompanion.insert(
            id: id,
            workspaceId: workspaceId,
            parentId: Value(parentId),
            title: Value(cleanTitle),
            icon: Value(icon),
            createdAt: now,
            updatedAt: now,
          ),
        );

    final created = PageNode(
      id: id,
      workspaceId: workspaceId,
      parentId: parentId,
      title: cleanTitle,
      icon: icon,
      createdAt: now,
      updatedAt: now,
    );

    unawaited(_syncPageUpsertToRemote(created));
    return created;
  }

  Future<void> renamePage({
    required String pageId,
    required String title,
  }) async {
    final now = DateTime.now().toUtc();
    final cleanTitle = title.trim().isEmpty ? 'Untitled' : title.trim();

    await (_db.update(_db.pages)..where((t) => t.id.equals(pageId))).write(
      PagesCompanion(
        title: Value(cleanTitle),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );

    final updated = await (_db.select(_db.pages)
          ..where((t) => t.id.equals(pageId)))
        .getSingleOrNull();
    if (updated != null) {
      unawaited(_syncPageUpsertToRemote(_mapPage(updated)));
    }
  }

  Future<void> setPageArchived({
    required String pageId,
    required bool isArchived,
  }) async {
    final now = DateTime.now().toUtc();

    await (_db.update(_db.pages)..where((t) => t.id.equals(pageId))).write(
      PagesCompanion(
        isArchived: Value(isArchived),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );

    final updated = await (_db.select(_db.pages)
          ..where((t) => t.id.equals(pageId)))
        .getSingleOrNull();
    if (updated != null) {
      unawaited(_syncPageUpsertToRemote(_mapPage(updated)));
    }
  }

  Future<void> deletePagePermanently(String pageId) async {
    await (_db.delete(_db.pages)..where((t) => t.id.equals(pageId))).go();

    final client = _supabase;
    if (client == null) return;
    try {
      await client.from('pages').delete().eq('id', pageId);
    } catch (error) {
      debugPrint('[WorkspaceRepository] Gagal hapus page di Supabase: $error');
    }
  }

  Future<void> syncFromRemote(String ownerId) async {
    final client = _supabase;
    if (client == null || ownerId == localGuestOwnerId) return;

    final remoteWorkspaces = await client
        .from('workspaces')
        .select()
        .eq('owner_id', ownerId);

    for (final row in remoteWorkspaces) {
      final wsId = row['id'] as String;
      await _db.into(_db.workspaces).insertOnConflictUpdate(
            WorkspacesCompanion.insert(
              id: wsId,
              ownerId: row['owner_id'] as String,
              name: row['name'] as String,
              createdAt: DateTime.parse(row['created_at'] as String),
              isSynced: const Value(true),
            ),
          );

      final remotePages = await client
          .from('pages')
          .select()
          .eq('workspace_id', wsId);

      for (final p in remotePages) {
        final content = p['content'];
        final contentJson =
            content is String ? content : jsonEncode(content ?? {});
        await _db.into(_db.pages).insertOnConflictUpdate(
              PagesCompanion.insert(
                id: p['id'] as String,
                workspaceId: p['workspace_id'] as String,
                parentId: Value(p['parent_id'] as String?),
                title: Value((p['title'] as String?) ?? 'Untitled'),
                icon: Value(p['icon'] as String?),
                contentJson: Value(contentJson),
                isArchived: Value((p['is_archived'] as bool?) ?? false),
                createdAt: DateTime.parse(p['created_at'] as String),
                updatedAt: DateTime.parse(p['updated_at'] as String),
                isSynced: const Value(true),
              ),
            );
      }
    }
  }

  Future<void> _syncWorkspaceToRemote(WorkspaceModel workspace) async {
    final client = _supabase;
    if (client == null || workspace.ownerId == localGuestOwnerId) return;

    try {
      await client.from('workspaces').upsert({
        'id': workspace.id,
        'owner_id': workspace.ownerId,
        'name': workspace.name,
        'created_at': workspace.createdAt.toIso8601String(),
      });
      await (_db.update(_db.workspaces)
            ..where((t) => t.id.equals(workspace.id)))
          .write(const WorkspacesCompanion(isSynced: Value(true)));
    } catch (error) {
      debugPrint(
        '[WorkspaceRepository] Gagal sync workspace ke Supabase: $error',
      );
    }
  }

  Future<void> _syncPageUpsertToRemote(PageNode page) async {
    final client = _supabase;
    if (client == null) return;

    try {
      final decodedContent = jsonDecode(page.contentJson);
      await client.from('pages').upsert({
        'id': page.id,
        'workspace_id': page.workspaceId,
        'parent_id': page.parentId,
        'title': page.title,
        'icon': page.icon,
        'content': decodedContent,
        'is_archived': page.isArchived,
        'created_at': page.createdAt.toIso8601String(),
        'updated_at': page.updatedAt.toIso8601String(),
      });
      await (_db.update(_db.pages)..where((t) => t.id.equals(page.id))).write(
        const PagesCompanion(isSynced: Value(true)),
      );
    } catch (error) {
      debugPrint('[WorkspaceRepository] Gagal sync page ke Supabase: $error');
    }
  }

  WorkspaceModel _mapWorkspace(Workspace row) {
    return WorkspaceModel(
      id: row.id,
      ownerId: row.ownerId,
      name: row.name,
      createdAt: row.createdAt,
      isSynced: row.isSynced,
    );
  }

  PageNode _mapPage(Page row) {
    return PageNode(
      id: row.id,
      workspaceId: row.workspaceId,
      parentId: row.parentId,
      title: row.title,
      icon: row.icon,
      contentJson: row.contentJson,
      isArchived: row.isArchived,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      isSynced: row.isSynced,
    );
  }
}

final workspaceRepositoryProvider = Provider<WorkspaceRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final supabase = SupabaseConfig.isConfigured ? Supabase.instance.client : null;
  return WorkspaceRepository(db: db, supabase: supabase);
});

final currentOwnerIdProvider = Provider<String>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.id ?? WorkspaceRepository.localGuestOwnerId;
});

final activeWorkspaceProvider = FutureProvider<WorkspaceModel>((ref) async {
  final repo = ref.watch(workspaceRepositoryProvider);
  final ownerId = ref.watch(currentOwnerIdProvider);
  return repo.ensureDefaultWorkspace(ownerId);
});

final activePagesProvider = StreamProvider<List<PageNode>>((ref) {
  final workspaceAsync = ref.watch(activeWorkspaceProvider);
  return workspaceAsync.when(
    data: (workspace) =>
        ref.watch(workspaceRepositoryProvider).watchPages(workspace.id),
    loading: () => const Stream.empty(),
    error: (_, _) => const Stream.empty(),
  );
});

final archivedPagesProvider = StreamProvider<List<PageNode>>((ref) {
  final workspaceAsync = ref.watch(activeWorkspaceProvider);
  return workspaceAsync.when(
    data: (workspace) => ref
        .watch(workspaceRepositoryProvider)
        .watchPages(workspace.id, archived: true),
    loading: () => const Stream.empty(),
    error: (_, _) => const Stream.empty(),
  );
});
