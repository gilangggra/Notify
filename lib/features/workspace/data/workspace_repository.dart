import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_cloud_sync.dart';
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

  Stream<List<WorkspaceModel>> watchWorkspaces(
    String userId, {
    String? email,
  }) {
    final normalizedEmail = email?.trim().toLowerCase();

    Future<List<WorkspaceModel>> loadVisible() async {
      final allWorkspaces = await _db.select(_db.workspaces).get();
      final members = await _db.select(_db.workspaceMembers).get();
      final joinedIds = <String>{};
      for (final m in members) {
        final matchId = m.userId == userId;
        final matchEmail = normalizedEmail != null &&
            normalizedEmail.isNotEmpty &&
            m.email.toLowerCase() == normalizedEmail;
        if (matchId || matchEmail) {
          joinedIds.add(m.workspaceId);
        }
      }

      final visible = allWorkspaces
          .where((w) => w.ownerId == userId || joinedIds.contains(w.id))
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      return visible.map(_mapWorkspace).toList();
    }

    late final StreamController<List<WorkspaceModel>> controller;
    StreamSubscription<List<Workspace>>? wsSub;
    StreamSubscription<List<WorkspaceMember>>? memberSub;

    void emitLatest() {
      unawaited(
        loadVisible().then((list) {
          if (!controller.isClosed) controller.add(list);
        }).catchError((Object err, StackTrace st) {
          if (!controller.isClosed) controller.addError(err, st);
        }),
      );
    }

    controller = StreamController<List<WorkspaceModel>>.broadcast(
      onListen: () {
        wsSub = _db.select(_db.workspaces).watch().listen((_) => emitLatest());
        memberSub =
            _db.select(_db.workspaceMembers).watch().listen((_) => emitLatest());
      },
      onCancel: () {
        unawaited(wsSub?.cancel());
        unawaited(memberSub?.cancel());
      },
    );

    return controller.stream;
  }

  /// Menyiapkan workspace aktif:
  /// 1. (login) tarik data cloud terlebih dahulu agar tidak membuat workspace ganda,
  /// 2. (login) pindahkan data mode lokal ke akun,
  /// 3. pastikan ada workspace default,
  /// 4. kirim perubahan tertunda di background.
  Future<WorkspaceModel> prepareWorkspace(
    String ownerId, {
    String? ownerEmail,
  }) async {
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
      await adoptGuestData(ownerId, ownerEmail: ownerEmail);
    }

    final workspace = await ensureDefaultWorkspace(
      ownerId,
      ownerEmail: ownerEmail,
    );
    _pushInBackground();
    return workspace;
  }

  Future<WorkspaceModel> ensureDefaultWorkspace(
    String ownerId, {
    String? ownerEmail,
  }) async {
    final existing = await (_db.select(_db.workspaces)
          ..where((t) => t.ownerId.equals(ownerId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
          ..limit(1))
        .getSingleOrNull();

    if (existing != null) {
      return _mapWorkspace(existing);
    }

    return createWorkspace(
      ownerId: ownerId,
      ownerEmail: ownerEmail,
      name: 'My Workspace',
    );
  }

  Future<WorkspaceModel> createWorkspace({
    required String ownerId,
    String? ownerEmail,
    required String name,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final cleanName = name.trim().isEmpty ? 'Untitled Workspace' : name.trim();
    final cleanEmail = ownerEmail?.trim().toLowerCase() ?? '';

    await _db.transaction(() async {
      await _db.into(_db.workspaces).insert(
            WorkspacesCompanion.insert(
              id: id,
              ownerId: ownerId,
              name: cleanName,
              createdAt: now,
            ),
          );

      await _db.into(_db.workspaceMembers).insert(
            WorkspaceMembersCompanion.insert(
              id: _uuid.v4(),
              workspaceId: id,
              userId: Value(ownerId == localGuestOwnerId ? null : ownerId),
              email: cleanEmail.isEmpty ? 'local@notify' : cleanEmail,
              role: Value(WorkspaceRole.owner.value),
              createdAt: now,
            ),
          );
    });

    _pushInBackground();
    return WorkspaceModel(
      id: id,
      ownerId: ownerId,
      name: cleanName,
      createdAt: now,
    );
  }

  Future<void> renameWorkspace({
    required String workspaceId,
    required String name,
  }) async {
    final cleanName = name.trim().isEmpty ? 'Untitled Workspace' : name.trim();
    await (_db.update(_db.workspaces)..where((t) => t.id.equals(workspaceId)))
        .write(
      WorkspacesCompanion(
        name: Value(cleanName),
        isSynced: const Value(false),
      ),
    );
    _pushInBackground();
  }

  Stream<List<WorkspaceMemberModel>> watchMembers(String workspaceId) {
    final query = _db.select(_db.workspaceMembers)
      ..where((t) => t.workspaceId.equals(workspaceId))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);

    return query.watch().map((rows) => rows.map(_mapMember).toList());
  }

  Future<WorkspaceMemberModel> inviteMember({
    required String workspaceId,
    required String email,
    WorkspaceRole role = WorkspaceRole.editor,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final now = DateTime.now().toUtc();
    final existing = await (_db.select(_db.workspaceMembers)
          ..where(
            (t) =>
                t.workspaceId.equals(workspaceId) & t.email.equals(cleanEmail),
          ))
        .getSingleOrNull();

    if (existing != null) {
      await (_db.update(_db.workspaceMembers)
            ..where((t) => t.id.equals(existing.id)))
          .write(
        WorkspaceMembersCompanion(
          role: Value(role.value),
          isSynced: const Value(false),
        ),
      );
      _pushInBackground();
      return WorkspaceMemberModel(
        id: existing.id,
        workspaceId: existing.workspaceId,
        userId: existing.userId,
        email: existing.email,
        role: role,
        createdAt: existing.createdAt,
        isSynced: false,
      );
    }

    final id = _uuid.v4();
    await _db.into(_db.workspaceMembers).insert(
          WorkspaceMembersCompanion.insert(
            id: id,
            workspaceId: workspaceId,
            email: cleanEmail,
            role: Value(role.value),
            createdAt: now,
          ),
        );

    _pushInBackground();
    return WorkspaceMemberModel(
      id: id,
      workspaceId: workspaceId,
      email: cleanEmail,
      role: role,
      createdAt: now,
    );
  }

  Future<void> updateMemberRole({
    required String memberId,
    required WorkspaceRole role,
  }) async {
    await (_db.update(_db.workspaceMembers)
          ..where((t) => t.id.equals(memberId)))
        .write(
      WorkspaceMembersCompanion(
        role: Value(role.value),
        isSynced: const Value(false),
      ),
    );
    _pushInBackground();
  }

  Future<void> removeMember(String memberId) async {
    await _sync.deleteWorkspaceMemberRemote(memberId);
    await (_db.delete(_db.workspaceMembers)
          ..where((t) => t.id.equals(memberId)))
        .go();
  }

  WorkspaceRole resolveUserRole({
    required WorkspaceModel workspace,
    required List<WorkspaceMemberModel> members,
    required String userId,
    String? email,
  }) {
    if (workspace.ownerId == userId) return WorkspaceRole.owner;
    final normalizedEmail = email?.trim().toLowerCase();
    for (final m in members) {
      if (m.userId == userId ||
          (normalizedEmail != null &&
              normalizedEmail.isNotEmpty &&
              m.email.toLowerCase() == normalizedEmail)) {
        return m.role;
      }
    }
    return WorkspaceRole.viewer;
  }

  /// Memindahkan data yang dibuat saat mode lokal (tanpa login) ke akun [ownerId].
  Future<void> adoptGuestData(
    String ownerId, {
    String? ownerEmail,
  }) async {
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

    final cleanEmail = ownerEmail?.trim().toLowerCase() ?? '';

    String? adoptedWorkspaceId;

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
          await (_db.update(_db.workspaceMembers)
                ..where(
                  (t) =>
                      t.workspaceId.equals(guest.id) &
                      t.role.equals(WorkspaceRole.owner.value),
                ))
              .write(
            WorkspaceMembersCompanion(
              userId: Value(ownerId),
              email: cleanEmail.isNotEmpty
                  ? Value(cleanEmail)
                  : const Value.absent(),
              isSynced: const Value(false),
            ),
          );
          await (_db.update(_db.pages)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(const PagesCompanion(isSynced: Value(false)));
          await (_db.update(_db.databases)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(const DatabasesCompanion(isSynced: Value(false)));
        } else {
          await (_db.update(_db.pages)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(
            PagesCompanion(
              workspaceId: Value(targetId),
              isSynced: const Value(false),
            ),
          );
          await (_db.update(_db.databases)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(
            DatabasesCompanion(
              workspaceId: Value(targetId),
              isSynced: const Value(false),
            ),
          );
          await (_db.update(_db.synchroProjects)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(SynchroProjectsCompanion(workspaceId: Value(targetId)));
          await (_db.update(_db.synchroTasks)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(SynchroTasksCompanion(workspaceId: Value(targetId)));
          await (_db.update(_db.synchroMeetings)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(SynchroMeetingsCompanion(workspaceId: Value(targetId)));
          await (_db.update(_db.synchroTaskComments)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(
            SynchroTaskCommentsCompanion(workspaceId: Value(targetId)),
          );
          await (_db.update(_db.synchroActivityLogs)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(
            SynchroActivityLogsCompanion(workspaceId: Value(targetId)),
          );
          await (_db.update(_db.synchroSubtasks)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(SynchroSubtasksCompanion(workspaceId: Value(targetId)));
          await (_db.update(_db.synchroAttachments)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .write(SynchroAttachmentsCompanion(workspaceId: Value(targetId)));
          await (_db.delete(_db.workspaceMembers)
                ..where((t) => t.workspaceId.equals(guest.id)))
              .go();
          await (_db.delete(_db.workspaces)
                ..where((t) => t.id.equals(guest.id)))
              .go();
        }
      }
      adoptedWorkspaceId = targetId;
    });

    if (adoptedWorkspaceId != null && _sync.isRemoteEnabled) {
      unawaited(
        SynchroCloudSync.pushAllForWorkspace(_db, adoptedWorkspaceId!),
      );
    }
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
    String contentJson = '{}',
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
            contentJson: Value(contentJson),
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
      contentJson: contentJson,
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

  Future<void> deletePagePermanently(String pageId) async {
    await _sync.deletePageRemote(pageId);

    await _db.transaction(() async {
      await (_db.update(_db.pages)..where((t) => t.parentId.equals(pageId)))
          .write(
        const PagesCompanion(
          parentId: Value(null),
          isSynced: Value(false),
        ),
      );
      await (_db.delete(_db.pageComments)
            ..where((t) => t.pageId.equals(pageId)))
          .go();
      await (_db.delete(_db.pageVersions)
            ..where((t) => t.pageId.equals(pageId)))
          .go();
      await (_db.delete(_db.pages)..where((t) => t.id.equals(pageId))).go();
    });
    _pushInBackground();
  }

  Future<PageNode> setPagePublicSharing({
    required String pageId,
    required bool isPublic,
  }) async {
    final existing = await (_db.select(_db.pages)
          ..where((t) => t.id.equals(pageId)))
        .getSingleOrNull();
    if (existing == null) {
      throw StateError('Halaman tidak ditemukan.');
    }

    final token = (existing.shareToken != null &&
            existing.shareToken!.trim().isNotEmpty)
        ? existing.shareToken!
        : (isPublic ? _uuid.v4() : null);
    final now = DateTime.now().toUtc();

    await (_db.update(_db.pages)..where((t) => t.id.equals(pageId))).write(
      PagesCompanion(
        isPublic: Value(isPublic),
        shareToken: Value(token),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );
    _pushInBackground();

    return _mapPage(existing).copyWith(
      isPublic: isPublic,
      shareToken: token,
      clearShareToken: token == null,
      updatedAt: now,
      isSynced: false,
    );
  }

  Future<PageNode?> fetchSharedPageByToken(String token) async {
    final cleanToken = token.trim();
    if (cleanToken.isEmpty) return null;

    final local = await (_db.select(_db.pages)
          ..where(
            (t) =>
                t.shareToken.equals(cleanToken) &
                t.isPublic.equals(true) &
                t.isArchived.equals(false),
          ))
        .getSingleOrNull();
    if (local != null) {
      return _mapPage(local);
    }

    final remote = await _sync.fetchSharedPageRaw(cleanToken);
    if (remote == null) return null;

    final rawContent = remote['content'];
    final contentJson = rawContent == null
        ? '{}'
        : (rawContent is String ? rawContent : jsonEncode(rawContent));

    return PageNode(
      id: remote['id'] as String,
      workspaceId: remote['workspace_id'] as String,
      parentId: remote['parent_id'] as String?,
      title: (remote['title'] as String?) ?? 'Untitled',
      icon: remote['icon'] as String?,
      contentJson: contentJson,
      isArchived: false,
      isPublic: (remote['is_public'] as bool?) ?? true,
      shareToken: (remote['share_token'] as String?) ?? cleanToken,
      createdAt: remote['created_at'] is String
          ? DateTime.parse(remote['created_at'] as String)
          : DateTime.now().toUtc(),
      updatedAt: DateTime.parse(remote['updated_at'] as String),
      isSynced: true,
    );
  }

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

  WorkspaceMemberModel _mapMember(WorkspaceMember row) {
    return WorkspaceMemberModel(
      id: row.id,
      workspaceId: row.workspaceId,
      userId: row.userId,
      email: row.email,
      role: WorkspaceRole.fromValue(row.role),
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
      isPublic: row.isPublic,
      shareToken: row.shareToken,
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

/// State ID workspace yang dipilih oleh user lewat Workspace Switcher.
class _SelectedWorkspaceIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? workspaceId) => state = workspaceId;
}

final selectedWorkspaceIdProvider =
    NotifierProvider<_SelectedWorkspaceIdNotifier, String?>(
  _SelectedWorkspaceIdNotifier.new,
);

/// Daftar semua workspace milik user atau yang diikuti sebagai member.
final userWorkspacesProvider = StreamProvider<List<WorkspaceModel>>((ref) {
  final repo = ref.watch(workspaceRepositoryProvider);
  final user = ref.watch(currentUserProvider);
  final ownerId = user?.id ?? WorkspaceRepository.localGuestOwnerId;
  return repo.watchWorkspaces(ownerId, email: user?.email);
});

/// Menjalankan persiapan awal (pull cloud + adopsi data tamu + default workspace)
/// sekali per sesi user, tanpa dijalankan ulang saat user berpindah workspace.
final preparedWorkspaceProvider = FutureProvider<WorkspaceModel>((ref) async {
  final repo = ref.watch(workspaceRepositoryProvider);
  final user = ref.watch(currentUserProvider);
  final ownerId = user?.id ?? WorkspaceRepository.localGuestOwnerId;
  return repo.prepareWorkspace(ownerId, ownerEmail: user?.email);
});

final activeWorkspaceProvider = FutureProvider<WorkspaceModel>((ref) async {
  final fallback = await ref.watch(preparedWorkspaceProvider.future);
  final selectedId = ref.watch(selectedWorkspaceIdProvider);
  if (selectedId == null) return fallback;

  final list = ref.watch(userWorkspacesProvider).value ?? const [];
  for (final ws in list) {
    if (ws.id == selectedId) return ws;
  }
  return fallback;
});

final activeWorkspaceMembersProvider =
    StreamProvider<List<WorkspaceMemberModel>>((ref) {
  final workspaceAsync = ref.watch(activeWorkspaceProvider);
  return workspaceAsync.when(
    data: (workspace) =>
        ref.watch(workspaceRepositoryProvider).watchMembers(workspace.id),
    loading: () => const Stream.empty(),
    error: (_, _) => const Stream.empty(),
  );
});

final activeWorkspaceRoleProvider = Provider<WorkspaceRole>((ref) {
  final workspace = ref.watch(activeWorkspaceProvider).value;
  if (workspace == null) return WorkspaceRole.viewer;
  final user = ref.watch(currentUserProvider);
  final ownerId = user?.id ?? WorkspaceRepository.localGuestOwnerId;
  final members = ref.watch(activeWorkspaceMembersProvider).value ?? const [];
  return ref.watch(workspaceRepositoryProvider).resolveUserRole(
        workspace: workspace,
        members: members,
        userId: ownerId,
        email: user?.email,
      );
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

/// Mengambil satu halaman publik (read-only) berdasarkan share token.
final sharedPageProvider =
    FutureProvider.family<PageNode?, String>((ref, token) {
  return ref.watch(workspaceRepositoryProvider).fetchSharedPageByToken(token);
});
