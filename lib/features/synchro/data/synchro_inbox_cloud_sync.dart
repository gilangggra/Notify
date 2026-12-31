import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/realtime_models.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Nama tabel Supabase untuk sinkronisasi status Inbox per-user lintas perangkat.
const String synchroInboxStatesTable = 'synchro_inbox_states';

/// Representasi satu baris status Inbox (read / bookmark / archive) untuk satu aktivitas.
class InboxItemStateRow {
  const InboxItemStateRow({
    required this.userId,
    required this.workspaceId,
    required this.activityId,
    required this.isRead,
    required this.isBookmarked,
    required this.isArchived,
  });

  final String userId;
  final String workspaceId;
  final String activityId;
  final bool isRead;
  final bool isBookmarked;
  final bool isArchived;

  Map<String, dynamic> toMap() => {
        'user_id': userId,
        'workspace_id': workspaceId,
        'activity_id': activityId,
        'is_read': isRead,
        'is_bookmarked': isBookmarked,
        'is_archived': isArchived,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

  static InboxItemStateRow? fromMap(Map<String, dynamic> row) {
    final userId = row['user_id']?.toString();
    final workspaceId = row['workspace_id']?.toString();
    final activityId = row['activity_id']?.toString();
    if (userId == null ||
        userId.isEmpty ||
        activityId == null ||
        activityId.isEmpty) {
      return null;
    }
    return InboxItemStateRow(
      userId: userId,
      workspaceId: workspaceId ?? '',
      activityId: activityId,
      isRead: row['is_read'] == true,
      isBookmarked: row['is_bookmarked'] == true,
      isArchived: row['is_archived'] == true,
    );
  }
}

/// Abstraksi gateway cloud untuk status Inbox agar mudah diuji tanpa Supabase asli.
abstract class InboxStateCloudGateway {
  String? get currentUserId;
  Future<List<InboxItemStateRow>> fetchForWorkspace(String workspaceId);
  Future<void> upsertStates(List<InboxItemStateRow> rows);
}

/// Implementasi produksi berbasis tabel `synchro_inbox_states` di Supabase.
class SupabaseInboxStateCloudGateway implements InboxStateCloudGateway {
  SupabaseInboxStateCloudGateway(this._client);

  final SupabaseClient _client;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Future<List<InboxItemStateRow>> fetchForWorkspace(String workspaceId) async {
    final userId = currentUserId;
    if (userId == null) return const [];
    final raw = await _client
        .from(synchroInboxStatesTable)
        .select('user_id, workspace_id, activity_id, is_read, is_bookmarked, is_archived')
        .eq('user_id', userId)
        .eq('workspace_id', workspaceId);
    final rows = List<Map<String, dynamic>>.from(raw);
    return rows
        .map(InboxItemStateRow.fromMap)
        .whereType<InboxItemStateRow>()
        .toList(growable: false);
  }

  @override
  Future<void> upsertStates(List<InboxItemStateRow> rows) async {
    if (rows.isEmpty) return;
    await _client
        .from(synchroInboxStatesTable)
        .upsert(
          rows.map((r) => r.toMap()).toList(growable: false),
          onConflict: 'user_id,activity_id',
        );
  }
}

/// Implementasi in-memory untuk unit & widget testing.
class InMemoryInboxStateCloudGateway implements InboxStateCloudGateway {
  InMemoryInboxStateCloudGateway({
    this.userId = 'user-1',
    this.failWrites = false,
  });

  String? userId;
  bool failWrites;
  final Map<String, InboxItemStateRow> store = {};
  int fetchCount = 0;
  int upsertCalls = 0;

  @override
  String? get currentUserId => userId;

  @override
  Future<List<InboxItemStateRow>> fetchForWorkspace(String workspaceId) async {
    fetchCount++;
    if (userId == null) return const [];
    return store.values
        .where((r) => r.userId == userId && r.workspaceId == workspaceId)
        .toList(growable: false);
  }

  @override
  Future<void> upsertStates(List<InboxItemStateRow> rows) async {
    upsertCalls++;
    if (failWrites) {
      throw Exception('network offline');
    }
    for (final r in rows) {
      store['${r.userId}::${r.activityId}'] = r;
    }
  }
}

final inboxStateCloudGatewayProvider = Provider<InboxStateCloudGateway?>((ref) {
  if (!SupabaseConfig.isConfigured) return null;
  return SupabaseInboxStateCloudGateway(Supabase.instance.client);
});

/// Koordinator sinkronisasi status Inbox (read / bookmark / archive) lintas perangkat:
/// - Mendorong perubahan lokal ke Supabase (dengan antrean offline persisten)
/// - Menarik status terbaru saat login / ganti workspace / reconnect
/// - Menerapkan pembaruan live dari Supabase Realtime tanpa echo loop.
class SynchroInboxSyncCoordinator extends Notifier<int> {
  static const String _pendingKey = 'notify_inbox_pending_sync_ids_v1';

  final Set<String> _pendingIds = {};
  bool _pendingLoaded = false;
  Future<void> _tail = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _tail.then((_) => action());
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  @override
  int build() {
    final gateway = ref.watch(inboxStateCloudGatewayProvider);
    final user = ref.watch(currentUserProvider);
    final workspace = ref.watch(activeWorkspaceProvider).value;
    final mutationStream = ref.watch(inboxLocalMutationStreamProvider);

    if (gateway == null || user == null || workspace == null) {
      return 0;
    }

    final sub = mutationStream.listen((changedIds) {
      if (!ref.mounted || changedIds.isEmpty) return;
      unawaited(pushActivityIds(changedIds));
    });

    ref.onDispose(() {
      unawaited(sub.cancel());
    });

    unawaited(syncNow());
    return _pendingIds.length;
  }

  Future<void> _ensurePendingLoaded() async {
    if (_pendingLoaded) return;
    _pendingLoaded = true;
    final saved =
        await ref.read(preferencesGatewayProvider).getStringList(_pendingKey);
    _pendingIds.addAll(saved);
    if (ref.mounted) {
      state = _pendingIds.length;
    }
  }

  Future<void> _persistPending() async {
    if (ref.mounted) {
      state = _pendingIds.length;
    }
    await ref
        .read(preferencesGatewayProvider)
        .setStringList(_pendingKey, _pendingIds.toList(growable: false));
  }

  InboxItemStateRow _snapshotFor(
    String userId,
    String workspaceId,
    String activityId,
  ) {
    final readIds = ref.read(inboxReadActivityIdsProvider);
    final bookmarkedIds = ref.read(inboxBookmarkedActivityIdsProvider);
    final archivedIds = ref.read(inboxArchivedActivityIdsProvider);
    return InboxItemStateRow(
      userId: userId,
      workspaceId: workspaceId,
      activityId: activityId,
      isRead: readIds.contains(activityId),
      isBookmarked: bookmarkedIds.contains(activityId),
      isArchived: archivedIds.contains(activityId),
    );
  }

  /// Mengirim perubahan lokal untuk daftar [activityIds] ke Supabase, atau antrekan jika offline.
  Future<void> pushActivityIds(Set<String> activityIds) {
    return _serialized(() async {
      if (!ref.mounted || activityIds.isEmpty) return;
      await _ensurePendingLoaded();
      final gateway = ref.read(inboxStateCloudGatewayProvider);
      final user = ref.read(currentUserProvider);
      final workspace = ref.read(activeWorkspaceProvider).value;
      if (gateway == null || user == null || workspace == null) return;

      _pendingIds.addAll(activityIds);
      final rows = activityIds
          .map((id) => _snapshotFor(user.id, workspace.id, id))
          .toList(growable: false);
      try {
        await gateway.upsertStates(rows);
        _pendingIds.removeAll(activityIds);
      } catch (error) {
        debugPrint('[InboxSync] Gagal push status Inbox (diantrekan): $error');
      }
      await _persistPending();
    });
  }

  /// Mengirim seluruh antrean tertunda lalu menarik status Inbox terbaru dari cloud.
  Future<void> syncNow() {
    return _serialized(() async {
      if (!ref.mounted) return;
      await _ensurePendingLoaded();
      final gateway = ref.read(inboxStateCloudGatewayProvider);
      final user = ref.read(currentUserProvider);
      final workspace = ref.read(activeWorkspaceProvider).value;
      if (gateway == null || user == null || workspace == null) return;

      // 1. Flush pending local mutations terlebih dahulu
      if (_pendingIds.isNotEmpty) {
        final idsToFlush = Set<String>.from(_pendingIds);
        final rows = idsToFlush
            .map((id) => _snapshotFor(user.id, workspace.id, id))
            .toList(growable: false);
        try {
          await gateway.upsertStates(rows);
          _pendingIds.removeAll(idsToFlush);
          await _persistPending();
        } catch (error) {
          debugPrint('[InboxSync] Retry flush status Inbox gagal: $error');
        }
      }

      // 2. Tarik status dari Supabase dan gabungkan ke cache lokal
      try {
        final remoteRows = await gateway.fetchForWorkspace(workspace.id);
        if (!ref.mounted) return;
        final addRead = <String>{};
        final removeRead = <String>{};
        final addBookmarked = <String>{};
        final removeBookmarked = <String>{};
        final addArchived = <String>{};
        final removeArchived = <String>{};

        for (final row in remoteRows) {
          if (_pendingIds.contains(row.activityId)) continue;
          (row.isRead ? addRead : removeRead).add(row.activityId);
          (row.isBookmarked ? addBookmarked : removeBookmarked)
              .add(row.activityId);
          (row.isArchived ? addArchived : removeArchived).add(row.activityId);
        }

        await ref.read(inboxReadActivityIdsProvider.notifier).applyRemoteBatch(
              add: addRead,
              remove: removeRead,
            );
        await ref
            .read(inboxBookmarkedActivityIdsProvider.notifier)
            .applyRemoteBatch(
              add: addBookmarked,
              remove: removeBookmarked,
            );
        await ref
            .read(inboxArchivedActivityIdsProvider.notifier)
            .applyRemoteBatch(
              add: addArchived,
              remove: removeArchived,
            );
      } catch (error) {
        debugPrint('[InboxSync] Gagal pull status Inbox: $error');
      }
    });
  }

  /// Menerapkan satu event Realtime `synchro_inbox_states` untuk perangkat lain milik user yang sama.
  Future<bool> applyRealtimeEvent(RealtimeTableEvent event) {
    if (event.table != synchroInboxStatesTable) {
      return Future<bool>.value(false);
    }
    return _serialized(() async {
      if (!ref.mounted) return false;
      await _ensurePendingLoaded();
      final user = ref.read(currentUserProvider);
      final parsed = InboxItemStateRow.fromMap(event.record);
      if (user == null || parsed == null || parsed.userId != user.id) {
        return false;
      }
      if (_pendingIds.contains(parsed.activityId)) return false;

      final isDelete = event.action == RealtimeEventAction.delete;
      final id = parsed.activityId;

      await ref.read(inboxReadActivityIdsProvider.notifier).applyRemoteBatch(
            add: (!isDelete && parsed.isRead) ? {id} : const {},
            remove: (isDelete || !parsed.isRead) ? {id} : const {},
          );
      await ref
          .read(inboxBookmarkedActivityIdsProvider.notifier)
          .applyRemoteBatch(
            add: (!isDelete && parsed.isBookmarked) ? {id} : const {},
            remove: (isDelete || !parsed.isBookmarked) ? {id} : const {},
          );
      await ref
          .read(inboxArchivedActivityIdsProvider.notifier)
          .applyRemoteBatch(
            add: (!isDelete && parsed.isArchived) ? {id} : const {},
            remove: (isDelete || !parsed.isArchived) ? {id} : const {},
          );
      return true;
    });
  }
}

final synchroInboxSyncCoordinatorProvider =
    NotifierProvider<SynchroInboxSyncCoordinator, int>(
  SynchroInboxSyncCoordinator.new,
);
