import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/realtime_models.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/application/workspace_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

void main() {
  late AppDatabase db;
  late SyncService sync;
  late WorkspaceRepository wsRepo;
  late WorkspaceService wsService;
  late SynchroRepository synchroRepo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    sync = SyncService(db: db);
    wsRepo = WorkspaceRepository(db: db, sync: sync);
    wsService = WorkspaceService(wsRepo);
    synchroRepo = SynchroRepository(db: db);
  });

  tearDown(() async {
    await db.close();
  });

  test('adoptGuestData memindahkan semua tabel Synchro ke workspace akun',
      () async {
    final guestWs = await wsRepo.ensureDefaultWorkspace(guestOwnerId);
    final project = await synchroRepo.createProject(
      workspaceId: guestWs.id,
      title: 'Proyek Tamu',
      actorName: 'Gilang',
    );
    final task = await synchroRepo.createTask(
      workspaceId: guestWs.id,
      projectId: project.id,
      title: 'Task Tamu',
      actorName: 'Gilang',
    );
    await synchroRepo.addSubtask(
      taskId: task.id,
      workspaceId: guestWs.id,
      title: 'Subtask Tamu',
    );
    await synchroRepo.createMeeting(
      workspaceId: guestWs.id,
      title: 'Meeting Tamu',
      meetingDate: DateTime.now(),
      timeRange: '10:00 AM',
      actorName: 'Gilang',
    );
    await synchroRepo.addComment(
      workspaceId: guestWs.id,
      targetType: 'task',
      targetId: task.id,
      targetTitle: task.title,
      authorName: 'Gilang',
      authorEmail: 'g@notify.app',
      content: 'Halo',
      attachmentName: 'spec.md',
      attachmentSize: '2 KB',
      attachmentPath: '/tmp/spec.md',
    );

    final cloudWs = await wsRepo.createWorkspace(
      ownerId: 'user-1',
      ownerEmail: 'user1@notify.app',
      name: 'Cloud Workspace',
    );

    await wsRepo.adoptGuestData('user-1', ownerEmail: 'user1@notify.app');

    expect(
      (await synchroRepo.watchProjects(cloudWs.id).first).map((p) => p.title),
      ['Proyek Tamu'],
    );
    expect(
      (await synchroRepo.watchTasks(cloudWs.id).first).map((t) => t.title),
      ['Task Tamu'],
    );
    expect(
      (await synchroRepo.watchMeetings(cloudWs.id).first).map((m) => m.title),
      ['Meeting Tamu'],
    );
    final attachments = await synchroRepo.watchAttachments(task.id).first;
    expect(attachments.single.workspaceId, cloudWs.id);
    expect(attachments.single.filePath, '/tmp/spec.md');
  });

  test('inviteMember pada email existing mengembalikan role terbaru', () async {
    final ws = await wsRepo.createWorkspace(
      ownerId: 'user-1',
      ownerEmail: 'owner@notify.app',
      name: 'Tim',
    );
    await wsRepo.inviteMember(
      workspaceId: ws.id,
      email: 'member@notify.app',
      role: WorkspaceRole.viewer,
    );
    final updated = await wsRepo.inviteMember(
      workspaceId: ws.id,
      email: 'member@notify.app',
      role: WorkspaceRole.admin,
    );
    expect(updated.role, WorkspaceRole.admin);
    expect(updated.isSynced, isFalse);
  });

  test('buildPageTree aman terhadap siklus parentId', () {
    final now = DateTime.now().toUtc();
    final pages = [
      PageNode(
        id: 'a',
        workspaceId: 'ws',
        parentId: 'b',
        title: 'A',
        createdAt: now,
        updatedAt: now,
      ),
      PageNode(
        id: 'b',
        workspaceId: 'ws',
        parentId: 'a',
        title: 'B',
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final tree = wsService.buildPageTree(pages);
    expect(tree, isNotEmpty);
    final allIds = <String>{};
    void collect(List<PageTreeEntry> entries) {
      for (final e in entries) {
        allIds.add(e.page.id);
        collect(e.children);
      }
    }

    collect(tree);
    expect(allIds, {'a', 'b'});
  });

  test(
      'updateTask reset progress 100->0 saat done->todo, deleteSubtask terakhir reset ke 0, dan deleteProject unparent task',
      () async {
    final ws = await wsRepo.ensureDefaultWorkspace('user-1');
    final project = await synchroRepo.createProject(
      workspaceId: ws.id,
      title: 'Proj',
      actorName: 'Gilang',
    );
    final task = await synchroRepo.createTask(
      workspaceId: ws.id,
      projectId: project.id,
      title: 'Task',
      status: SynchroTaskStatus.done,
      actorName: 'Gilang',
    );
    expect(task.progress, 100);

    await synchroRepo.updateTask(id: task.id, status: SynchroTaskStatus.todo);
    var saved = (await synchroRepo.watchTasks(ws.id).first).single;
    expect(saved.progress, 0);

    await synchroRepo.addSubtask(
      taskId: task.id,
      workspaceId: ws.id,
      title: 'Satu-satunya subtask',
    );
    final sub = (await synchroRepo.watchSubtasks(task.id).first).single;
    await synchroRepo.toggleSubtask(sub);
    saved = (await synchroRepo.watchTasks(ws.id).first).single;
    expect(saved.progress, 100);

    await synchroRepo.deleteSubtask(sub);
    saved = (await synchroRepo.watchTasks(ws.id).first).single;
    expect(saved.progress, 0);

    await synchroRepo.addAttachment(
      targetType: 'project',
      targetId: project.id,
      workspaceId: ws.id,
      fileName: 'brief.pdf',
      fileSize: '10 KB',
    );
    await synchroRepo.deleteProject(project.id);
    saved = (await synchroRepo.watchTasks(ws.id).first).single;
    expect(saved.projectId, isNull);
    expect(await synchroRepo.watchAttachments(project.id).first, isEmpty);
  });

  test('realtime delete halaman menghapus komentar/versi dan memutus parentId anak',
      () async {
    final ws = await wsRepo.ensureDefaultWorkspace('user-1');
    final parent = await wsRepo.createPage(workspaceId: ws.id, title: 'Parent');
    final child = await wsRepo.createPage(
      workspaceId: ws.id,
      parentId: parent.id,
      title: 'Child',
    );
    await (db.update(db.pages)..where((t) => t.id.equals(parent.id)))
        .write(const PagesCompanion(isSynced: Value(true)));
    await db.into(db.pageComments).insert(
          PageCommentsCompanion.insert(
            id: 'c-1',
            pageId: parent.id,
            authorEmail: 'a@b.com',
            content: 'Komentar',
            createdAt: DateTime.now().toUtc(),
            updatedAt: DateTime.now().toUtc(),
            isSynced: const Value(true),
          ),
        );

    final deleted = await sync.applyRealtimeEvent(
      RealtimeTableEvent(
        table: 'pages',
        action: RealtimeEventAction.delete,
        record: {'id': parent.id},
      ),
    );
    expect(deleted, isTrue);
    expect(await db.select(db.pageComments).get(), isEmpty);
    final updatedChild = (await (db.select(db.pages)
          ..where((t) => t.id.equals(child.id)))
        .getSingle());
    expect(updatedChild.parentId, isNull);
  });

  test('todayActivitiesProvider memperbarui hasil saat meeting diedit',
      () async {
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    final sub = container.listen(todayActivitiesProvider, (_, _) {});
    addTearDown(sub.close);

    final ws = await container.read(activeWorkspaceProvider.future);
    final meeting = await synchroRepo.createMeeting(
      workspaceId: ws.id,
      title: 'Standup Awal',
      meetingDate: DateTime.now(),
      timeRange: '09:00 AM',
      actorName: 'Gilang',
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final first = await container.read(todayActivitiesProvider.future);
    expect(first.items.map((e) => e.title), contains('Standup Awal'));

    await synchroRepo.updateMeeting(id: meeting.id, title: 'Standup Diubah');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final second = await container.read(todayActivitiesProvider.future);
    expect(second.items.map((e) => e.title), contains('Standup Diubah'));
  });
}
