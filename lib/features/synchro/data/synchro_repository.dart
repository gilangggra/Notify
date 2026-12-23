import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Repositori lokal-pertama (Drift) untuk seluruh fungsionalitas manajemen proyek & tugas Synchro
/// (Proyek, Tugas, Rapat, Komentar ber-`@mention` & Like/Lampiran, serta Log Aktivitas).
class SynchroRepository {
  SynchroRepository({
    required this._db,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  List<String> _decodeStringList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList();
      }
    } catch (_) {}
    return const [];
  }

  SynchroProjectModel _mapProject(SynchroProject row) => SynchroProjectModel(
        id: row.id,
        workspaceId: row.workspaceId,
        title: row.title,
        description: row.description,
        status: SynchroTaskStatus.fromValue(row.status),
        priority: SynchroPriority.fromValue(row.priority),
        progress: row.progress.clamp(0, 100),
        tags: _decodeStringList(row.tagsJson),
        assignees: _decodeStringList(row.assigneesJson),
        dueDate: row.dueDate,
        isFavorite: row.isFavorite,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  SynchroTaskModel _mapTask(SynchroTask row) => SynchroTaskModel(
        id: row.id,
        workspaceId: row.workspaceId,
        projectId: row.projectId,
        title: row.title,
        description: row.description,
        status: SynchroTaskStatus.fromValue(row.status),
        priority: SynchroPriority.fromValue(row.priority),
        progress: row.progress.clamp(0, 100),
        tags: _decodeStringList(row.tagsJson),
        assignees: _decodeStringList(row.assigneesJson),
        dueDate: row.dueDate,
        timeSlot: row.timeSlot,
        attachmentName: row.attachmentName,
        attachmentSize: row.attachmentSize,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  SynchroMeetingModel _mapMeeting(SynchroMeeting row) => SynchroMeetingModel(
        id: row.id,
        workspaceId: row.workspaceId,
        title: row.title,
        meetingDate: row.meetingDate,
        timeRange: row.timeRange,
        participants: _decodeStringList(row.participantsJson),
        attachmentCount: row.attachmentCount,
        createdAt: row.createdAt,
      );

  SynchroCommentModel _mapComment(SynchroTaskComment row) =>
      SynchroCommentModel(
        id: row.id,
        workspaceId: row.workspaceId,
        targetType: row.targetType,
        targetId: row.targetId,
        parentCommentId: row.parentCommentId,
        authorName: row.authorName,
        authorEmail: row.authorEmail,
        content: row.content,
        attachmentName: row.attachmentName,
        attachmentSize: row.attachmentSize,
        likesCount: row.likesCount,
        isLiked: row.isLiked,
        createdAt: row.createdAt,
      );

  SynchroActivityModel _mapActivity(SynchroActivityLog row) =>
      SynchroActivityModel(
        id: row.id,
        workspaceId: row.workspaceId,
        actorName: row.actorName,
        actionText: row.actionText,
        targetTitle: row.targetTitle,
        targetType: row.targetType,
        targetId: row.targetId,
        isMention: row.isMention,
        createdAt: row.createdAt,
      );

  SynchroSubtaskModel _mapSubtask(SynchroSubtask row) => SynchroSubtaskModel(
        id: row.id,
        taskId: row.taskId,
        workspaceId: row.workspaceId,
        sectionTitle: row.sectionTitle,
        title: row.title,
        note: row.note,
        isDone: row.isDone,
        sortOrder: row.sortOrder,
        createdAt: row.createdAt,
      );

  SynchroAttachmentModel _mapAttachment(SynchroAttachment row) =>
      SynchroAttachmentModel(
        id: row.id,
        targetType: row.targetType,
        targetId: row.targetId,
        workspaceId: row.workspaceId,
        fileName: row.fileName,
        fileSize: row.fileSize,
        filePath: row.filePath,
        createdAt: row.createdAt,
      );

  Stream<List<SynchroProjectModel>> watchProjects(String workspaceId) {
    final q = _db.select(_db.synchroProjects)
      ..where((t) => t.workspaceId.equals(workspaceId))
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    return q.watch().map((rows) => rows.map(_mapProject).toList());
  }

  Stream<List<SynchroTaskModel>> watchTasks(String workspaceId) {
    final q = _db.select(_db.synchroTasks)
      ..where((t) => t.workspaceId.equals(workspaceId))
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    return q.watch().map((rows) => rows.map(_mapTask).toList());
  }

  Stream<List<SynchroMeetingModel>> watchMeetings(String workspaceId) {
    final q = _db.select(_db.synchroMeetings)
      ..where((t) => t.workspaceId.equals(workspaceId))
      ..orderBy([(t) => OrderingTerm.asc(t.meetingDate)]);
    return q.watch().map((rows) => rows.map(_mapMeeting).toList());
  }

  Stream<List<SynchroCommentModel>> watchComments(String targetId) {
    final q = _db.select(_db.synchroTaskComments)
      ..where((t) => t.targetId.equals(targetId))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    return q.watch().map((rows) => rows.map(_mapComment).toList());
  }

  Stream<List<SynchroActivityModel>> watchActivities(String workspaceId) {
    final q = _db.select(_db.synchroActivityLogs)
      ..where((t) => t.workspaceId.equals(workspaceId))
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
      ..limit(30);
    return q.watch().map((rows) => rows.map(_mapActivity).toList());
  }

  Stream<List<SynchroSubtaskModel>> watchSubtasks(String taskId) {
    final q = _db.select(_db.synchroSubtasks)
      ..where((t) => t.taskId.equals(taskId))
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.createdAt),
      ]);
    return q.watch().map((rows) => rows.map(_mapSubtask).toList());
  }

  Stream<List<SynchroAttachmentModel>> watchAttachments(String targetId) {
    final q = _db.select(_db.synchroAttachments)
      ..where((t) => t.targetId.equals(targetId))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    return q.watch().map((rows) => rows.map(_mapAttachment).toList());
  }

  Stream<Map<String, int>> watchWorkspaceCommentCounts(String workspaceId) {
    final q = _db.select(_db.synchroTaskComments)
      ..where((t) => t.workspaceId.equals(workspaceId));
    return q.watch().map((rows) {
      final counts = <String, int>{};
      for (final row in rows) {
        counts[row.targetId] = (counts[row.targetId] ?? 0) + 1;
      }
      return counts;
    });
  }

  Stream<Map<String, int>> watchWorkspaceAttachmentCounts(String workspaceId) {
    final q = _db.select(_db.synchroAttachments)
      ..where((t) => t.workspaceId.equals(workspaceId));
    return q.watch().map((rows) {
      final counts = <String, int>{};
      for (final row in rows) {
        counts[row.targetId] = (counts[row.targetId] ?? 0) + 1;
      }
      return counts;
    });
  }

  Future<SynchroProjectModel> createProject({
    required String workspaceId,
    required String title,
    String description = '',
    SynchroTaskStatus status = SynchroTaskStatus.inProgress,
    SynchroPriority priority = SynchroPriority.medium,
    int progress = 0,
    List<String> tags = const ['Product'],
    List<String> assignees = const [],
    DateTime? dueDate,
    required String actorName,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw const FormatException('Judul proyek tidak boleh kosong.');
    }
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final due = dueDate ?? now.add(const Duration(days: 7));

    await _db.into(_db.synchroProjects).insert(
          SynchroProjectsCompanion.insert(
            id: id,
            workspaceId: workspaceId,
            title: cleanTitle,
            description: Value(description.trim()),
            status: Value(status.value),
            priority: Value(priority.value),
            progress: Value(progress.clamp(0, 100)),
            tagsJson: Value(jsonEncode(tags)),
            assigneesJson: Value(jsonEncode(assignees)),
            dueDate: due,
            createdAt: now,
            updatedAt: now,
          ),
        );

    await logActivity(
      workspaceId: workspaceId,
      actorName: actorName,
      actionText: 'created new project',
      targetTitle: cleanTitle,
      targetType: 'project',
      targetId: id,
    );

    return SynchroProjectModel(
      id: id,
      workspaceId: workspaceId,
      title: cleanTitle,
      description: description.trim(),
      status: status,
      priority: priority,
      progress: progress.clamp(0, 100),
      tags: tags,
      assignees: assignees,
      dueDate: due,
      isFavorite: false,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> updateProject({
    required String id,
    String? title,
    String? description,
    SynchroTaskStatus? status,
    SynchroPriority? priority,
    int? progress,
    List<String>? tags,
    List<String>? assignees,
    DateTime? dueDate,
    bool? isFavorite,
  }) async {
    await (_db.update(_db.synchroProjects)..where((t) => t.id.equals(id))).write(
      SynchroProjectsCompanion(
        title: title != null ? Value(title.trim()) : const Value.absent(),
        description: description != null
            ? Value(description.trim())
            : const Value.absent(),
        status: status != null ? Value(status.value) : const Value.absent(),
        priority:
            priority != null ? Value(priority.value) : const Value.absent(),
        progress: progress != null
            ? Value(progress.clamp(0, 100))
            : const Value.absent(),
        tagsJson: tags != null ? Value(jsonEncode(tags)) : const Value.absent(),
        assigneesJson: assignees != null
            ? Value(jsonEncode(assignees))
            : const Value.absent(),
        dueDate: dueDate != null ? Value(dueDate) : const Value.absent(),
        isFavorite:
            isFavorite != null ? Value(isFavorite) : const Value.absent(),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> deleteProject(String id) async {
    await (_db.delete(_db.synchroProjects)..where((t) => t.id.equals(id))).go();
    await (_db.delete(_db.synchroTaskComments)
          ..where((t) => t.targetId.equals(id)))
        .go();
  }

  Future<SynchroTaskModel> createTask({
    required String workspaceId,
    String? projectId,
    required String title,
    String description = '',
    SynchroTaskStatus status = SynchroTaskStatus.todo,
    SynchroPriority priority = SynchroPriority.medium,
    int progress = 0,
    List<String> tags = const ['Task'],
    List<String> assignees = const [],
    DateTime? dueDate,
    String? timeSlot,
    String? attachmentName,
    String? attachmentSize,
    required String actorName,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw const FormatException('Judul tugas tidak boleh kosong.');
    }
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final due = dueDate ?? now;
    final effectiveProgress =
        status == SynchroTaskStatus.done ? 100 : progress.clamp(0, 100);

    await _db.into(_db.synchroTasks).insert(
          SynchroTasksCompanion.insert(
            id: id,
            workspaceId: workspaceId,
            projectId: Value(projectId),
            title: cleanTitle,
            description: Value(description.trim()),
            status: Value(status.value),
            priority: Value(priority.value),
            progress: Value(effectiveProgress),
            tagsJson: Value(jsonEncode(tags)),
            assigneesJson: Value(jsonEncode(assignees)),
            dueDate: due,
            timeSlot: Value(timeSlot),
            attachmentName: Value(attachmentName),
            attachmentSize: Value(attachmentSize),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await logActivity(
      workspaceId: workspaceId,
      actorName: actorName,
      actionText: 'created task',
      targetTitle: cleanTitle,
      targetType: 'task',
      targetId: id,
    );

    return SynchroTaskModel(
      id: id,
      workspaceId: workspaceId,
      projectId: projectId,
      title: cleanTitle,
      description: description.trim(),
      status: status,
      priority: priority,
      progress: effectiveProgress,
      tags: tags,
      assignees: assignees,
      dueDate: due,
      timeSlot: timeSlot,
      attachmentName: attachmentName,
      attachmentSize: attachmentSize,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> updateTask({
    required String id,
    String? title,
    String? description,
    SynchroTaskStatus? status,
    SynchroPriority? priority,
    int? progress,
    List<String>? tags,
    List<String>? assignees,
    DateTime? dueDate,
    String? timeSlot,
    bool clearTimeSlot = false,
    String? workspaceId,
    String? actorName,
    String? taskTitleForLog,
  }) async {
    final effectiveProgress = status == SynchroTaskStatus.done
        ? 100
        : (status == SynchroTaskStatus.todo && progress == 100 ? 0 : progress);

    await (_db.update(_db.synchroTasks)..where((t) => t.id.equals(id))).write(
      SynchroTasksCompanion(
        title: title != null ? Value(title.trim()) : const Value.absent(),
        description: description != null
            ? Value(description.trim())
            : const Value.absent(),
        status: status != null ? Value(status.value) : const Value.absent(),
        priority:
            priority != null ? Value(priority.value) : const Value.absent(),
        progress: effectiveProgress != null
            ? Value(effectiveProgress.clamp(0, 100))
            : const Value.absent(),
        tagsJson: tags != null ? Value(jsonEncode(tags)) : const Value.absent(),
        assigneesJson: assignees != null
            ? Value(jsonEncode(assignees))
            : const Value.absent(),
        dueDate: dueDate != null ? Value(dueDate) : const Value.absent(),
        timeSlot: clearTimeSlot
            ? const Value(null)
            : (timeSlot != null ? Value(timeSlot) : const Value.absent()),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );

    if (status == SynchroTaskStatus.done &&
        workspaceId != null &&
        actorName != null &&
        taskTitleForLog != null) {
      await logActivity(
        workspaceId: workspaceId,
        actorName: actorName,
        actionText: 'marked as complete',
        targetTitle: taskTitleForLog,
        targetType: 'task',
        targetId: id,
      );
    }
  }

  Future<void> deleteTask(String id) async {
    await (_db.delete(_db.synchroTasks)..where((t) => t.id.equals(id))).go();
    await (_db.delete(_db.synchroTaskComments)
          ..where((t) => t.targetId.equals(id)))
        .go();
    await (_db.delete(_db.synchroSubtasks)..where((t) => t.taskId.equals(id)))
        .go();
    await (_db.delete(_db.synchroAttachments)
          ..where((t) => t.targetId.equals(id)))
        .go();
  }

  Future<void> addSubtask({
    required String taskId,
    required String workspaceId,
    required String title,
    String sectionTitle = 'Our Design Process',
    String note = '',
    int sortOrder = 0,
  }) async {
    final clean = title.trim();
    if (clean.isEmpty) {
      throw const FormatException('Judul subtask tidak boleh kosong.');
    }
    await _db.into(_db.synchroSubtasks).insert(
          SynchroSubtasksCompanion.insert(
            id: _uuid.v4(),
            taskId: taskId,
            workspaceId: workspaceId,
            sectionTitle: Value(
              sectionTitle.trim().isEmpty
                  ? 'Our Design Process'
                  : sectionTitle.trim(),
            ),
            title: clean,
            note: Value(note.trim()),
            sortOrder: Value(sortOrder),
            createdAt: DateTime.now().toUtc(),
          ),
        );
    await _recomputeTaskProgressFromSubtasks(taskId);
  }

  Future<void> toggleSubtask(SynchroSubtaskModel subtask) async {
    await (_db.update(_db.synchroSubtasks)
          ..where((t) => t.id.equals(subtask.id)))
        .write(SynchroSubtasksCompanion(isDone: Value(!subtask.isDone)));
    await _recomputeTaskProgressFromSubtasks(subtask.taskId);
  }

  Future<void> deleteSubtask(SynchroSubtaskModel subtask) async {
    await (_db.delete(_db.synchroSubtasks)
          ..where((t) => t.id.equals(subtask.id)))
        .go();
    await _recomputeTaskProgressFromSubtasks(subtask.taskId);
  }

  Future<void> updateSubtask({
    required String id,
    String? title,
    String? note,
    String? sectionTitle,
  }) async {
    final cleanTitle = title?.trim();
    if (cleanTitle != null && cleanTitle.isEmpty) {
      throw const FormatException('Judul subtask tidak boleh kosong.');
    }
    await (_db.update(_db.synchroSubtasks)..where((t) => t.id.equals(id)))
        .write(
      SynchroSubtasksCompanion(
        title: cleanTitle != null ? Value(cleanTitle) : const Value.absent(),
        note: note != null ? Value(note.trim()) : const Value.absent(),
        sectionTitle: sectionTitle != null && sectionTitle.trim().isNotEmpty
            ? Value(sectionTitle.trim())
            : const Value.absent(),
      ),
    );
  }

  Future<void> _recomputeTaskProgressFromSubtasks(String taskId) async {
    final items = await (_db.select(_db.synchroSubtasks)
          ..where((t) => t.taskId.equals(taskId)))
        .get();
    if (items.isEmpty) return;
    final doneCount = items.where((item) => item.isDone).length;
    final pct = ((doneCount / items.length) * 100).round().clamp(0, 100);
    await (_db.update(_db.synchroTasks)..where((t) => t.id.equals(taskId)))
        .write(
      SynchroTasksCompanion(
        progress: Value(pct),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> addAttachment({
    required String targetType,
    required String targetId,
    required String workspaceId,
    required String fileName,
    required String fileSize,
    String? filePath,
  }) async {
    final cleanName = fileName.trim();
    if (cleanName.isEmpty) return;
    await _db.into(_db.synchroAttachments).insert(
          SynchroAttachmentsCompanion.insert(
            id: _uuid.v4(),
            targetType: targetType,
            targetId: targetId,
            workspaceId: workspaceId,
            fileName: cleanName,
            fileSize: fileSize,
            filePath: Value(filePath),
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<void> deleteAttachment(String id) async {
    await (_db.delete(_db.synchroAttachments)..where((t) => t.id.equals(id)))
        .go();
  }

  Future<SynchroMeetingModel> createMeeting({
    required String workspaceId,
    required String title,
    required DateTime meetingDate,
    required String timeRange,
    List<String> participants = const [],
    required String actorName,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw const FormatException('Judul meeting tidak boleh kosong.');
    }
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await _db.into(_db.synchroMeetings).insert(
          SynchroMeetingsCompanion.insert(
            id: id,
            workspaceId: workspaceId,
            title: cleanTitle,
            meetingDate: meetingDate,
            timeRange: timeRange.trim().isEmpty ? '01:00 PM' : timeRange.trim(),
            participantsJson: Value(jsonEncode(participants)),
            createdAt: now,
          ),
        );

    await logActivity(
      workspaceId: workspaceId,
      actorName: actorName,
      actionText: 'scheduled meeting',
      targetTitle: cleanTitle,
      targetType: 'meeting',
      targetId: id,
    );

    return SynchroMeetingModel(
      id: id,
      workspaceId: workspaceId,
      title: cleanTitle,
      meetingDate: meetingDate,
      timeRange: timeRange.trim().isEmpty ? '01:00 PM' : timeRange.trim(),
      participants: participants,
      attachmentCount: 0,
      createdAt: now,
    );
  }

  Future<void> deleteMeeting(String id) async {
    await (_db.delete(_db.synchroMeetings)..where((t) => t.id.equals(id))).go();
  }

  Future<void> updateMeeting({
    required String id,
    String? title,
    DateTime? meetingDate,
    String? timeRange,
    List<String>? participants,
  }) async {
    final cleanTitle = title?.trim();
    if (cleanTitle != null && cleanTitle.isEmpty) {
      throw const FormatException('Judul meeting tidak boleh kosong.');
    }
    await (_db.update(_db.synchroMeetings)..where((t) => t.id.equals(id)))
        .write(
      SynchroMeetingsCompanion(
        title: cleanTitle != null ? Value(cleanTitle) : const Value.absent(),
        meetingDate:
            meetingDate != null ? Value(meetingDate) : const Value.absent(),
        timeRange: timeRange != null && timeRange.trim().isNotEmpty
            ? Value(timeRange.trim())
            : const Value.absent(),
        participantsJson: participants != null
            ? Value(jsonEncode(participants))
            : const Value.absent(),
      ),
    );
  }

  Future<void> addComment({
    required String workspaceId,
    required String targetType,
    required String targetId,
    required String targetTitle,
    String? parentCommentId,
    required String authorName,
    required String authorEmail,
    required String content,
    String? attachmentName,
    String? attachmentSize,
  }) async {
    final clean = content.trim();
    if (clean.isEmpty && attachmentName == null) {
      throw const FormatException('Komentar tidak boleh kosong.');
    }
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await _db.into(_db.synchroTaskComments).insert(
          SynchroTaskCommentsCompanion.insert(
            id: id,
            workspaceId: workspaceId,
            targetType: targetType,
            targetId: targetId,
            parentCommentId: Value(parentCommentId),
            authorName: authorName,
            authorEmail: authorEmail,
            content: clean.isEmpty ? 'Melampirkan file' : clean,
            attachmentName: Value(attachmentName),
            attachmentSize: Value(attachmentSize),
            createdAt: now,
          ),
        );

    if (attachmentName != null && attachmentName.trim().isNotEmpty) {
      await _db.into(_db.synchroAttachments).insert(
            SynchroAttachmentsCompanion.insert(
              id: _uuid.v4(),
              targetType: targetType,
              targetId: targetId,
              workspaceId: workspaceId,
              fileName: attachmentName.trim(),
              fileSize: attachmentSize ?? '',
              createdAt: now,
            ),
          );
    }

    final hasMention = clean.contains('@');
    await logActivity(
      workspaceId: workspaceId,
      actorName: authorName,
      actionText: hasMention ? 'mentioned in comment on' : 'commented on',
      targetTitle: targetTitle,
      targetType: targetType,
      targetId: targetId,
      isMention: hasMention,
    );
  }

  Future<void> toggleCommentLike(SynchroCommentModel comment) async {
    final nextLiked = !comment.isLiked;
    final nextCount =
        nextLiked ? comment.likesCount + 1 : (comment.likesCount - 1).clamp(0, 999);
    await (_db.update(_db.synchroTaskComments)
          ..where((t) => t.id.equals(comment.id)))
        .write(
      SynchroTaskCommentsCompanion(
        isLiked: Value(nextLiked),
        likesCount: Value(nextCount),
      ),
    );
  }

  Future<void> deleteComment(String id) async {
    await (_db.delete(_db.synchroTaskComments)
          ..where((t) => t.id.equals(id) | t.parentCommentId.equals(id)))
        .go();
  }

  Future<void> logActivity({
    required String workspaceId,
    required String actorName,
    required String actionText,
    required String targetTitle,
    required String targetType,
    required String targetId,
    bool isMention = false,
  }) async {
    await _db.into(_db.synchroActivityLogs).insert(
          SynchroActivityLogsCompanion.insert(
            id: _uuid.v4(),
            workspaceId: workspaceId,
            actorName: actorName,
            actionText: actionText,
            targetTitle: targetTitle,
            targetType: targetType,
            targetId: targetId,
            isMention: Value(isMention),
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }
}

final synchroRepositoryProvider = Provider<SynchroRepository>((ref) {
  return SynchroRepository(db: ref.watch(appDatabaseProvider));
});

final synchroProjectsProvider = StreamProvider<List<SynchroProjectModel>>((ref) {
  final wsAsync = ref.watch(activeWorkspaceProvider);
  final ws = wsAsync.value;
  if (ws == null) return const Stream.empty();
  return ref.watch(synchroRepositoryProvider).watchProjects(ws.id);
});

final synchroTasksProvider = StreamProvider<List<SynchroTaskModel>>((ref) {
  final ws = ref.watch(activeWorkspaceProvider).value;
  if (ws == null) return const Stream.empty();
  return ref.watch(synchroRepositoryProvider).watchTasks(ws.id);
});

final synchroMeetingsProvider = StreamProvider<List<SynchroMeetingModel>>((ref) {
  final ws = ref.watch(activeWorkspaceProvider).value;
  if (ws == null) return const Stream.empty();
  return ref.watch(synchroRepositoryProvider).watchMeetings(ws.id);
});

final synchroTargetCommentsProvider =
    StreamProvider.family<List<SynchroCommentModel>, String>((ref, targetId) {
  return ref.watch(synchroRepositoryProvider).watchComments(targetId);
});

final synchroActivitiesProvider =
    StreamProvider<List<SynchroActivityModel>>((ref) {
  final ws = ref.watch(activeWorkspaceProvider).value;
  if (ws == null) return const Stream.empty();
  return ref.watch(synchroRepositoryProvider).watchActivities(ws.id);
});

final synchroSubtasksProvider =
    StreamProvider.family<List<SynchroSubtaskModel>, String>((ref, taskId) {
  return ref.watch(synchroRepositoryProvider).watchSubtasks(taskId);
});

final synchroAttachmentsProvider =
    StreamProvider.family<List<SynchroAttachmentModel>, String>((ref, targetId) {
  return ref.watch(synchroRepositoryProvider).watchAttachments(targetId);
});

final synchroCommentCountsProvider = StreamProvider<Map<String, int>>((ref) {
  final ws = ref.watch(activeWorkspaceProvider).value;
  if (ws == null) return const Stream.empty();
  return ref
      .watch(synchroRepositoryProvider)
      .watchWorkspaceCommentCounts(ws.id);
});

final synchroAttachmentCountsProvider = StreamProvider<Map<String, int>>((ref) {
  final ws = ref.watch(activeWorkspaceProvider).value;
  if (ws == null) return const Stream.empty();
  return ref
      .watch(synchroRepositoryProvider)
      .watchWorkspaceAttachmentCounts(ws.id);
});

/// Nama aktor aktif saat ini untuk mencatat komentar, aktivitas, dan tugas Synchro.
final synchroActorNameProvider = Provider<String>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return 'Gilang';
  final display = user.displayName?.trim() ?? '';
  if (display.isNotEmpty) return display;
  return user.email.split('@').first;
});
