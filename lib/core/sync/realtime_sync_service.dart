import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/realtime_models.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_cloud_sync.dart';
import 'package:notify/features/synchro/data/synchro_inbox_cloud_sync.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';

/// Kontrak langganan channel Realtime untuk satu workspace (Postgres Changes + Presence).
abstract class RealtimeWorkspaceSubscription {
  Stream<RealtimeTableEvent> get events;
  Stream<List<OnlineMember>> get presence;
  Stream<bool> get connected;
  Future<void> updateActivePage(String? pageId);
  Future<void> close();
}

/// Abstraksi Realtime agar koordinasi sync & presence mudah diuji tanpa WebSocket asli.
abstract class RealtimeGateway {
  RealtimeWorkspaceSubscription subscribeWorkspace({
    required String workspaceId,
    required OnlineMember self,
  });
}

/// Implementasi [RealtimeGateway] menggunakan Supabase Realtime Channel.
class SupabaseRealtimeGateway implements RealtimeGateway {
  SupabaseRealtimeGateway(this._client);

  final SupabaseClient _client;

  @override
  RealtimeWorkspaceSubscription subscribeWorkspace({
    required String workspaceId,
    required OnlineMember self,
  }) {
    return _SupabaseRealtimeWorkspaceSubscription(
      client: _client,
      workspaceId: workspaceId,
      self: self,
    );
  }
}

class _SupabaseRealtimeWorkspaceSubscription
    implements RealtimeWorkspaceSubscription {
  _SupabaseRealtimeWorkspaceSubscription({
    required this._client,
    required String workspaceId,
    required OnlineMember self,
  }) : _self = self {
    _channel = _client.channel(
      'workspace:$workspaceId',
      opts: RealtimeChannelConfig(key: self.userId),
    );

    final wsFilter = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'workspace_id',
      value: workspaceId,
    );

    _listenTable(
      'workspaces',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'id',
        value: workspaceId,
      ),
    );
    _listenTable('workspace_members', filter: wsFilter);
    _listenTable('pages', filter: wsFilter);
    _listenTable('databases', filter: wsFilter);
    _listenTable('page_comments');
    _listenTable('page_versions');
    _listenTable('database_fields');
    _listenTable('database_rows');

    // Tabel kolaboratif Synchro (RLS Supabase sudah membatasi ke workspace anggota;
    // tanpa filter kolom agar event DELETE tetap diterima penuh bahkan sebelum REPLICA IDENTITY FULL).
    for (final synchroTable in SynchroCloudSync.realtimeTables) {
      _listenTable(synchroTable);
    }
    _listenTable(synchroInboxStatesTable);

    _channel
      ..onPresenceSync((_) => _emitPresence())
      ..onPresenceJoin((_) => _emitPresence())
      ..onPresenceLeave((_) => _emitPresence());

    _channel.subscribe((status, error) {
      if (_closed) return;
      if (status == RealtimeSubscribeStatus.subscribed) {
        _subscribed = true;
        _connectedController.add(true);
        unawaited(_trackSelf());
      } else if (status == RealtimeSubscribeStatus.closed ||
          status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        _subscribed = false;
        _connectedController.add(false);
        if (error != null) {
          debugPrint('[Realtime] Channel $workspaceId error: $error');
        }
      }
    });
  }

  final SupabaseClient _client;
  late final RealtimeChannel _channel;
  OnlineMember _self;
  bool _subscribed = false;
  bool _closed = false;

  final _eventsController = StreamController<RealtimeTableEvent>.broadcast();
  final _presenceController = StreamController<List<OnlineMember>>.broadcast();
  final _connectedController = StreamController<bool>.broadcast();

  void _listenTable(String table, {PostgresChangeFilter? filter}) {
    _channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      filter: filter,
      callback: (payload) {
        if (_closed) return;
        final isDelete = payload.eventType == PostgresChangeEvent.delete;
        final record = isDelete ? payload.oldRecord : payload.newRecord;
        if (record.isEmpty) return;

        _eventsController.add(
          RealtimeTableEvent(
            table: table,
            action: isDelete
                ? RealtimeEventAction.delete
                : RealtimeEventAction.upsert,
            record: Map<String, dynamic>.from(record),
          ),
        );
      },
    );
  }

  void _emitPresence() {
    if (_closed) return;
    final states = _channel.presenceState();
    final byUser = <String, OnlineMember>{};

    for (final entry in states) {
      if (entry.presences.isEmpty) continue;
      final latest = entry.presences.last.payload;
      final userId = (latest['user_id'] as String?) ?? entry.key;
      if (userId.isEmpty) continue;
      final email = (latest['email'] as String?) ?? userId;
      final pageId = latest['page_id'] as String?;
      final onlineAtRaw = latest['online_at'] as String?;
      final onlineAt =
          onlineAtRaw != null ? DateTime.tryParse(onlineAtRaw) : null;

      byUser[userId] = OnlineMember(
        userId: userId,
        email: email,
        pageId: pageId,
        onlineAt: onlineAt,
      );
    }

    final members = byUser.values.toList()
      ..sort((a, b) => a.email.compareTo(b.email));
    _presenceController.add(members);
  }

  Future<void> _trackSelf() async {
    if (_closed || !_subscribed) return;
    try {
      await _channel.track({
        'user_id': _self.userId,
        'email': _self.email,
        'page_id': _self.pageId,
        'online_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (error) {
      debugPrint('[Realtime] Gagal track presence: $error');
    }
  }

  @override
  Stream<RealtimeTableEvent> get events => _eventsController.stream;

  @override
  Stream<List<OnlineMember>> get presence => _presenceController.stream;

  @override
  Stream<bool> get connected => _connectedController.stream;

  @override
  Future<void> updateActivePage(String? pageId) async {
    if (_self.pageId == pageId) return;
    _self = _self.copyWith(
      pageId: pageId,
      clearPageId: pageId == null,
      onlineAt: DateTime.now().toUtc(),
    );
    await _trackSelf();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _subscribed = false;
    try {
      await _client.removeChannel(_channel);
    } catch (error) {
      debugPrint('[Realtime] Gagal menutup channel: $error');
    }
    await _eventsController.close();
    await _presenceController.close();
    await _connectedController.close();
  }
}

/// Snapshot status koneksi Realtime & daftar anggota yang sedang online.
class RealtimeState {
  const RealtimeState({
    this.isConnected = false,
    this.onlineMembers = const [],
    this.activeWorkspaceId,
  });

  final bool isConnected;
  final List<OnlineMember> onlineMembers;
  final String? activeWorkspaceId;

  RealtimeState copyWith({
    bool? isConnected,
    List<OnlineMember>? onlineMembers,
    String? activeWorkspaceId,
  }) {
    return RealtimeState(
      isConnected: isConnected ?? this.isConnected,
      onlineMembers: onlineMembers ?? this.onlineMembers,
      activeWorkspaceId: activeWorkspaceId ?? this.activeWorkspaceId,
    );
  }
}

final realtimeGatewayProvider = Provider<RealtimeGateway?>((ref) {
  if (!SupabaseConfig.isConfigured) return null;
  return SupabaseRealtimeGateway(Supabase.instance.client);
});

/// ID halaman yang sedang aktif dibuka (jika ada).
final activeViewedPageIdProvider = Provider<String?>((ref) {
  return ref.watch(selectedPageProvider)?.id;
});

/// Mengelola lifecycle channel Realtime untuk workspace aktif & menyalurkan event ke [SyncService].
class RealtimeSyncCoordinator extends Notifier<RealtimeState> {
  @override
  RealtimeState build() {
    final gateway = ref.watch(realtimeGatewayProvider);
    final user = ref.watch(currentUserProvider);
    final workspace = ref.watch(activeWorkspaceProvider).value;

    if (gateway == null || user == null || workspace == null) {
      return const RealtimeState();
    }

    final syncService = ref.read(syncServiceProvider);
    final initialPageId = ref.read(activeViewedPageIdProvider);
    final subscription = gateway.subscribeWorkspace(
      workspaceId: workspace.id,
      self: OnlineMember(
        userId: user.id,
        email: user.email.isNotEmpty ? user.email : user.id,
        pageId: initialPageId,
        onlineAt: DateTime.now().toUtc(),
      ),
    );

    final eventSub = subscription.events.listen((event) {
      if (event.table == synchroInboxStatesTable) {
        unawaited(
          ref
              .read(synchroInboxSyncCoordinatorProvider.notifier)
              .applyRealtimeEvent(event)
              .catchError((Object error) {
            debugPrint(
              '[Realtime] Gagal menerapkan event status Inbox: $error',
            );
            return false;
          }),
        );
        return;
      }
      unawaited(
        syncService
            .applyRealtimeEvent(event, currentUserId: user.id)
            .then((applied) {
          if (!applied ||
              !ref.mounted ||
              event.table != 'synchro_activity_logs' ||
              event.action != RealtimeEventAction.upsert) {
            return;
          }
          final row = event.record;
          final activityId = row['id']?.toString() ?? '';
          if (activityId.isEmpty) return;
          final notifService = ref.read(notificationServiceProvider);
          final notifSettings = ref.read(notificationSettingsProvider);
          final selfActor = ref.read(synchroActorNameProvider);
          unawaited(
            notifService.notifyRealtimeActivity(
              activityId: activityId,
              actorName: (row['actor_name'] ?? 'Rekan') as String,
              actionText: (row['action_text'] ?? 'memperbarui') as String,
              targetTitle: (row['target_title'] ?? '') as String,
              targetType: (row['target_type'] ?? 'task') as String,
              targetId: (row['target_id'] ?? '') as String,
              isMention: row['is_mention'] == true,
              settings: notifSettings,
              currentActorName: selfActor,
            ),
          );
        }).catchError((Object error) {
          debugPrint('[Realtime] Gagal menerapkan event ${event.table}: $error');
        }),
      );
    });

    final presenceSub = subscription.presence.listen((members) {
      if (!ref.mounted) return;
      state = state.copyWith(onlineMembers: members);
    });

    var hasConnectedOnce = false;
    final connectedSub = subscription.connected.listen((connected) {
      if (!ref.mounted) return;
      final reconnected = hasConnectedOnce && !state.isConnected && connected;
      if (connected) hasConnectedOnce = true;
      state = state.copyWith(isConnected: connected);
      if (reconnected) {
        final db = ref.read(appDatabaseProvider);
        unawaited(SynchroCloudSync.pullWorkspace(db, workspace.id));
        unawaited(
          ref.read(synchroInboxSyncCoordinatorProvider.notifier).syncNow(),
        );
      }
    });

    ref.listen<String?>(activeViewedPageIdProvider, (_, nextPageId) {
      unawaited(subscription.updateActivePage(nextPageId));
    });

    ref.onDispose(() {
      unawaited(eventSub.cancel());
      unawaited(presenceSub.cancel());
      unawaited(connectedSub.cancel());
      unawaited(subscription.close());
    });

    return RealtimeState(activeWorkspaceId: workspace.id);
  }
}

final realtimeSyncCoordinatorProvider =
    NotifierProvider<RealtimeSyncCoordinator, RealtimeState>(
  RealtimeSyncCoordinator.new,
);

/// Daftar anggota yang sedang online di workspace aktif.
final workspacePresenceProvider = Provider<List<OnlineMember>>((ref) {
  return ref.watch(realtimeSyncCoordinatorProvider).onlineMembers;
});

/// Status apakah channel Realtime sedang tersambung.
final realtimeConnectedProvider = Provider<bool>((ref) {
  return ref.watch(realtimeSyncCoordinatorProvider).isConnected;
});

/// Kolaborator lain (selain user sendiri) yang sedang membuka halaman tertentu.
final pageCollaboratorsProvider =
    Provider.family<List<OnlineMember>, String>((ref, pageId) {
  final online = ref.watch(workspacePresenceProvider);
  final selfId = ref.watch(currentUserProvider)?.id;
  return online
      .where((m) => m.pageId == pageId && m.userId != selfId)
      .toList(growable: false);
});
