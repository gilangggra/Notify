import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/synchro/data/synchro_cloud_sync.dart';
import 'package:notify/features/synchro/data/synchro_inbox_cloud_sync.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';

/// Abstraksi deteksi status konektivitas jaringan agar mudah diuji tanpa plugin native.
abstract class ConnectivityGateway {
  Future<bool> checkOnline();
  Stream<bool> get onOnlineChanged;
}

/// Implementasi produksi berbasis `connectivity_plus`.
class PlusConnectivityGateway implements ConnectivityGateway {
  PlusConnectivityGateway([Connectivity? connectivity])
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;
  bool _unsupported = false;

  static bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((r) => r != ConnectivityResult.none);
  }

  @override
  Future<bool> checkOnline() async {
    if (_unsupported) return true;
    try {
      final results = await _connectivity.checkConnectivity();
      return _hasConnection(results);
    } catch (_) {
      _unsupported = true;
      return true;
    }
  }

  @override
  Stream<bool> get onOnlineChanged {
    if (_unsupported) return const Stream<bool>.empty();
    try {
      return _connectivity.onConnectivityChanged
          .map(_hasConnection)
          .distinct()
          .handleError((Object _) {});
    } catch (_) {
      _unsupported = true;
      return const Stream<bool>.empty();
    }
  }
}

/// Implementasi in-memory untuk pengujian unit & widget.
class InMemoryConnectivityGateway implements ConnectivityGateway {
  InMemoryConnectivityGateway({bool initiallyOnline = true})
      : _isOnline = initiallyOnline;

  bool _isOnline;
  final _controller = StreamController<bool>.broadcast();

  bool get isOnline => _isOnline;

  void setOnline(bool online) {
    if (_isOnline == online) return;
    _isOnline = online;
    if (!_controller.isClosed) {
      _controller.add(online);
    }
  }

  @override
  Future<bool> checkOnline() async => _isOnline;

  @override
  Stream<bool> get onOnlineChanged => _controller.stream;

  Future<void> dispose() => _controller.close();
}

/// Snapshot status jaringan & antrean sinkronisasi offline aplikasi.
class OfflineSyncStatus {
  const OfflineSyncStatus({
    this.isOnline = true,
    this.isSyncing = false,
    this.pendingCount = 0,
    this.lastSyncedAt,
    this.lastError,
  });

  final bool isOnline;
  final bool isSyncing;
  final int pendingCount;
  final DateTime? lastSyncedAt;
  final String? lastError;

  bool get shouldShowBanner => !isOnline || pendingCount > 0 || isSyncing;

  OfflineSyncStatus copyWith({
    bool? isOnline,
    bool? isSyncing,
    int? pendingCount,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) {
    return OfflineSyncStatus(
      isOnline: isOnline ?? this.isOnline,
      isSyncing: isSyncing ?? this.isSyncing,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

final connectivityGatewayProvider = Provider<ConnectivityGateway>((ref) {
  return PlusConnectivityGateway();
});

/// Callback abstrak untuk menjalankan sinkronisasi penuh (dapat di-override pada test).
final offlineAutoSyncRunnerProvider =
    Provider<Future<void> Function()>((ref) {
  return () async {
    await SynchroCloudSync.flushPending();
    await ref.read(synchroInboxSyncCoordinatorProvider.notifier).syncNow();
    await ref.read(workspaceControllerProvider.notifier).sync();
  };
});

/// Koordinator konektivitas yang memantau jaringan + antrean offline `SynchroCloudSync`,
/// lalu memicu auto-sync begitu perangkat kembali online.
class ConnectivitySyncCoordinator extends Notifier<OfflineSyncStatus> {
  bool _syncInFlight = false;
  StreamSubscription<bool>? _sub;

  @override
  OfflineSyncStatus build() {
    final gateway = ref.watch(connectivityGatewayProvider);

    void onPendingChanged() {
      if (!ref.mounted) return;
      final nextCount = SynchroCloudSync.pendingCountNotifier.value;
      if (state.pendingCount != nextCount) {
        state = state.copyWith(pendingCount: nextCount);
      }
    }

    SynchroCloudSync.pendingCountNotifier.addListener(onPendingChanged);

    unawaited(_bootstrap(gateway));

    ref.onDispose(() {
      SynchroCloudSync.pendingCountNotifier.removeListener(onPendingChanged);
      final sub = _sub;
      _sub = null;
      if (sub != null) {
        unawaited(sub.cancel());
      }
    });

    return OfflineSyncStatus(
      pendingCount: SynchroCloudSync.pendingCountNotifier.value,
    );
  }

  Future<void> _bootstrap(ConnectivityGateway gateway) async {
    // Periksa konektivitas terlebih dahulu agar platform tanpa plugin (mis. widget test)
    // menandai `_unsupported` sebelum mencoba mengaktifkan EventChannel.
    final online = await gateway.checkOnline();
    if (!ref.mounted) return;
    state = state.copyWith(isOnline: online);

    _sub = gateway.onOnlineChanged.listen((isNowOnline) {
      if (!ref.mounted) return;
      final wasOffline = !state.isOnline;
      state = state.copyWith(isOnline: isNowOnline);
      if (isNowOnline && (wasOffline || state.pendingCount > 0)) {
        unawaited(syncNow());
      }
    });

    await SynchroCloudSync.ensureQueueLoaded();
    if (!ref.mounted) return;
    final pending = SynchroCloudSync.pendingCountNotifier.value;
    if (state.pendingCount != pending) {
      state = state.copyWith(pendingCount: pending);
    }

    if (state.isOnline && pending > 0) {
      await syncNow();
    }
  }

  /// Memicu flush antrean offline + sinkronisasi workspace secara manual atau otomatis.
  Future<void> syncNow() async {
    if (_syncInFlight || !state.isOnline || !ref.mounted) return;
    _syncInFlight = true;
    state = state.copyWith(isSyncing: true, clearError: true);

    try {
      final runner = ref.read(offlineAutoSyncRunnerProvider);
      await runner();
      if (!ref.mounted) return;
      state = state.copyWith(
        isSyncing: false,
        pendingCount: SynchroCloudSync.pendingCountNotifier.value,
        lastSyncedAt: DateTime.now(),
        clearError: true,
      );
    } catch (error) {
      debugPrint('[ConnectivitySync] Gagal sinkronisasi: $error');
      if (!ref.mounted) return;
      state = state.copyWith(
        isSyncing: false,
        pendingCount: SynchroCloudSync.pendingCountNotifier.value,
        lastError: error.toString(),
      );
    } finally {
      _syncInFlight = false;
    }
  }
}

final connectivitySyncCoordinatorProvider =
    NotifierProvider<ConnectivitySyncCoordinator, OfflineSyncStatus>(
  ConnectivitySyncCoordinator.new,
);
