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
import 'package:notify/features/synchro/data/synchro_cloud_sync.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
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

    setUp(() {
      SynchroCloudSync.resetPendingForTest();
      db = AppDatabase(NativeDatabase.memory());
      syncService = SyncService(db: db);
      workspaceRepo = WorkspaceRepository(db: db, sync: syncService);
    });

    tearDown(() async {
      SynchroCloudSync.resetPendingForTest();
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

    test('applies comment upsert and delete events', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final page = await workspaceRepo.createPage(
        workspaceId: ws.id,
        title: 'Doc',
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
    });

    test('applies realtime upserts and cascading deletes across Synchro tables',
        () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final synchroRepo = SynchroRepository(db: db);
      final now = DateTime.now().toUtc().toIso8601String();

      // 1. Project upsert
      expect(
        await syncService.applyRealtimeEvent(
          RealtimeTableEvent(
            table: 'synchro_projects',
            action: RealtimeEventAction.upsert,
            record: {
              'id': 'proj-rt-1',
              'workspace_id': ws.id,
              'title': 'Sprint Realtime',
              'description': 'Proyek kolaborasi',
              'status': 'in_progress',
              'priority': 'high',
              'progress': 40,
              'tags_json': '["Mobile"]',
              'assignees_json': '["Budi"]',
              'due_date': now,
              'is_favorite': true,
              'created_at': now,
              'updated_at': now,
            },
          ),
        ),
        isTrue,
      );

      // 2. Task upsert (linked to project)
      expect(
        await syncService.applyRealtimeEvent(
          RealtimeTableEvent(
            table: 'synchro_tasks',
            action: RealtimeEventAction.upsert,
            record: {
              'id': 'task-rt-1',
              'workspace_id': ws.id,
              'project_id': 'proj-rt-1',
              'title': 'Implementasi Realtime',
              'description': 'Sync antar perangkat',
              'status': 'in_progress',
              'priority': 'urgent',
              'progress': 50,
              'tags_json': '["Backend"]',
              'assignees_json': '["Gilang"]',
              'due_date': now,
              'time_slot': '09:00 AM',
              'created_at': now,
              'updated_at': now,
            },
          ),
        ),
        isTrue,
      );

      // 3. Subtask, attachment, meeting, comment, activity upserts
      expect(
        await syncService.applyRealtimeEvent(
          RealtimeTableEvent(
            table: 'synchro_subtasks',
            action: RealtimeEventAction.upsert,
            record: {
              'id': 'sub-rt-1',
              'task_id': 'task-rt-1',
              'workspace_id': ws.id,
              'section_title': 'Tahap 1',
              'title': 'Aktifkan publikasi',
              'note': '',
              'is_done': true,
              'sort_order': 0,
              'created_at': now,
            },
          ),
        ),
        isTrue,
      );
      expect(
        await syncService.applyRealtimeEvent(
          RealtimeTableEvent(
            table: 'synchro_attachments',
            action: RealtimeEventAction.upsert,
            record: {
              'id': 'att-rt-1',
              'target_type': 'task',
              'target_id': 'task-rt-1',
              'workspace_id': ws.id,
              'file_name': 'spec.pdf',
              'file_size': '1.2 MB',
              'file_path': 'https://example.com/spec.pdf',
              'created_at': now,
            },
          ),
        ),
        isTrue,
      );
      expect(
        await syncService.applyRealtimeEvent(
          RealtimeTableEvent(
            table: 'synchro_meetings',
            action: RealtimeEventAction.upsert,
            record: {
              'id': 'meet-rt-1',
              'workspace_id': ws.id,
              'title': 'Daily Standup',
              'meeting_date': now,
              'time_range': '10:00 - 10:30 AM',
              'participants_json': '["Gilang","Budi"]',
              'attachment_count': 1,
              'created_at': now,
            },
          ),
        ),
        isTrue,
      );
      expect(
        await syncService.applyRealtimeEvent(
          RealtimeTableEvent(
            table: 'synchro_task_comments',
            action: RealtimeEventAction.upsert,
            record: {
              'id': 'cmt-rt-1',
              'workspace_id': ws.id,
              'target_type': 'task',
              'target_id': 'task-rt-1',
              'author_name': 'Budi',
              'author_email': 'budi@notify.app',
              'content': 'Halo @Gilang cek ini ya',
              'likes_count': 0,
              'is_liked': false,
              'created_at': now,
            },
          ),
        ),
        isTrue,
      );
      expect(
        await syncService.applyRealtimeEvent(
          RealtimeTableEvent(
            table: 'synchro_activity_logs',
            action: RealtimeEventAction.upsert,
            record: {
              'id': 'act-rt-1',
              'workspace_id': ws.id,
              'actor_name': 'Budi',
              'action_text': 'menyebut Anda di',
              'target_title': 'Implementasi Realtime',
              'target_type': 'task',
              'target_id': 'task-rt-1',
              'is_mention': true,
              'created_at': now,
            },
          ),
        ),
        isTrue,
      );

      expect((await synchroRepo.watchProjects(ws.id).first).single.title,
          'Sprint Realtime');
      expect((await synchroRepo.watchTasks(ws.id).first).single.title,
          'Implementasi Realtime');
      expect((await synchroRepo.watchSubtasks('task-rt-1').first).length, 1);
      expect((await synchroRepo.watchAttachments('task-rt-1').first).length, 1);
      expect((await synchroRepo.watchMeetings(ws.id).first).single.title,
          'Daily Standup');
      expect((await synchroRepo.watchComments('task-rt-1').first).single.content,
          'Halo @Gilang cek ini ya');
      expect((await synchroRepo.watchActivities(ws.id).first).single.isMention,
          isTrue);

      // Deleting project nullifies task.projectId without deleting task
      expect(
        await syncService.applyRealtimeEvent(
          const RealtimeTableEvent(
            table: 'synchro_projects',
            action: RealtimeEventAction.delete,
            record: {'id': 'proj-rt-1'},
          ),
        ),
        isTrue,
      );
      expect(await synchroRepo.watchProjects(ws.id).first, isEmpty);
      expect((await synchroRepo.watchTasks(ws.id).first).single.projectId,
          isNull);

      // Deleting task cascades subtasks, comments, and attachments
      expect(
        await syncService.applyRealtimeEvent(
          const RealtimeTableEvent(
            table: 'synchro_tasks',
            action: RealtimeEventAction.delete,
            record: {'id': 'task-rt-1'},
          ),
        ),
        isTrue,
      );
      expect(await synchroRepo.watchTasks(ws.id).first, isEmpty);
      expect(await synchroRepo.watchSubtasks('task-rt-1').first, isEmpty);
      expect(await synchroRepo.watchAttachments('task-rt-1').first, isEmpty);
      expect(await synchroRepo.watchComments('task-rt-1').first, isEmpty);

      // Deleting meeting and activity
      expect(
        await syncService.applyRealtimeEvent(
          const RealtimeTableEvent(
            table: 'synchro_meetings',
            action: RealtimeEventAction.delete,
            record: {'id': 'meet-rt-1'},
          ),
        ),
        isTrue,
      );
      expect(await synchroRepo.watchMeetings(ws.id).first, isEmpty);

      expect(
        await syncService.applyRealtimeEvent(
          const RealtimeTableEvent(
            table: 'synchro_activity_logs',
            action: RealtimeEventAction.delete,
            record: {'id': 'act-rt-1'},
          ),
        ),
        isTrue,
      );
      expect(await synchroRepo.watchActivities(ws.id).first, isEmpty);
    });

    test('protects locally pending Synchro rows from remote realtime overwrite',
        () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final synchroRepo = SynchroRepository(db: db);
      final now = DateTime.now().toUtc().toIso8601String();

      final localTask = await synchroRepo.createTask(
        workspaceId: ws.id,
        title: 'Versi Lokal Belum Terkirim',
        dueDate: DateTime.now(),
        actorName: 'Gilang',
      );
      SynchroCloudSync.markPendingUpsertForTest('synchro_tasks', localTask.id);

      final overwritten = await syncService.applyRealtimeEvent(
        RealtimeTableEvent(
          table: 'synchro_tasks',
          action: RealtimeEventAction.upsert,
          record: {
            'id': localTask.id,
            'workspace_id': ws.id,
            'title': 'Versi Remote Stale',
            'status': 'done',
            'priority': 'low',
            'progress': 100,
            'due_date': now,
            'created_at': now,
            'updated_at': now,
          },
        ),
      );
      expect(overwritten, isFalse);
      expect(
        (await synchroRepo.watchTasks(ws.id).first).single.title,
        'Versi Lokal Belum Terkirim',
      );

      final deleted = await syncService.applyRealtimeEvent(
        RealtimeTableEvent(
          table: 'synchro_tasks',
          action: RealtimeEventAction.delete,
          record: {'id': localTask.id},
        ),
      );
      expect(deleted, isFalse);
      expect((await synchroRepo.watchTasks(ws.id).first).length, 1);
    });

    test('preserves local isLiked and handles synchro_comment_likes per user',
        () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final synchroRepo = SynchroRepository(db: db);
      final now = DateTime.now().toUtc().toIso8601String();

      await syncService.applyRealtimeEvent(
        RealtimeTableEvent(
          table: 'synchro_task_comments',
          action: RealtimeEventAction.upsert,
          record: {
            'id': 'cmt-like-1',
            'workspace_id': ws.id,
            'target_type': 'task',
            'target_id': 'task-1',
            'author_name': 'Budi',
            'author_email': 'budi@notify.app',
            'content': 'Mantap!',
            'likes_count': 0,
            'is_liked': false,
            'created_at': now,
          },
        ),
        currentUserId: 'user-1',
      );

      // Current user likes comment from another device
      expect(
        await syncService.applyRealtimeEvent(
          const RealtimeTableEvent(
            table: 'synchro_comment_likes',
            action: RealtimeEventAction.upsert,
            record: {
              'comment_id': 'cmt-like-1',
              'user_id': 'user-1',
            },
          ),
          currentUserId: 'user-1',
        ),
        isTrue,
      );
      var cmt = (await synchroRepo.watchComments('task-1').first).single;
      expect(cmt.isLiked, isTrue);
      expect(cmt.likesCount, 1);

      // Another user likes -> comment row updates likes_count to 2, local isLiked stays true
      expect(
        await syncService.applyRealtimeEvent(
          RealtimeTableEvent(
            table: 'synchro_task_comments',
            action: RealtimeEventAction.upsert,
            record: {
              'id': 'cmt-like-1',
              'workspace_id': ws.id,
              'target_type': 'task',
              'target_id': 'task-1',
              'author_name': 'Budi',
              'author_email': 'budi@notify.app',
              'content': 'Mantap!',
              'likes_count': 2,
              'is_liked': false,
              'created_at': now,
            },
          ),
          currentUserId: 'user-1',
        ),
        isTrue,
      );
      cmt = (await synchroRepo.watchComments('task-1').first).single;
      expect(cmt.isLiked, isTrue);
      expect(cmt.likesCount, 2);

      // Another user's synchro_comment_likes delete does NOT toggle user-1's isLiked
      expect(
        await syncService.applyRealtimeEvent(
          const RealtimeTableEvent(
            table: 'synchro_comment_likes',
            action: RealtimeEventAction.delete,
            record: {
              'comment_id': 'cmt-like-1',
              'user_id': 'user-2',
            },
          ),
          currentUserId: 'user-1',
        ),
        isFalse,
      );
      cmt = (await synchroRepo.watchComments('task-1').first).single;
      expect(cmt.isLiked, isTrue);

      // Current user unlikes from another device
      expect(
        await syncService.applyRealtimeEvent(
          const RealtimeTableEvent(
            table: 'synchro_comment_likes',
            action: RealtimeEventAction.delete,
            record: {
              'comment_id': 'cmt-like-1',
              'user_id': 'user-1',
            },
          ),
          currentUserId: 'user-1',
        ),
        isTrue,
      );
      cmt = (await synchroRepo.watchComments('task-1').first).single;
      expect(cmt.isLiked, isFalse);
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

      // Indikator Anggota online di HomeHeader tampil & sheet menampilkan daftar anggota
      expect(find.byTooltip('Anggota online (2)'), findsOneWidget);
      await tester.tap(find.byTooltip('Anggota online (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Realtime Terhubung (2 online)'), findsOneWidget);
      expect(find.text('budi@notify.app'), findsOneWidget);
      expect(find.text('Aktif di workspace'), findsWidgets);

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

      // Simulasikan task Synchro baru yang dibuat rekan tim secara real-time
      sub.eventsController.add(
        RealtimeTableEvent(
          table: 'synchro_tasks',
          action: RealtimeEventAction.upsert,
          record: {
            'id': 'task-live-1',
            'workspace_id': ws.id,
            'title': 'Tugas Live dari Rekan',
            'description': 'Muncul otomatis tanpa refresh',
            'status': 'todo',
            'priority': 'high',
            'progress': 0,
            'tags_json': '[]',
            'assignees_json': '["Budi"]',
            'due_date': now,
            'created_at': now,
            'updated_at': now,
          },
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final savedTasks = await tester.runAsync(
        () => db.select(db.synchroTasks).get(),
      );
      expect(
        savedTasks?.any((t) => t.title == 'Tugas Live dari Rekan'),
        isTrue,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
