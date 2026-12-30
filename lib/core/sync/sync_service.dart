import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/realtime_models.dart';
import 'package:notify/features/synchro/data/synchro_cloud_sync.dart';

/// Pemilik workspace untuk data yang dibuat tanpa login (mode lokal).
const String guestOwnerId = 'local-guest';

/// Abstraksi akses cloud agar logika sinkronisasi dapat diuji tanpa Supabase.
abstract class RemoteGateway {
  /// ID user yang sedang login, atau `null` jika belum login.
  String? get userId;

  /// Email user yang sedang login, atau `null` jika belum login.
  String? get userEmail;

  Future<void> upsertWorkspace(Map<String, dynamic> row);
  Future<void> upsertWorkspaceMember(Map<String, dynamic> row);
  Future<void> deleteWorkspaceMember(String id);
  Future<void> upsertPage(Map<String, dynamic> row);
  Future<void> deletePage(String id);
  Future<Map<String, dynamic>?> fetchSharedPage(String token);
  Future<List<Map<String, dynamic>>> fetchWorkspaces(String ownerId);
  Future<List<Map<String, dynamic>>> fetchWorkspaceMembers(String workspaceId);
  Future<List<Map<String, dynamic>>> fetchPages(String workspaceId);

  Future<void> upsertPageComment(Map<String, dynamic> row);
  Future<void> deletePageComment(String id);
  Future<List<Map<String, dynamic>>> fetchPageComments(String pageId);

  Future<void> upsertPageVersion(Map<String, dynamic> row);
  Future<List<Map<String, dynamic>>> fetchPageVersions(String pageId);

  Future<void> upsertDatabase(Map<String, dynamic> row);
  Future<void> upsertDatabaseField(Map<String, dynamic> row);
  Future<void> upsertDatabaseRow(Map<String, dynamic> row);
  Future<void> deleteDatabase(String id);
  Future<void> deleteDatabaseField(String id);
  Future<void> deleteDatabaseRow(String id);
  Future<List<Map<String, dynamic>>> fetchDatabases(String workspaceId);
  Future<List<Map<String, dynamic>>> fetchDatabaseFields(String databaseId);
  Future<List<Map<String, dynamic>>> fetchDatabaseRows(String databaseId);
}

class SupabaseRemoteGateway implements RemoteGateway {
  SupabaseRemoteGateway(this._client);

  final SupabaseClient _client;

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  String? get userEmail => _client.auth.currentUser?.email;

  @override
  Future<void> upsertWorkspace(Map<String, dynamic> row) async {
    await _client.from('workspaces').upsert(row);
  }

  @override
  Future<void> upsertWorkspaceMember(Map<String, dynamic> row) async {
    await _client.from('workspace_members').upsert(row);
  }

  @override
  Future<void> deleteWorkspaceMember(String id) async {
    await _client.from('workspace_members').delete().eq('id', id);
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
  Future<Map<String, dynamic>?> fetchSharedPage(String token) async {
    final rows = await _client.rpc(
      'get_shared_page',
      params: {'p_token': token},
    );
    if (rows is List && rows.isNotEmpty) {
      return Map<String, dynamic>.from(rows.first as Map);
    }
    return null;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchWorkspaces(String ownerId) async {
    // RLS sudah memfilter workspace milik sendiri maupun yang diikuti sebagai member.
    final rows = await _client.from('workspaces').select();
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchWorkspaceMembers(
    String workspaceId,
  ) async {
    final rows = await _client
        .from('workspace_members')
        .select()
        .eq('workspace_id', workspaceId);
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

  @override
  Future<void> upsertPageComment(Map<String, dynamic> row) async {
    await _client.from('page_comments').upsert(row);
  }

  @override
  Future<void> deletePageComment(String id) async {
    await _client.from('page_comments').delete().eq('id', id);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPageComments(String pageId) async {
    final rows = await _client
        .from('page_comments')
        .select()
        .eq('page_id', pageId);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<void> upsertPageVersion(Map<String, dynamic> row) async {
    await _client.from('page_versions').upsert(row);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPageVersions(String pageId) async {
    final rows = await _client
        .from('page_versions')
        .select()
        .eq('page_id', pageId);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<void> upsertDatabase(Map<String, dynamic> row) async {
    await _client.from('databases').upsert(row);
  }

  @override
  Future<void> upsertDatabaseField(Map<String, dynamic> row) async {
    await _client.from('database_fields').upsert(row);
  }

  @override
  Future<void> upsertDatabaseRow(Map<String, dynamic> row) async {
    await _client.from('database_rows').upsert(row);
  }

  @override
  Future<void> deleteDatabase(String id) async {
    await _client.from('databases').delete().eq('id', id);
  }

  @override
  Future<void> deleteDatabaseField(String id) async {
    await _client.from('database_fields').delete().eq('id', id);
  }

  @override
  Future<void> deleteDatabaseRow(String id) async {
    await _client.from('database_rows').delete().eq('id', id);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDatabases(String workspaceId) async {
    final rows = await _client.from('databases').select().eq(
          'workspace_id',
          workspaceId,
        );
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDatabaseFields(
    String databaseId,
  ) async {
    final rows = await _client.from('database_fields').select().eq(
          'database_id',
          databaseId,
        );
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDatabaseRows(
    String databaseId,
  ) async {
    final rows = await _client.from('database_rows').select().eq(
          'database_id',
          databaseId,
        );
    return List<Map<String, dynamic>>.from(rows);
  }
}

/// Satu-satunya pintu sinkronisasi Drift <-> cloud.
///
/// - Semua push diserialkan (tidak ada dua push berjalan bersamaan).
/// - Urutan push mengikuti relasi foreign key:
///   `workspaces` -> `pages` -> `databases` -> `database_fields` -> `database_rows`.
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

    final editableIds = await _editableWorkspaceIds(userId, gateway.userEmail);
    final ownedWorkspaceIds = editableIds.toList();

    final pendingMembers = ownedWorkspaceIds.isEmpty
        ? const <WorkspaceMember>[]
        : await (_db.select(_db.workspaceMembers)
              ..where(
                (t) =>
                    t.workspaceId.isIn(ownedWorkspaceIds) &
                    t.isSynced.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();

    for (final member in pendingMembers) {
      if (failedWorkspaceIds.contains(member.workspaceId)) {
        allSynced = false;
        continue;
      }
      try {
        await gateway.upsertWorkspaceMember({
          'id': member.id,
          'workspace_id': member.workspaceId,
          'user_id': member.userId,
          'email': member.email,
          'role': member.role,
          'created_at': member.createdAt.toUtc().toIso8601String(),
        });
        await (_db.update(_db.workspaceMembers)
              ..where((t) => t.id.equals(member.id)))
            .write(const WorkspaceMembersCompanion(isSynced: Value(true)));
      } catch (error) {
        allSynced = false;
        debugPrint('[SyncService] Gagal push member ${member.id}: $error');
      }
    }

    final pendingPages = ownedWorkspaceIds.isEmpty
        ? const <Page>[]
        : await (_db.select(_db.pages)
              ..where(
                (t) =>
                    t.workspaceId.isIn(ownedWorkspaceIds) &
                    t.isSynced.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();

    final failedPageIds = <String>{};
    for (final page in _parentsFirst(pendingPages)) {
      if (failedWorkspaceIds.contains(page.workspaceId)) {
        allSynced = false;
        failedPageIds.add(page.id);
        continue;
      }
      try {
        await gateway.upsertPage({
          'id': page.id,
          'workspace_id': page.workspaceId,
          'parent_id': page.parentId,
          'title': page.title,
          'icon': page.icon,
          'content': _decodeJson(page.contentJson, const <String, dynamic>{}),
          'is_archived': page.isArchived,
          'is_public': page.isPublic,
          'share_token': page.shareToken,
          'created_at': page.createdAt.toUtc().toIso8601String(),
          'updated_at': page.updatedAt.toUtc().toIso8601String(),
        });

        await (_db.update(_db.pages)
              ..where(
                (t) =>
                    t.id.equals(page.id) &
                    t.updatedAt.equals(page.updatedAt) &
                    t.contentJson.equals(page.contentJson) &
                    t.title.equals(page.title) &
                    t.isArchived.equals(page.isArchived) &
                    t.isPublic.equals(page.isPublic),
              ))
            .write(const PagesCompanion(isSynced: Value(true)));
      } catch (error) {
        allSynced = false;
        failedPageIds.add(page.id);
        debugPrint('[SyncService] Gagal push page ${page.id}: $error');
      }
    }

    final ownedPageIds = ownedWorkspaceIds.isEmpty
        ? const <String>[]
        : (await (_db.select(_db.pages)
                  ..where((t) => t.workspaceId.isIn(ownedWorkspaceIds)))
                .get())
            .map((p) => p.id)
            .toList();

    if (ownedPageIds.isNotEmpty) {
      final pendingComments = await (_db.select(_db.pageComments)
            ..where(
              (t) => t.pageId.isIn(ownedPageIds) & t.isSynced.equals(false),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();

      for (final comment in pendingComments) {
        if (failedPageIds.contains(comment.pageId)) {
          allSynced = false;
          continue;
        }
        try {
          await gateway.upsertPageComment({
            'id': comment.id,
            'page_id': comment.pageId,
            'author_id': comment.authorId,
            'author_email': comment.authorEmail,
            'content': comment.content,
            'is_resolved': comment.isResolved,
            'created_at': comment.createdAt.toUtc().toIso8601String(),
            'updated_at': comment.updatedAt.toUtc().toIso8601String(),
          });
          await (_db.update(_db.pageComments)
                ..where(
                  (t) =>
                      t.id.equals(comment.id) &
                      t.updatedAt.equals(comment.updatedAt) &
                      t.isResolved.equals(comment.isResolved),
                ))
              .write(const PageCommentsCompanion(isSynced: Value(true)));
        } catch (error) {
          allSynced = false;
          debugPrint('[SyncService] Gagal push comment ${comment.id}: $error');
        }
      }

      final pendingVersions = await (_db.select(_db.pageVersions)
            ..where(
              (t) => t.pageId.isIn(ownedPageIds) & t.isSynced.equals(false),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();

      for (final version in pendingVersions) {
        if (failedPageIds.contains(version.pageId)) {
          allSynced = false;
          continue;
        }
        try {
          await gateway.upsertPageVersion({
            'id': version.id,
            'page_id': version.pageId,
            'title': version.title,
            'content':
                _decodeJson(version.contentJson, const <String, dynamic>{}),
            'created_by_email': version.createdByEmail,
            'created_at': version.createdAt.toUtc().toIso8601String(),
          });
          await (_db.update(_db.pageVersions)
                ..where((t) => t.id.equals(version.id)))
              .write(const PageVersionsCompanion(isSynced: Value(true)));
        } catch (error) {
          allSynced = false;
          debugPrint('[SyncService] Gagal push version ${version.id}: $error');
        }
      }
    }

    final failedDatabaseIds = <String>{};
    final pendingDatabases = ownedWorkspaceIds.isEmpty
        ? const <Database>[]
        : await (_db.select(_db.databases)
              ..where(
                (t) =>
                    t.workspaceId.isIn(ownedWorkspaceIds) &
                    t.isSynced.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();

    for (final database in pendingDatabases) {
      if (failedWorkspaceIds.contains(database.workspaceId)) {
        allSynced = false;
        failedDatabaseIds.add(database.id);
        continue;
      }
      try {
        await gateway.upsertDatabase({
          'id': database.id,
          'workspace_id': database.workspaceId,
          'page_id': database.pageId,
          'title': database.title,
          'icon': database.icon,
          'created_at': database.createdAt.toUtc().toIso8601String(),
          'updated_at': database.updatedAt.toUtc().toIso8601String(),
        });
        await (_db.update(_db.databases)
              ..where(
                (t) =>
                    t.id.equals(database.id) &
                    t.updatedAt.equals(database.updatedAt) &
                    t.title.equals(database.title),
              ))
            .write(const DatabasesCompanion(isSynced: Value(true)));
      } catch (error) {
        allSynced = false;
        failedDatabaseIds.add(database.id);
        debugPrint('[SyncService] Gagal push database ${database.id}: $error');
      }
    }

    final ownedDatabaseIds = ownedWorkspaceIds.isEmpty
        ? const <String>[]
        : (await (_db.select(_db.databases)
                  ..where((t) => t.workspaceId.isIn(ownedWorkspaceIds)))
                .get())
            .map((d) => d.id)
            .toList();

    if (ownedDatabaseIds.isNotEmpty) {
      final pendingFields = await (_db.select(_db.databaseFields)
            ..where(
              (t) =>
                  t.databaseId.isIn(ownedDatabaseIds) &
                  t.isSynced.equals(false),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.position)]))
          .get();

      for (final field in pendingFields) {
        if (failedDatabaseIds.contains(field.databaseId)) {
          allSynced = false;
          continue;
        }
        try {
          await gateway.upsertDatabaseField({
            'id': field.id,
            'database_id': field.databaseId,
            'name': field.name,
            'field_type': field.fieldType,
            'options': _decodeJson(field.optionsJson, const <Object>[]),
            'position': field.position,
            'created_at': field.createdAt.toUtc().toIso8601String(),
            'updated_at': field.updatedAt.toUtc().toIso8601String(),
          });
          await (_db.update(_db.databaseFields)
                ..where(
                  (t) =>
                      t.id.equals(field.id) &
                      t.updatedAt.equals(field.updatedAt) &
                      t.name.equals(field.name) &
                      t.optionsJson.equals(field.optionsJson),
                ))
              .write(const DatabaseFieldsCompanion(isSynced: Value(true)));
        } catch (error) {
          allSynced = false;
          debugPrint('[SyncService] Gagal push field ${field.id}: $error');
        }
      }

      final pendingRows = await (_db.select(_db.databaseRows)
            ..where(
              (t) =>
                  t.databaseId.isIn(ownedDatabaseIds) &
                  t.isSynced.equals(false),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.position)]))
          .get();

      for (final row in pendingRows) {
        if (failedDatabaseIds.contains(row.databaseId)) {
          allSynced = false;
          continue;
        }
        try {
          await gateway.upsertDatabaseRow({
            'id': row.id,
            'database_id': row.databaseId,
            'cells': _decodeJson(row.cellsJson, const <String, dynamic>{}),
            'position': row.position,
            'created_at': row.createdAt.toUtc().toIso8601String(),
            'updated_at': row.updatedAt.toUtc().toIso8601String(),
          });
          await (_db.update(_db.databaseRows)
                ..where(
                  (t) =>
                      t.id.equals(row.id) &
                      t.updatedAt.equals(row.updatedAt) &
                      t.cellsJson.equals(row.cellsJson),
                ))
              .write(const DatabaseRowsCompanion(isSynced: Value(true)));
        } catch (error) {
          allSynced = false;
          debugPrint('[SyncService] Gagal push row ${row.id}: $error');
        }
      }
    }

    return allSynced;
  }

  /// Mengambil data dari cloud tanpa menimpa baris lokal yang belum terkirim.
  /// Diserialkan pada antrean yang sama dengan [pushPending] agar tidak terjadi race condition.
  Future<void> pullFromRemote(String ownerId) {
    final gateway = _gateway;
    if (gateway == null || gateway.userId != ownerId) {
      return Future<void>.value();
    }
    final run = _tail.then((_) => _pullFromRemote(gateway, ownerId));
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<void> _pullFromRemote(RemoteGateway gateway, String ownerId) async {
    if (gateway.userId != ownerId) return;

    final unsyncedWorkspaceIds = await _unsyncedIds(
      (_db.select(_db.workspaces)..where((t) => t.isSynced.equals(false)))
          .map((r) => r.id)
          .get(),
    );
    final unsyncedMemberIds = await _unsyncedIds(
      (_db.select(_db.workspaceMembers)
            ..where((t) => t.isSynced.equals(false)))
          .map((r) => r.id)
          .get(),
    );
    final unsyncedPageIds = await _unsyncedIds(
      (_db.select(_db.pages)..where((t) => t.isSynced.equals(false)))
          .map((r) => r.id)
          .get(),
    );
    final unsyncedCommentIds = await _unsyncedIds(
      (_db.select(_db.pageComments)..where((t) => t.isSynced.equals(false)))
          .map((r) => r.id)
          .get(),
    );
    final unsyncedVersionIds = await _unsyncedIds(
      (_db.select(_db.pageVersions)..where((t) => t.isSynced.equals(false)))
          .map((r) => r.id)
          .get(),
    );
    final unsyncedDatabaseIds = await _unsyncedIds(
      (_db.select(_db.databases)..where((t) => t.isSynced.equals(false)))
          .map((r) => r.id)
          .get(),
    );
    final unsyncedFieldIds = await _unsyncedIds(
      (_db.select(_db.databaseFields)..where((t) => t.isSynced.equals(false)))
          .map((r) => r.id)
          .get(),
    );
    final unsyncedRowIds = await _unsyncedIds(
      (_db.select(_db.databaseRows)..where((t) => t.isSynced.equals(false)))
          .map((r) => r.id)
          .get(),
    );

    final remoteWorkspaces = await gateway.fetchWorkspaces(ownerId);
    final remoteWorkspaceIds = {
      for (final row in remoteWorkspaces) row['id'] as String,
    };

    final staleWorkspaceIds = (await (_db.select(_db.workspaces)
              ..where(
                (t) =>
                    t.isSynced.equals(true) &
                    t.ownerId.equals(guestOwnerId).not() &
                    t.id.isNotIn(remoteWorkspaceIds),
              ))
            .get())
        .map((w) => w.id)
        .toList();
    if (staleWorkspaceIds.isNotEmpty) {
      await _deleteSyncedWorkspaceData(staleWorkspaceIds);
    }

    for (final row in remoteWorkspaces) {
      final wsId = row['id'] as String;
      if (!unsyncedWorkspaceIds.contains(wsId)) {
        await _upsertWorkspaceFromRemote(row);
      }

      // Tarik members, pages, dan databases secara paralel (mengurangi 3x latency).
      final wsData = await Future.wait<List<Map<String, dynamic>>>([
        gateway.fetchWorkspaceMembers(wsId),
        gateway.fetchPages(wsId),
        gateway.fetchDatabases(wsId),
      ]);
      final remoteMembers = wsData[0];
      final remotePages = wsData[1];
      final remoteDatabases = wsData[2];

      final remoteMemberIds = <String>{
        for (final m in remoteMembers) m['id'] as String,
      };
      final remotePageIds = <String>{
        for (final p in remotePages) p['id'] as String,
      };
      final remoteDatabaseIds = <String>{
        for (final d in remoteDatabases) d['id'] as String,
      };

      // Tarik comments & versions seluruh halaman dalam batch paralel (menghilangkan N+1 sekuensial).
      final pageChildren = await _fetchInBatches<
          String,
          ({
            String pageId,
            List<Map<String, dynamic>> comments,
            List<Map<String, dynamic>> versions,
          })>(
        remotePageIds.toList(growable: false),
        (pageId) async {
          final pair = await Future.wait<List<Map<String, dynamic>>>([
            gateway.fetchPageComments(pageId),
            gateway.fetchPageVersions(pageId),
          ]);
          return (
            pageId: pageId,
            comments: pair[0],
            versions: pair[1],
          );
        },
      );

      // Tarik fields & rows seluruh database dalam batch paralel.
      final dbChildren = await _fetchInBatches<
          String,
          ({
            String dbId,
            List<Map<String, dynamic>> fields,
            List<Map<String, dynamic>> rows,
          })>(
        remoteDatabaseIds.toList(growable: false),
        (dbId) async {
          final pair = await Future.wait<List<Map<String, dynamic>>>([
            gateway.fetchDatabaseFields(dbId),
            gateway.fetchDatabaseRows(dbId),
          ]);
          return (
            dbId: dbId,
            fields: pair[0],
            rows: pair[1],
          );
        },
      );

      // Terapkan seluruh mutasi SQLite dalam 1 transaksi per workspace (1x fsync).
      await _db.transaction(() async {
        for (final m in remoteMembers) {
          final memberId = m['id'] as String;
          if (unsyncedMemberIds.contains(memberId)) continue;
          await _upsertWorkspaceMemberFromRemote(m);
        }
        await (_db.delete(_db.workspaceMembers)
              ..where(
                (t) =>
                    t.workspaceId.equals(wsId) &
                    t.isSynced.equals(true) &
                    t.id.isNotIn(remoteMemberIds),
              ))
            .go();

        for (final p in remotePages) {
          final pageId = p['id'] as String;
          if (!unsyncedPageIds.contains(pageId)) {
            await _upsertPageFromRemote(p);
          }
        }

        for (final child in pageChildren) {
          final remoteCommentIds = <String>{};
          for (final c in child.comments) {
            final commentId = c['id'] as String;
            remoteCommentIds.add(commentId);
            if (unsyncedCommentIds.contains(commentId)) continue;
            await _upsertPageCommentFromRemote(c);
          }
          await (_db.delete(_db.pageComments)
                ..where(
                  (t) =>
                      t.pageId.equals(child.pageId) &
                      t.isSynced.equals(true) &
                      t.id.isNotIn(remoteCommentIds),
                ))
              .go();

          final remoteVersionIds = <String>{};
          for (final v in child.versions) {
            final versionId = v['id'] as String;
            remoteVersionIds.add(versionId);
            if (unsyncedVersionIds.contains(versionId)) continue;
            await _upsertPageVersionFromRemote(v);
          }
          await (_db.delete(_db.pageVersions)
                ..where(
                  (t) =>
                      t.pageId.equals(child.pageId) &
                      t.isSynced.equals(true) &
                      t.id.isNotIn(remoteVersionIds),
                ))
              .go();
        }

        final stalePageIds = (await (_db.select(_db.pages)
                  ..where(
                    (t) =>
                        t.workspaceId.equals(wsId) &
                        t.isSynced.equals(true) &
                        t.id.isNotIn(remotePageIds),
                  ))
                .get())
            .map((p) => p.id)
            .toList();
        if (stalePageIds.isNotEmpty) {
          await _deleteSyncedPagesAndChildren(stalePageIds);
        }

        for (final d in remoteDatabases) {
          final dbId = d['id'] as String;
          if (!unsyncedDatabaseIds.contains(dbId)) {
            await _upsertDatabaseFromRemote(d);
          }
        }

        for (final child in dbChildren) {
          final remoteFieldIds = <String>{};
          for (final f in child.fields) {
            final fieldId = f['id'] as String;
            remoteFieldIds.add(fieldId);
            if (unsyncedFieldIds.contains(fieldId)) continue;
            await _upsertDatabaseFieldFromRemote(f);
          }
          await (_db.delete(_db.databaseFields)
                ..where(
                  (t) =>
                      t.databaseId.equals(child.dbId) &
                      t.isSynced.equals(true) &
                      t.id.isNotIn(remoteFieldIds),
                ))
              .go();

          final remoteRowIds = <String>{};
          for (final r in child.rows) {
            final rowId = r['id'] as String;
            remoteRowIds.add(rowId);
            if (unsyncedRowIds.contains(rowId)) continue;
            await _upsertDatabaseRowFromRemote(r);
          }
          await (_db.delete(_db.databaseRows)
                ..where(
                  (t) =>
                      t.databaseId.equals(child.dbId) &
                      t.isSynced.equals(true) &
                      t.id.isNotIn(remoteRowIds),
                ))
              .go();
        }

        final staleDbIds = (await (_db.select(_db.databases)
                  ..where(
                    (t) =>
                        t.workspaceId.equals(wsId) &
                        t.isSynced.equals(true) &
                        t.id.isNotIn(remoteDatabaseIds),
                  ))
                .get())
            .map((d) => d.id)
            .toList();
        if (staleDbIds.isNotEmpty) {
          await _deleteSyncedDatabasesAndChildren(staleDbIds);
        }
      });
    }
  }

  /// Menjalankan operasi async dalam batch paralel berukuran terbatas (`batchSize`)
  /// agar terhindar dari N+1 sekuensial tanpa membanjiri koneksi socket.
  Future<List<R>> _fetchInBatches<T, R>(
    List<T> items,
    Future<R> Function(T item) task, {
    int batchSize = 8,
  }) async {
    if (items.isEmpty) return const [];
    final results = <R>[];
    for (var i = 0; i < items.length; i += batchSize) {
      final end = (i + batchSize < items.length) ? i + batchSize : items.length;
      final batch = items.sublist(i, end);
      results.addAll(await Future.wait(batch.map(task)));
    }
    return results;
  }

  /// Menghitung ID workspace lokal yang boleh ditulis oleh [userId] (owner langsung
  /// atau anggota dengan role selain `viewer`).
  Future<Set<String>> _editableWorkspaceIds(
    String userId,
    String? userEmail,
  ) async {
    final normalizedEmail = userEmail?.trim().toLowerCase();
    final allMembers = await _db.select(_db.workspaceMembers).get();
    final memberWorkspaceIds = <String>{};
    final viewerOnlyWorkspaceIds = <String>{};

    for (final m in allMembers) {
      final matchesUser = m.userId == userId ||
          (normalizedEmail != null &&
              normalizedEmail.isNotEmpty &&
              m.email.toLowerCase() == normalizedEmail);
      if (!matchesUser) continue;

      if (m.role == 'viewer') {
        viewerOnlyWorkspaceIds.add(m.workspaceId);
      } else {
        memberWorkspaceIds.add(m.workspaceId);
      }
    }

    final ownedByMeIds = (await (_db.select(_db.workspaces)
              ..where((t) => t.ownerId.equals(userId)))
            .get())
        .map((w) => w.id)
        .toSet();

    return <String>{
      ...ownedByMeIds,
      ...memberWorkspaceIds,
    }.difference(viewerOnlyWorkspaceIds.difference(ownedByMeIds));
  }

  Future<void> _deleteSyncedPagesAndChildren(List<String> pageIds) async {
    await _db.transaction(() async {
      await (_db.delete(_db.pageComments)
            ..where((t) => t.pageId.isIn(pageIds) & t.isSynced.equals(true)))
          .go();
      await (_db.delete(_db.pageVersions)
            ..where((t) => t.pageId.isIn(pageIds) & t.isSynced.equals(true)))
          .go();
      await (_db.delete(_db.pages)
            ..where((t) => t.id.isIn(pageIds) & t.isSynced.equals(true)))
          .go();
    });
  }

  Future<void> _deleteSyncedDatabasesAndChildren(List<String> dbIds) async {
    await _db.transaction(() async {
      await (_db.delete(_db.databaseFields)
            ..where(
              (t) => t.databaseId.isIn(dbIds) & t.isSynced.equals(true),
            ))
          .go();
      await (_db.delete(_db.databaseRows)
            ..where(
              (t) => t.databaseId.isIn(dbIds) & t.isSynced.equals(true),
            ))
          .go();
      await (_db.delete(_db.databases)
            ..where((t) => t.id.isIn(dbIds) & t.isSynced.equals(true)))
          .go();
    });
  }

  Future<void> _deleteSyncedWorkspaceData(List<String> workspaceIds) async {
    final pageIds = (await (_db.select(_db.pages)
              ..where((t) => t.workspaceId.isIn(workspaceIds)))
            .get())
        .map((p) => p.id)
        .toList();
    if (pageIds.isNotEmpty) {
      await _deleteSyncedPagesAndChildren(pageIds);
    }
    final dbIds = (await (_db.select(_db.databases)
              ..where((t) => t.workspaceId.isIn(workspaceIds)))
            .get())
        .map((d) => d.id)
        .toList();
    if (dbIds.isNotEmpty) {
      await _deleteSyncedDatabasesAndChildren(dbIds);
    }
    await (_db.delete(_db.workspaceMembers)
          ..where(
            (t) =>
                t.workspaceId.isIn(workspaceIds) & t.isSynced.equals(true),
          ))
        .go();
    await (_db.delete(_db.workspaces)
          ..where(
            (t) => t.id.isIn(workspaceIds) & t.isSynced.equals(true),
          ))
        .go();
  }

  /// Menerapkan satu event perubahan tabel dari Supabase Realtime ke Drift lokal.
  /// Mengembalikan `true` jika database lokal diperbarui, `false` jika diabaikan.
  Future<bool> applyRealtimeEvent(
    RealtimeTableEvent event, {
    String? currentUserId,
  }) async {
    if (SynchroCloudSync.isSynchroRealtimeTable(event.table)) {
      return SynchroCloudSync.applyRealtimeEvent(
        _db,
        event,
        currentUserId: currentUserId ?? _gateway?.userId,
      );
    }

    final row = event.record;
    final id = row['id'] as String?;
    if (id == null || id.isEmpty) return false;

    if (event.action == RealtimeEventAction.delete) {
      return _applyRealtimeDelete(table: event.table, id: id);
    }

    switch (event.table) {
      case 'workspaces':
        if (await _hasUnsynced(_db.select(_db.workspaces)..where((t) => t.id.equals(id) & t.isSynced.equals(false)))) {
          return false;
        }
        await _upsertWorkspaceFromRemote(row);
        return true;
      case 'workspace_members':
        if (await _hasUnsynced(_db.select(_db.workspaceMembers)..where((t) => t.id.equals(id) & t.isSynced.equals(false)))) {
          return false;
        }
        final wsId = row['workspace_id'] as String?;
        if (wsId == null || !await _workspaceExists(wsId)) return false;
        await _upsertWorkspaceMemberFromRemote(row);
        return true;
      case 'pages':
        if (await _hasUnsynced(_db.select(_db.pages)..where((t) => t.id.equals(id) & t.isSynced.equals(false)))) {
          return false;
        }
        final wsId = row['workspace_id'] as String?;
        if (wsId == null || !await _workspaceExists(wsId)) return false;
        await _upsertPageFromRemote(row);
        return true;
      case 'page_comments':
        if (await _hasUnsynced(_db.select(_db.pageComments)..where((t) => t.id.equals(id) & t.isSynced.equals(false)))) {
          return false;
        }
        final pageId = row['page_id'] as String?;
        if (pageId == null || !await _pageExists(pageId)) return false;
        await _upsertPageCommentFromRemote(row);
        return true;
      case 'page_versions':
        if (await _hasUnsynced(_db.select(_db.pageVersions)..where((t) => t.id.equals(id) & t.isSynced.equals(false)))) {
          return false;
        }
        final pageId = row['page_id'] as String?;
        if (pageId == null || !await _pageExists(pageId)) return false;
        await _upsertPageVersionFromRemote(row);
        return true;
      case 'databases':
        if (await _hasUnsynced(_db.select(_db.databases)..where((t) => t.id.equals(id) & t.isSynced.equals(false)))) {
          return false;
        }
        final wsId = row['workspace_id'] as String?;
        if (wsId == null || !await _workspaceExists(wsId)) return false;
        await _upsertDatabaseFromRemote(row);
        return true;
      case 'database_fields':
        if (await _hasUnsynced(_db.select(_db.databaseFields)..where((t) => t.id.equals(id) & t.isSynced.equals(false)))) {
          return false;
        }
        final dbId = row['database_id'] as String?;
        if (dbId == null || !await _databaseExists(dbId)) return false;
        await _upsertDatabaseFieldFromRemote(row);
        return true;
      case 'database_rows':
        if (await _hasUnsynced(_db.select(_db.databaseRows)..where((t) => t.id.equals(id) & t.isSynced.equals(false)))) {
          return false;
        }
        final dbId = row['database_id'] as String?;
        if (dbId == null || !await _databaseExists(dbId)) return false;
        await _upsertDatabaseRowFromRemote(row);
        return true;
      default:
        return false;
    }
  }

  Future<bool> _applyRealtimeDelete({
    required String table,
    required String id,
  }) async {
    int deleted = 0;
    switch (table) {
      case 'workspaces':
        final existing = await (_db.select(_db.workspaces)
              ..where((t) => t.id.equals(id) & t.isSynced.equals(true)))
            .getSingleOrNull();
        if (existing != null) {
          await _deleteSyncedWorkspaceData([id]);
          deleted = 1;
        }
      case 'workspace_members':
        deleted = await (_db.delete(_db.workspaceMembers)
              ..where((t) => t.id.equals(id) & t.isSynced.equals(true)))
            .go();
      case 'pages':
        final existing = await (_db.select(_db.pages)
              ..where((t) => t.id.equals(id) & t.isSynced.equals(true)))
            .getSingleOrNull();
        if (existing != null) {
          await (_db.update(_db.pages)..where((t) => t.parentId.equals(id)))
              .write(const PagesCompanion(parentId: Value(null)));
          await _deleteSyncedPagesAndChildren([id]);
          deleted = 1;
        }
      case 'page_comments':
        deleted = await (_db.delete(_db.pageComments)
              ..where((t) => t.id.equals(id) & t.isSynced.equals(true)))
            .go();
      case 'page_versions':
        deleted = await (_db.delete(_db.pageVersions)
              ..where((t) => t.id.equals(id) & t.isSynced.equals(true)))
            .go();
      case 'databases':
        final existing = await (_db.select(_db.databases)
              ..where((t) => t.id.equals(id) & t.isSynced.equals(true)))
            .getSingleOrNull();
        if (existing != null) {
          await _deleteSyncedDatabasesAndChildren([id]);
          deleted = 1;
        }
      case 'database_fields':
        deleted = await (_db.delete(_db.databaseFields)
              ..where((t) => t.id.equals(id) & t.isSynced.equals(true)))
            .go();
      case 'database_rows':
        deleted = await (_db.delete(_db.databaseRows)
              ..where((t) => t.id.equals(id) & t.isSynced.equals(true)))
            .go();
    }
    return deleted > 0;
  }

  Future<bool> _hasUnsynced<T extends Table, D>(
    SimpleSelectStatement<T, D> query,
  ) async {
    return (await query.getSingleOrNull()) != null;
  }

  Future<bool> _workspaceExists(String id) async {
    final row = await (_db.select(_db.workspaces)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row != null;
  }

  Future<bool> _pageExists(String id) async {
    final row = await (_db.select(_db.pages)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row != null;
  }

  Future<bool> _databaseExists(String id) async {
    final row = await (_db.select(_db.databases)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> _upsertWorkspaceFromRemote(Map<String, dynamic> row) {
    return _db.into(_db.workspaces).insertOnConflictUpdate(
          WorkspacesCompanion.insert(
            id: row['id'] as String,
            ownerId: row['owner_id'] as String,
            name: row['name'] as String,
            createdAt: DateTime.parse(row['created_at'] as String),
            isSynced: const Value(true),
          ),
        );
  }

  Future<void> _upsertWorkspaceMemberFromRemote(Map<String, dynamic> m) {
    return _db.into(_db.workspaceMembers).insertOnConflictUpdate(
          WorkspaceMembersCompanion.insert(
            id: m['id'] as String,
            workspaceId: m['workspace_id'] as String,
            userId: Value(m['user_id'] as String?),
            email: m['email'] as String,
            role: Value((m['role'] as String?) ?? 'editor'),
            createdAt: DateTime.parse(m['created_at'] as String),
            isSynced: const Value(true),
          ),
        );
  }

  Future<void> _upsertPageFromRemote(Map<String, dynamic> p) {
    return _db.into(_db.pages).insertOnConflictUpdate(
          PagesCompanion.insert(
            id: p['id'] as String,
            workspaceId: p['workspace_id'] as String,
            parentId: Value(p['parent_id'] as String?),
            title: Value((p['title'] as String?) ?? 'Untitled'),
            icon: Value(p['icon'] as String?),
            contentJson: Value(_encodeJson(p['content'], '{}')),
            isArchived: Value((p['is_archived'] as bool?) ?? false),
            isPublic: Value((p['is_public'] as bool?) ?? false),
            shareToken: Value(p['share_token'] as String?),
            createdAt: DateTime.parse(p['created_at'] as String),
            updatedAt: DateTime.parse(p['updated_at'] as String),
            isSynced: const Value(true),
          ),
        );
  }

  Future<void> _upsertPageCommentFromRemote(Map<String, dynamic> c) {
    return _db.into(_db.pageComments).insertOnConflictUpdate(
          PageCommentsCompanion.insert(
            id: c['id'] as String,
            pageId: c['page_id'] as String,
            authorId: Value(c['author_id'] as String?),
            authorEmail: c['author_email'] as String,
            content: c['content'] as String,
            isResolved: Value((c['is_resolved'] as bool?) ?? false),
            createdAt: DateTime.parse(c['created_at'] as String),
            updatedAt: DateTime.parse(c['updated_at'] as String),
            isSynced: const Value(true),
          ),
        );
  }

  Future<void> _upsertPageVersionFromRemote(Map<String, dynamic> v) {
    return _db.into(_db.pageVersions).insertOnConflictUpdate(
          PageVersionsCompanion.insert(
            id: v['id'] as String,
            pageId: v['page_id'] as String,
            title: v['title'] as String,
            contentJson: Value(_encodeJson(v['content'], '{}')),
            createdByEmail: v['created_by_email'] as String,
            createdAt: DateTime.parse(v['created_at'] as String),
            isSynced: const Value(true),
          ),
        );
  }

  Future<void> _upsertDatabaseFromRemote(Map<String, dynamic> d) {
    return _db.into(_db.databases).insertOnConflictUpdate(
          DatabasesCompanion.insert(
            id: d['id'] as String,
            workspaceId: d['workspace_id'] as String,
            pageId: Value(d['page_id'] as String?),
            title: Value((d['title'] as String?) ?? 'Untitled Database'),
            icon: Value(d['icon'] as String?),
            createdAt: DateTime.parse(d['created_at'] as String),
            updatedAt: DateTime.parse(d['updated_at'] as String),
            isSynced: const Value(true),
          ),
        );
  }

  Future<void> _upsertDatabaseFieldFromRemote(Map<String, dynamic> f) {
    return _db.into(_db.databaseFields).insertOnConflictUpdate(
          DatabaseFieldsCompanion.insert(
            id: f['id'] as String,
            databaseId: f['database_id'] as String,
            name: f['name'] as String,
            fieldType: f['field_type'] as String,
            optionsJson: Value(_encodeJson(f['options'], '[]')),
            position: Value((f['position'] as int?) ?? 0),
            createdAt: DateTime.parse(f['created_at'] as String),
            updatedAt: DateTime.parse(f['updated_at'] as String),
            isSynced: const Value(true),
          ),
        );
  }

  Future<void> _upsertDatabaseRowFromRemote(Map<String, dynamic> r) {
    return _db.into(_db.databaseRows).insertOnConflictUpdate(
          DatabaseRowsCompanion.insert(
            id: r['id'] as String,
            databaseId: r['database_id'] as String,
            cellsJson: Value(_encodeJson(r['cells'], '{}')),
            position: Value((r['position'] as int?) ?? 0),
            createdAt: DateTime.parse(r['created_at'] as String),
            updatedAt: DateTime.parse(r['updated_at'] as String),
            isSynced: const Value(true),
          ),
        );
  }

  Future<Map<String, dynamic>?> fetchSharedPageRaw(String token) async {
    final gateway = _gateway;
    if (gateway == null) return null;
    return gateway.fetchSharedPage(token);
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

    final editableIds = await _editableWorkspaceIds(userId, gateway.userEmail);
    if (!editableIds.contains(page.workspaceId)) return;

    await gateway.deletePage(pageId);
  }

  Future<void> deletePageCommentRemote(String commentId) async {
    final gateway = _gateway;
    if (gateway == null || gateway.userId == null) return;
    await gateway.deletePageComment(commentId);
  }

  Future<void> deleteWorkspaceMemberRemote(String memberId) async {
    final gateway = _gateway;
    if (gateway == null || gateway.userId == null) return;
    await gateway.deleteWorkspaceMember(memberId);
  }

  Future<void> deleteDatabaseRemote(String databaseId) async {
    final gateway = _gateway;
    if (gateway == null || gateway.userId == null) return;
    await gateway.deleteDatabase(databaseId);
  }

  Future<void> deleteDatabaseFieldRemote(String fieldId) async {
    final gateway = _gateway;
    if (gateway == null || gateway.userId == null) return;
    await gateway.deleteDatabaseField(fieldId);
  }

  Future<void> deleteDatabaseRowRemote(String rowId) async {
    final gateway = _gateway;
    if (gateway == null || gateway.userId == null) return;
    await gateway.deleteDatabaseRow(rowId);
  }

  Future<Set<String>> _unsyncedIds(Future<List<String>> future) async {
    return (await future).toSet();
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

  Object _decodeJson(String raw, Object fallback) {
    try {
      return jsonDecode(raw) as Object;
    } catch (_) {
      return fallback;
    }
  }

  String _encodeJson(Object? value, String fallback) {
    if (value == null) return fallback;
    return value is String ? value : jsonEncode(value);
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
