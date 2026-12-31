import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/realtime_models.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/domain/auth_model.dart';
import 'package:notify/features/synchro/data/synchro_inbox_cloud_sync.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

void main() {
  group('SynchroInboxSyncCoordinator', () {
    late AppDatabase db;
    late InMemoryPreferencesGateway prefs;
    late InMemoryInboxStateCloudGateway gateway;
    late String workspaceId;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      prefs = InMemoryPreferencesGateway();
      gateway = InMemoryInboxStateCloudGateway(userId: 'user-1');
      final wsRepo = WorkspaceRepository(db: db, sync: SyncService(db: db));
      final ws = await wsRepo.createWorkspace(
        ownerId: 'user-1',
        name: 'Inbox Sync WS',
      );
      workspaceId = ws.id;
    });

    tearDown(() async {
      await db.close();
    });

    ProviderContainer createContainer() {
      return ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          preferencesGatewayProvider.overrideWithValue(prefs),
          inboxStateCloudGatewayProvider.overrideWithValue(gateway),
          currentUserProvider.overrideWithValue(
            const AppUser(id: 'user-1', email: 'gilang@notify.app'),
          ),
        ],
      );
    }

    test('pulls remote Inbox states without echo pushes and pushes local edits',
        () async {
      gateway.store['user-1::act-1'] = InboxItemStateRow(
        userId: 'user-1',
        workspaceId: workspaceId,
        activityId: 'act-1',
        isRead: true,
        isBookmarked: true,
        isArchived: false,
      );

      final container = createContainer();
      addTearDown(container.dispose);

      // Tunggu workspace aktif termuat lalu aktifkan koordinator sync
      await container.read(activeWorkspaceProvider.future);
      final sub = container.listen(
        synchroInboxSyncCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);

      await container.read(synchroInboxSyncCoordinatorProvider.notifier).syncNow();

      expect(container.read(inboxReadActivityIdsProvider), contains('act-1'));
      expect(
        container.read(inboxBookmarkedActivityIdsProvider),
        contains('act-1'),
      );
      expect(
        container.read(inboxArchivedActivityIdsProvider),
        isNot(contains('act-1')),
      );
      // Pull tidak boleh memicu push echo kembali ke cloud
      expect(gateway.upsertCalls, 0);

      // Ubah status lokal -> otomatis ter-push ke cloud
      await container
          .read(inboxArchivedActivityIdsProvider.notifier)
          .addId('act-1');
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(gateway.upsertCalls, 1);
      final pushed = gateway.store['user-1::act-1']!;
      expect(pushed.isRead, isTrue);
      expect(pushed.isBookmarked, isTrue);
      expect(pushed.isArchived, isTrue);
    });

    test('queues failed offline writes, protects from pull, and flushes on retry',
        () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container.read(activeWorkspaceProvider.future);
      final sub = container.listen(
        synchroInboxSyncCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);
      await container.read(synchroInboxSyncCoordinatorProvider.notifier).syncNow();

      // Simulasikan offline saat user mem-bookmark act-2
      gateway.failWrites = true;
      await container
          .read(inboxBookmarkedActivityIdsProvider.notifier)
          .addId('act-2');
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(container.read(synchroInboxSyncCoordinatorProvider), 1);

      // Remote masih punya isBookmarked=false -> pull tidak boleh menimpa pending lokal
      gateway.store['user-1::act-2'] = InboxItemStateRow(
        userId: 'user-1',
        workspaceId: workspaceId,
        activityId: 'act-2',
        isRead: false,
        isBookmarked: false,
        isArchived: false,
      );
      await container.read(synchroInboxSyncCoordinatorProvider.notifier).syncNow();
      expect(
        container.read(inboxBookmarkedActivityIdsProvider),
        contains('act-2'),
      );

      // Kembali online -> syncNow mengirim antrean & menghapus pending
      gateway.failWrites = false;
      await container.read(synchroInboxSyncCoordinatorProvider.notifier).syncNow();
      expect(container.read(synchroInboxSyncCoordinatorProvider), 0);
      expect(gateway.store['user-1::act-2']!.isBookmarked, isTrue);
    });

    test('applies Realtime synchro_inbox_states for current user only',
        () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container.read(activeWorkspaceProvider.future);
      final sub = container.listen(
        synchroInboxSyncCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);
      await container.read(synchroInboxSyncCoordinatorProvider.notifier).syncNow();

      final notifier =
          container.read(synchroInboxSyncCoordinatorProvider.notifier);

      // Event dari user lain diabaikan
      expect(
        await notifier.applyRealtimeEvent(
          RealtimeTableEvent(
            table: synchroInboxStatesTable,
            action: RealtimeEventAction.upsert,
            record: {
              'user_id': 'user-other',
              'workspace_id': workspaceId,
              'activity_id': 'act-9',
              'is_read': true,
              'is_bookmarked': true,
              'is_archived': false,
            },
          ),
        ),
        isFalse,
      );
      expect(container.read(inboxReadActivityIdsProvider), isEmpty);

      // Event dari perangkat lain milik user yang sama diterapkan live tanpa push balik
      expect(
        await notifier.applyRealtimeEvent(
          RealtimeTableEvent(
            table: synchroInboxStatesTable,
            action: RealtimeEventAction.upsert,
            record: {
              'user_id': 'user-1',
              'workspace_id': workspaceId,
              'activity_id': 'act-9',
              'is_read': true,
              'is_bookmarked': true,
              'is_archived': false,
            },
          ),
        ),
        isTrue,
      );
      expect(container.read(inboxReadActivityIdsProvider), contains('act-9'));
      expect(
        container.read(inboxBookmarkedActivityIdsProvider),
        contains('act-9'),
      );
      expect(gateway.upsertCalls, 0);

      // Delete event menghapus flag
      expect(
        await notifier.applyRealtimeEvent(
          RealtimeTableEvent(
            table: synchroInboxStatesTable,
            action: RealtimeEventAction.delete,
            record: {
              'user_id': 'user-1',
              'workspace_id': workspaceId,
              'activity_id': 'act-9',
            },
          ),
        ),
        isTrue,
      );
      expect(
        container.read(inboxReadActivityIdsProvider),
        isNot(contains('act-9')),
      );
      expect(
        container.read(inboxBookmarkedActivityIdsProvider),
        isNot(contains('act-9')),
      );
    });
  });
}
