import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/realtime_models.dart';
import 'package:notify/core/sync/realtime_sync_service.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/domain/auth_model.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

class _FakeRealtimeWorkspaceSubscription
    implements RealtimeWorkspaceSubscription {
  final eventsController = StreamController<RealtimeTableEvent>.broadcast();
  final presenceController = StreamController<List<OnlineMember>>.broadcast();
  final connectedController = StreamController<bool>.broadcast();

  String? lastTrackedPageId;
  bool closed = false;

  @override
  Stream<RealtimeTableEvent> get events => eventsController.stream;

  @override
  Stream<List<OnlineMember>> get presence => presenceController.stream;

  @override
  Stream<bool> get connected => connectedController.stream;

  @override
  Future<void> updateActivePage(String? pageId) async {
    lastTrackedPageId = pageId;
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    await eventsController.close();
    await presenceController.close();
    await connectedController.close();
  }
}

class _FakeRealtimeGateway implements RealtimeGateway {
  _FakeRealtimeWorkspaceSubscription? subscription;
  String? lastWorkspaceId;
  OnlineMember? lastSelf;

  @override
  RealtimeWorkspaceSubscription subscribeWorkspace({
    required String workspaceId,
    required OnlineMember self,
  }) {
    lastWorkspaceId = workspaceId;
    lastSelf = self;
    final sub = _FakeRealtimeWorkspaceSubscription();
    subscription = sub;
    return sub;
  }
}

void main() {
  group('SyncService.applyRealtimeEvent', () {
    late AppDatabase db;
    late SyncService syncService;
    late WorkspaceRepository workspaceRepo;
    late DatabaseRepository databaseRepo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      syncService = SyncService(db: db);
      workspaceRepo = WorkspaceRepository(db: db, sync: syncService);
      databaseRepo = DatabaseRepository(db: db, sync: syncService);
    });

    tearDown(() async {
      await db.close();
    });

    test('applies remote page upsert and respects unsynced local changes',
        () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final now = DateTime.now().toUtc().toIso8601String();

      final applied = await syncService.applyRealtimeEvent(
        RealtimeTableEvent(
          table: 'pages',
          action: RealtimeEventAction.upsert,
          record: {
            'id': 'page-remote-1',
            'workspace_id': ws.id,
            'parent_id': null,
            'title': 'Dari Kolaborator',
            'content': {
              'document': {
                'type': 'page',
                'children': [
                  {
                    'type': 'paragraph',
                    'data': {
                      'delta': [
                        {'insert': 'Isi real-time'},
                      ],
                    },
                  },
                ],
              },
            },
            'is_archived': false,
            'created_at': now,
            'updated_at': now,
          },
        ),
      );
      expect(applied, isTrue);

      var pages = await workspaceRepo.watchPages(ws.id).first;
      expect(pages.length, 1);
      expect(pages.first.title, 'Dari Kolaborator');
      expect(pages.first.isSynced, isTrue);

      // Buat halaman lokal yang belum tersinkron (isSynced = false)
      final localPage = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Edit Lokal Belum Terkirim',
      );

      final overwritten = await syncService.applyRealtimeEvent(
        RealtimeTableEvent(
          table: 'pages',
          action: RealtimeEventAction.upsert,
          record: {
            'id': localPage.id,
            'workspace_id': ws.id,
            'title': 'Versi Remote Yang Harus Diabaikan',
            'content': {},
            'is_archived': false,
            'created_at': now,
            'updated_at': now,
          },
        ),
      );
      expect(overwritten, isFalse);

      pages = await workspaceRepo.watchPages(ws.id).first;
      final keptLocal = pages.firstWhere((p) => p.id == localPage.id);
      expect(keptLocal.title, 'Edit Lokal Belum Terkirim');
    });

    test('applies comment & database_row upsert and delete events', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Doc',
      );
      final database = await databaseRepo.createDatabase(
        workspaceId: ws.id,
        title: 'Tasks',
      );
      final now = DateTime.now().toUtc().toIso8601String();

      await syncService.applyRealtimeEvent(
        RealtimeTableEvent(
          table: 'page_comments',
          action: RealtimeEventAction.upsert,
          record: {
            'id': 'comment-rt-1',
            'page_id': page.id,
            'author_id': 'user-2',
            'author_email': 'budi@notify.app',
            'content': 'Komentar real-time',
            'is_resolved': false,
            'created_at': now,
            'updated_at': now,
          },
        ),
      );

      var comments = await db.select(db.pageComments).get();
      expect(comments.length, 1);
      expect(comments.first.content, 'Komentar real-time');

      await syncService.applyRealtimeEvent(
        const RealtimeTableEvent(
          table: 'page_comments',
          action: RealtimeEventAction.delete,
          record: {'id': 'comment-rt-1'},
        ),
      );
      comments = await db.select(db.pageComments).get();
      expect(comments, isEmpty);

      await syncService.applyRealtimeEvent(
        RealtimeTableEvent(
          table: 'database_rows',
          action: RealtimeEventAction.upsert,
          record: {
            'id': 'row-rt-1',
            'database_id': database.id,
            'cells': {'title': 'Baris baru dari rekan'},
            'position': 0,
            'created_at': now,
            'updated_at': now,
          },
        ),
      );

      var rows = await db.select(db.databaseRows).get();
      expect(rows.length, 1);
      expect(rows.first.cellsJson, contains('Baris baru dari rekan'));

      await syncService.applyRealtimeEvent(
        const RealtimeTableEvent(
          table: 'database_rows',
          action: RealtimeEventAction.delete,
          record: {'id': 'row-rt-1'},
        ),
      );
      rows = await db.select(db.databaseRows).get();
      expect(rows, isEmpty);
    });
  });

  group('Realtime Sync & Presence UI', () {
    testWidgets(
        'shows online collaborators on page and reloads editor on remote update',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final ws = await wsRepo.createWorkspace(
        ownerId: 'user-1',
        name: 'Tim Kolaborasi',
      );
      final page = await wsRepo.createPage(
        workspaceId: ws.id,
        title: 'Catatan Bersama',
      );
      await (db.update(db.pages)..where((t) => t.id.equals(page.id)))
          .write(const PagesCompanion(isSynced: Value(true)));

      final fakeGateway = _FakeRealtimeGateway();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            realtimeGatewayProvider.overrideWithValue(fakeGateway),
            currentUserProvider.overrideWithValue(
              const AppUser(id: 'user-1', email: 'gilang@notify.app'),
            ),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final sub = fakeGateway.subscription;
      expect(sub, isNotNull);
      expect(fakeGateway.lastWorkspaceId, ws.id);

      sub!.connectedController.add(true);
      sub.presenceController.add([
        const OnlineMember(
          userId: 'user-1',
          email: 'gilang@notify.app',
        ),
        OnlineMember(
          userId: 'user-2',
          email: 'budi@notify.app',
          pageId: page.id,
        ),
      ]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Pindah ke tab Pages lalu buka halaman Catatan Bersama untuk melihat editor & Presence
      expect(find.byTooltip('Anggota online (2)'), findsOneWidget);
      await tester.tap(find.text('Pages').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Catatan Bersama').last);
      await tester.pumpAndSettle();

      // Indikator AppBar dan banner Presence di PageEditorView tampil
      expect(find.text('2 online'), findsOneWidget);
      expect(find.textContaining('Online di halaman ini: budi'), findsOneWidget);

      // Buka sheet Anggota Online
      await tester.tap(find.text('2 online'));
      await tester.pumpAndSettle();
      expect(find.text('Anggota Online (2)'), findsOneWidget);
      expect(find.text('budi@notify.app'), findsOneWidget);
      expect(find.text('Sedang membuka: Catatan Bersama'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Simulasikan perubahan halaman dari rekan secara real-time
      final now = DateTime.now().toUtc().toIso8601String();
      final remoteContent = {
        'document': {
          'type': 'page',
          'children': [
            {
              'type': 'paragraph',
              'data': {
                'delta': [
                  {'insert': 'Teks sinkron real-time dari Budi'},
                ],
              },
            },
          ],
        },
      };

      sub.eventsController.add(
        RealtimeTableEvent(
          table: 'pages',
          action: RealtimeEventAction.upsert,
          record: {
            'id': page.id,
            'workspace_id': ws.id,
            'title': 'Catatan Bersama',
            'content': remoteContent,
            'is_archived': false,
            'created_at': page.createdAt.toIso8601String(),
            'updated_at': now,
          },
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final savedPages = await db.select(db.pages).get();
      expect(
        jsonDecode(savedPages.first.contentJson),
        equals(remoteContent),
      );
      expect(
        find.text('Teks sinkron real-time dari Budi', findRichText: true),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
