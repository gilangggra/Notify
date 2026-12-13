import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/database/app_database.dart';

/// Pemilik workspace untuk data yang dibuat tanpa login (mode lokal).
const String guestOwnerId = 'local-guest';

/// Abstraksi akses cloud agar logika sinkronisasi dapat diuji tanpa Supabase.
abstract class RemoteGateway {
  /// ID user yang sedang login, atau `null` jika belum login.
  String? get userId;

  Future<void> upsertWorkspace(Map<String, dynamic> row);
  Future<void> upsertPage(Map<String, dynamic> row);
  Future<void> deletePage(String id);
  Future<List<Map<String, dynamic>>> fetchWorkspaces(String ownerId);
  Future<List<Map<String, dynamic>>> fetchPages(String workspaceId);
}

class SupabaseRemoteGateway implements RemoteGateway {
  SupabaseRemoteGateway(this._client);

  final SupabaseClient _client;

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Future<void> upsertWorkspace(Map<String, dynamic> row) async {
    await _client.from('workspaces').upsert(row);
  }

  @override
  Future<void> upsertPage(Map<String, dynamic> row) async {
    await _client.from('pages').upsert(row);
  }

  @override
  Future<void> deletePage(String id) async {
    await _client.from('pages').delete().eq('id', id);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchWorkspaces(String ownerId) async {
    final rows = await _client.from('workspaces').select().eq(
          'owner_id',
          ownerId,
        );
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPages(String workspaceId) async {
    final rows = await _client.from('pages').select().eq(
          'workspace_id',
          workspaceId,
        );
    return List<Map<String, dynamic>>.from(rows);
  }
}

/// Satu-satunya pintu sinkronisasi Drift <-> cloud.
///
/// - Semua push diserialkan (tidak ada dua push berjalan bersamaan).
/// - Workspace selalu di-push sebelum halaman, dan induk sebelum anak,
///   sehingga foreign key di server tidak melanggar.
/// - Baris yang gagal tetap `isSynced = false` dan dicoba lagi pada push berikutnya.
/// - Pull tidak menimpa perubahan lokal yang belum terkirim.
class SyncService {
  SyncService({required this._db, this._gateway});

  final AppDatabase _db;
  final RemoteGateway? _gateway;

  Future<void> _tail = Future<void>.value();

  bool get isRemoteEnabled => _gateway != null;

  /// Mengirim semua perubahan lokal yang belum tersinkron.
  /// Mengembalikan `true` jika tidak ada lagi baris milik user yang tertunda.
  Future<bool> pushPending() {
    final gateway = _gateway;
    if (gateway == null) return Future.value(false);

    final run = _tail.then((_) => _pushPending(gateway));
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<bool> _pushPending(RemoteGateway gateway) async {
    final userId = gateway.userId;
    if (userId == null) return false;

    var allSynced = true;
    final failedWorkspaceIds = <String>{};

    final workspaces = await (_db.select(_db.workspaces)
          ..where((t) => t.ownerId.equals(userId) & t.isSynced.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();

    for (final ws in workspaces) {
      try {
        await gateway.upsertWorkspace({
          'id': ws.id,
          'owner_id': ws.ownerId,
          'name': ws.name,
          'created_at': ws.createdAt.toUtc().toIso8601String(),
        });
        await (_db.update(_db.workspaces)..where((t) => t.id.equals(ws.id)))
            .write(const WorkspacesCompanion(isSynced: Value(true)));
      } catch (error) {
        allSynced = false;
        failedWorkspaceIds.add(ws.id);
        debugPrint('[SyncService] Gagal push workspace ${ws.id}: $error');
      }
    }

    final ownedWorkspaceIds = (await (_db.select(_db.workspaces)
              ..where((t) => t.ownerId.equals(userId)))
            .get())
        .map((w) => w.id)
        .toList();

    final pendingPages = await (_db.select(_db.pages)
          ..where(
            (t) =>
                t.workspaceId.isIn(ownedWorkspaceIds) &
                t.isSynced.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();

    for (final page in _parentsFirst(pendingPages)) {
      if (failedWorkspaceIds.contains(page.workspaceId)) {
        allSynced = false;
        continue;
      }
      try {
        await gateway.upsertPage({
          'id': page.id,
          'workspace_id': page.workspaceId,
          'parent_id': page.parentId,
          'title': page.title,
          'icon': page.icon,
          'content': _decodeContent(page.contentJson),
          'is_archived': page.isArchived,
          'created_at': page.createdAt.toUtc().toIso8601String(),
          'updated_at': page.updatedAt.toUtc().toIso8601String(),
        });

        // Tandai tersinkron hanya jika baris tidak berubah selama push berlangsung.
        await (_db.update(_db.pages)
              ..where(
                (t) =>
                    t.id.equals(page.id) &
                    t.updatedAt.equals(page.updatedAt) &
                    t.contentJson.equals(page.contentJson) &
                    t.title.equals(page.title) &
                    t.isArchived.equals(page.isArchived),
              ))
            .write(const PagesCompanion(isSynced: Value(true)));
      } catch (error) {
        allSynced = false;
        debugPrint('[SyncService] Gagal push page ${page.id}: $error');
      }
    }

    return allSynced;
  }

  /// Mengambil data dari cloud tanpa menimpa baris lokal yang belum terkirim.
  Future<void> pullFromRemote(String ownerId) async {
    final gateway = _gateway;
    if (gateway == null || gateway.userId != ownerId) return;

    final unsyncedWorkspaceIds = (await (_db.select(_db.workspaces)
              ..where((t) => t.isSynced.equals(false)))
            .get())
        .map((w) => w.id)
        .toSet();
    final unsyncedPageIds = (await (_db.select(_db.pages)
              ..where((t) => t.isSynced.equals(false)))
            .get())
        .map((p) => p.id)
        .toSet();

    final remoteWorkspaces = await gateway.fetchWorkspaces(ownerId);
    for (final row in remoteWorkspaces) {
      final wsId = row['id'] as String;
      if (!unsyncedWorkspaceIds.contains(wsId)) {
        await _db.into(_db.workspaces).insertOnConflictUpdate(
              WorkspacesCompanion.insert(
                id: wsId,
                ownerId: row['owner_id'] as String,
                name: row['name'] as String,
                createdAt: DateTime.parse(row['created_at'] as String),
                isSynced: const Value(true),
              ),
            );
      }

      final remotePages = await gateway.fetchPages(wsId);
      for (final p in remotePages) {
        final pageId = p['id'] as String;
        if (unsyncedPageIds.contains(pageId)) continue;

        final content = p['content'];
        final contentJson =
            content is String ? content : jsonEncode(content ?? {});
        await _db.into(_db.pages).insertOnConflictUpdate(
              PagesCompanion.insert(
                id: pageId,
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

  /// Menghapus halaman di cloud. Melempar error jika gagal, sehingga pemanggil
  /// tidak menghapus data lokal (mencegah halaman "hidup kembali" saat pull).
  Future<void> deletePageRemote(String pageId) async {
    final gateway = _gateway;
    final userId = gateway?.userId;
    if (gateway == null || userId == null) return;

    final page = await (_db.select(_db.pages)
          ..where((t) => t.id.equals(pageId)))
        .getSingleOrNull();
    if (page == null) return;

    final workspace = await (_db.select(_db.workspaces)
          ..where((t) => t.id.equals(page.workspaceId)))
        .getSingleOrNull();
    if (workspace == null || workspace.ownerId != userId) return;

    await gateway.deletePage(pageId);
  }

  /// Mengurutkan halaman agar induk selalu diproses sebelum anaknya.
  List<Page> _parentsFirst(List<Page> pages) {
    final byId = {for (final p in pages) p.id: p};
    final visited = <String>{};
    final result = <Page>[];

    void visit(Page page) {
      if (!visited.add(page.id)) return;
      final parentId = page.parentId;
      final parent = parentId == null ? null : byId[parentId];
      if (parent != null) visit(parent);
      result.add(page);
    }

    pages.forEach(visit);
    return result;
  }

  Object _decodeContent(String contentJson) {
    try {
      return jsonDecode(contentJson) as Object;
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}

final remoteGatewayProvider = Provider<RemoteGateway?>((ref) {
  if (!SupabaseConfig.isConfigured) return null;
  return SupabaseRemoteGateway(Supabase.instance.client);
});

final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(
    db: ref.watch(appDatabaseProvider),
    gateway: ref.watch(remoteGatewayProvider),
  );
});
