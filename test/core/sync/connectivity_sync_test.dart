import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/connectivity_sync_service.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/domain/auth_model.dart';
import 'package:notify/features/synchro/data/synchro_cloud_sync.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

void main() {
  setUp(() {
    SynchroCloudSync.resetPendingForTest();
  });

  tearDown(() {
    SynchroCloudSync.resetPendingForTest();
  });

  group('ConnectivitySyncCoordinator', () {
    test('auto-syncs when network transitions from offline to online',
        () async {
      final gateway = InMemoryConnectivityGateway(initiallyOnline: false);
      var syncCalls = 0;

      final container = ProviderContainer(
        overrides: [
          connectivityGatewayProvider.overrideWithValue(gateway),
          offlineAutoSyncRunnerProvider.overrideWithValue(() async {
            syncCalls++;
            SynchroCloudSync.resetPendingForTest();
          }),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await gateway.dispose();
      });

      // Subscribe agar provider tetap hidup & bootstrap berjalan
      final sub = container.listen(
        connectivitySyncCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        container.read(connectivitySyncCoordinatorProvider).isOnline,
        isFalse,
      );
      expect(syncCalls, 0);

      // Antrekan perubahan lokal saat offline
      SynchroCloudSync.markPendingUpsertForTest('synchro_tasks', 't-1');
      SynchroCloudSync.markPendingDeleteForTest('synchro_tasks', 't-2');
      expect(
        container.read(connectivitySyncCoordinatorProvider).pendingCount,
        2,
      );

      // Kembali online -> auto-sync berjalan dan membersihkan antrean
      gateway.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final status = container.read(connectivitySyncCoordinatorProvider);
      expect(status.isOnline, isTrue);
      expect(status.isSyncing, isFalse);
      expect(status.pendingCount, 0);
      expect(status.lastSyncedAt, isNotNull);
      expect(syncCalls, 1);
    });
  });

  group('OfflineSyncBanner UI', () {
    testWidgets(
      'shows offline & pending counts, auto-syncs on reconnect, and supports manual retry',
      (WidgetTester tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        final sync = SyncService(db: db);
        final wsRepo = WorkspaceRepository(db: db, sync: sync);
        await wsRepo.createWorkspace(ownerId: 'user-1', name: 'Workspace Uji');

        final gateway = InMemoryConnectivityGateway(initiallyOnline: true);
        var shouldFailSync = false;
        var syncCalls = 0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              preferencesGatewayProvider.overrideWithValue(
                InMemoryPreferencesGateway(),
              ),
              notificationGatewayProvider.overrideWithValue(
                InMemoryNotificationGateway(),
              ),
              connectivityGatewayProvider.overrideWithValue(gateway),
              offlineAutoSyncRunnerProvider.overrideWithValue(() async {
                syncCalls++;
                if (shouldFailSync) {
                  throw Exception('Server timeout');
                }
                SynchroCloudSync.resetPendingForTest();
              }),
              currentUserProvider.overrideWithValue(
                const AppUser(id: 'user-1', email: 'gilang@notify.app'),
              ),
            ],
            child: const NotifyApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        // 1. Online & 0 pending -> banner tidak muncul
        expect(find.byKey(const ValueKey('offline_sync_banner')), findsNothing);

        // 2. Perangkat menjadi offline -> banner muncul
        gateway.setOnline(false);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('offline_sync_banner')), findsOneWidget);
        expect(
          find.text('Mode Offline · Perubahan disimpan lokal'),
          findsOneWidget,
        );

        // 3. Ada 2 perubahan offline tertunda -> banner memperbarui jumlah
        SynchroCloudSync.markPendingUpsertForTest('synchro_tasks', 't-off-1');
        SynchroCloudSync.markPendingUpsertForTest('synchro_projects', 'p-off-1');
        await tester.pumpAndSettle();
        expect(
          find.text('Mode Offline · 2 perubahan menunggu sinkron'),
          findsOneWidget,
        );

        // 4. Reconnect saat server sempat error -> tetap tampil tombol Sinkronkan
        shouldFailSync = true;
        gateway.setOnline(true);
        await tester.pumpAndSettle();
        expect(syncCalls, 1);
        expect(
          find.text('2 perubahan belum tersinkron ke cloud'),
          findsOneWidget,
        );
        expect(find.text('Sinkronkan'), findsOneWidget);

        // 5. Ketuk Sinkronkan saat server normal -> antrean bersih & banner hilang
        shouldFailSync = false;
        await tester.tap(find.text('Sinkronkan'));
        await tester.pumpAndSettle();
        expect(syncCalls, 2);
        expect(find.byKey(const ValueKey('offline_sync_banner')), findsNothing);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
        await gateway.dispose();
        await tester.runAsync(db.close);
      },
    );
  });
}
