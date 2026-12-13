import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

/// Repositori local-first (Drift). Sinkronisasi cloud didelegasikan ke [SyncService].
class WorkspaceRepository {
  WorkspaceRepository({
    required this._db,
    required this._sync,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final SyncService _sync;
  final Uuid _uuid;

  static const String localGuestOwnerId = guestOwnerId;

  Stream<List<WorkspaceModel>> watchWorkspaces(String ownerId) {
    final query = _db.select(_db.workspaces)
      ..where((t) => t.ownerId.equals(ownerId))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);

    return query.watch().map(
          (rows) => rows.map(_mapWorkspace).toList(),
        );
  }

  /// Menyiapkan workspace aktif:
  /// 1. (login) tarik data cloud terlebih dahulu agar tidak membuat workspace ganda,
  /// 2. (login) pindahkan data mode lokal ke akun,
  /// 3. pastikan ada workspace default,
  /// 4. kirim perubahan tertunda di background.
  Future<WorkspaceModel> prepareWorkspace(String ownerId) async {
    if (ownerId != localGuestOwnerId) {
      if (_sync.isRemoteEnabled) {
        try {
          await _sync
              .pullFromRemote(ownerId)
              .timeout(const Duration(seconds: 8));
        } catch (error) {
          debugPrint('[WorkspaceRepository] Pull awal gagal/timeout: $error');
        }
      }
      await adoptGuestData(ownerId);
    }

    final workspace = await ensureDefaultWorkspace(ownerId);
    _pushInBackground();
    return workspace;
  }

  Future<WorkspaceModel> ensureDefaultWorkspace(String ownerId) async {
    final existing = await (_db.select(_db.workspaces)
          ..where((t) => t.ownerId.equals(ownerId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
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

    _pushInBackground();
    return WorkspaceModel(
      id: id,
      ownerId: ownerId,
      name: defaultName,
      createdAt: now,
    );
  }

  /// Memindahkan data yang dibuat saat mode lokal (tanpa login) ke akun [ownerId].
  ///
  /// Jika akun belum punya workspace, workspace lokal pertama diadopsi.
  /// Jika sudah punya, halaman lokal digabungkan ke workspace pertama akun.
  Future<void> adoptGuestData(String ownerId) async {
    if (ownerId == localGuestOwnerId) return;

    final guestWorkspaces = await (_db.select(_db.workspaces)
          ..where((t) => t.ownerId.equals(localGuestOwnerId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    if (guestWorkspaces.isEmpty) return;

    final target = await (_db.select(_db.workspaces)
          ..where((t) => t.ownerId.equals(ownerId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
          ..limit(1))
        .getSingleOrNull();

    await _db.transaction(() async {
      String? targetId = target?.id;

      for (final guest in guestWorkspaces) {
        if (targetId == null) {
          targetId = guest.id;
          await (_db.update(_db.workspaces)
                ..where((t) => t.id.equals(guest.id)))
              .write(
            WorkspacesCompanion(
              ownerId: Value(ownerId),
              isSynced: const Value(false),
            ),
          );
          await (_db.update(_db.pages)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(const PagesCompanion(isSynced: Value(false)));
        } else {
          await (_db.update(_db.pages)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(
            PagesCompanion(
              workspaceId: Value(targetId),
              isSynced: const Value(false),
            ),
          );
          await (_db.delete(_db.workspaces)
                ..where((t) => t.id.equals(guest.id)))
              .go();
        }
      }
    });
  }

  Stream<List<PageNode>> watchPages(
    String workspaceId, {
    bool archived = false,
  }) {
    final query = _db.select(_db.pages)
      ..where(
        (t) =>
            t.workspaceId.equals(workspaceId) & t.isArchived.equals(archived),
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

    _pushInBackground();
    return PageNode(
      id: id,
      workspaceId: workspaceId,
      parentId: parentId,
      title: cleanTitle,
      icon: icon,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> renamePage({
    required String pageId,
    required String title,
  }) async {
    final cleanTitle = title.trim().isEmpty ? 'Untitled' : title.trim();

    await (_db.update(_db.pages)..where((t) => t.id.equals(pageId))).write(
      PagesCompanion(
        title: Value(cleanTitle),
        updatedAt: Value(DateTime.now().toUtc()),
        isSynced: const Value(false),
      ),
    );
    _pushInBackground();
  }

  Future<void> setPageArchived({
    required String pageId,
    required bool isArchived,
  }) async {
    await (_db.update(_db.pages)..where((t) => t.id.equals(pageId))).write(
      PagesCompanion(
        isArchived: Value(isArchived),
        updatedAt: Value(DateTime.now().toUtc()),
        isSynced: const Value(false),
      ),
    );
    _pushInBackground();
  }

  /// Menghapus halaman secara permanen. Cloud dihapus lebih dulu; bila gagal,
  /// error dilempar dan halaman tetap ada di Trash (tidak "hidup kembali" saat pull).
  Future<void> deletePagePermanently(String pageId) async {
    await _sync.deletePageRemote(pageId);

    await _db.transaction(() async {
      // Anak dari halaman yang dihapus naik ke root (sama dengan ON DELETE SET NULL di server).
      await (_db.update(_db.pages)..where((t) => t.parentId.equals(pageId)))
          .write(
        const PagesCompanion(
          parentId: Value(null),
          isSynced: Value(false),
        ),
      );
      await (_db.delete(_db.pages)..where((t) => t.id.equals(pageId))).go();
    });
    _pushInBackground();
  }

  /// Sinkronisasi manual: kirim perubahan lokal, lalu tarik data cloud.
  Future<void> syncFromRemote(String ownerId) async {
    if (!_sync.isRemoteEnabled || ownerId == localGuestOwnerId) return;
    await _sync.pushPending();
    await _sync.pullFromRemote(ownerId);
  }

  void _pushInBackground() {
    unawaited(_sync.pushPending().catchError((Object _) => false));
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
  return WorkspaceRepository(
    db: ref.watch(appDatabaseProvider),
    sync: ref.watch(syncServiceProvider),
  );
});

final currentOwnerIdProvider = Provider<String>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.id ?? WorkspaceRepository.localGuestOwnerId;
});

final activeWorkspaceProvider = FutureProvider<WorkspaceModel>((ref) async {
  final repo = ref.watch(workspaceRepositoryProvider);
  final ownerId = ref.watch(currentOwnerIdProvider);
  return repo.prepareWorkspace(ownerId);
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
