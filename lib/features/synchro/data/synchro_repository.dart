import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_cloud_sync.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/domain/synchro_recurrence.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Repositori lokal-pertama (Drift) untuk seluruh fungsionalitas manajemen proyek & tugas Synchro
/// (Proyek, Tugas, Rapat, Komentar ber-`@mention` & Like/Lampiran, serta Log Aktivitas).
class SynchroRepository {
  SynchroRepository({
    required this._db,
    Uuid? uuid,
    this.getTaskRecurrence,
    this.setTaskRecurrence,
    this.removeMeetingRecurrence,
  }) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;
  final SynchroRecurrence Function(String taskId)? getTaskRecurrence;
  final Future<void> Function(String taskId, SynchroRecurrence rule)?
      setTaskRecurrence;
  final Future<void> Function(String meetingId)? removeMeetingRecurrence;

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

    await _pushProjectById(id);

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
    await _pushProjectById(id);
  }

  Future<void> _pushProjectById(String id) async {
    final row = await (_db.select(_db.synchroProjects)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return;
    await SynchroCloudSync.upsertRow('synchro_projects', {
      'id': row.id,
      'workspace_id': row.workspaceId,
      'title': row.title,
      'description': row.description,
      'status': row.status,
      'priority': row.priority,
      'progress': row.progress,
      'tags_json': row.tagsJson,
      'assignees_json': row.assigneesJson,
      'due_date': row.dueDate.toUtc().toIso8601String(),
      'is_favorite': row.isFavorite,
      'created_at': row.createdAt.toUtc().toIso8601String(),
      'updated_at': row.updatedAt.toUtc().toIso8601String(),
    });
  }

  Future<void> _pushTaskById(String id) async {
    final row = await (_db.select(_db.synchroTasks)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return;
    await SynchroCloudSync.upsertRow('synchro_tasks', {
      'id': row.id,
      'workspace_id': row.workspaceId,
      'project_id': row.projectId,
      'title': row.title,
      'description': row.description,
      'status': row.status,
      'priority': row.priority,
      'progress': row.progress,
      'tags_json': row.tagsJson,
      'assignees_json': row.assigneesJson,
      'due_date': row.dueDate.toUtc().toIso8601String(),
      'time_slot': row.timeSlot,
      'attachment_name': row.attachmentName,
      'attachment_size': row.attachmentSize,
      'created_at': row.createdAt.toUtc().toIso8601String(),
      'updated_at': row.updatedAt.toUtc().toIso8601String(),
    });
  }

  Future<void> _pushSubtaskById(String id) async {
    final row = await (_db.select(_db.synchroSubtasks)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return;
    await SynchroCloudSync.upsertRow('synchro_subtasks', {
      'id': row.id,
      'task_id': row.taskId,
      'workspace_id': row.workspaceId,
      'section_title': row.sectionTitle,
      'title': row.title,
      'note': row.note,
      'is_done': row.isDone,
      'sort_order': row.sortOrder,
      'created_at': row.createdAt.toUtc().toIso8601String(),
    });
  }

  Future<void> _pushMeetingById(String id) async {
    final row = await (_db.select(_db.synchroMeetings)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return;
    await SynchroCloudSync.upsertRow('synchro_meetings', {
      'id': row.id,
      'workspace_id': row.workspaceId,
      'title': row.title,
      'meeting_date': row.meetingDate.toUtc().toIso8601String(),
      'time_range': row.timeRange,
      'participants_json': row.participantsJson,
      'attachment_count': row.attachmentCount,
      'created_at': row.createdAt.toUtc().toIso8601String(),
    });
  }

  Future<void> pullFromCloud(String workspaceId) =>
      SynchroCloudSync.pullWorkspace(_db, workspaceId);

  Future<void> syncWithCloud(String workspaceId) async {
    await SynchroCloudSync.flushPending();
    await SynchroCloudSync.pullWorkspace(_db, workspaceId);
  }

  Future<void> deleteProject(String id) async {
    await _db.transaction(() async {
      await (_db.update(_db.synchroTasks)..where((t) => t.projectId.equals(id)))
          .write(const SynchroTasksCompanion(projectId: Value(null)));
      await (_db.delete(_db.synchroProjects)..where((t) => t.id.equals(id)))
          .go();
      await (_db.delete(_db.synchroTaskComments)
            ..where((t) => t.targetId.equals(id)))
          .go();
      await (_db.delete(_db.synchroAttachments)
            ..where((t) => t.targetId.equals(id)))
          .go();
    });
    await SynchroCloudSync.deleteWhereTarget('synchro_task_comments', id);
    await SynchroCloudSync.deleteWhereTarget('synchro_attachments', id);
    await SynchroCloudSync.deleteRow('synchro_projects', id);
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

    await SynchroCloudSync.upsertRow('synchro_tasks', {
      'id': id,
      'workspace_id': workspaceId,
      'project_id': projectId,
      'title': cleanTitle,
      'description': description.trim(),
      'status': status.value,
      'priority': priority.value,
      'progress': effectiveProgress,
      'tags_json': jsonEncode(tags),
      'assignees_json': jsonEncode(assignees),
      'due_date': due.toUtc().toIso8601String(),
      'time_slot': timeSlot,
      'attachment_name': attachmentName,
      'attachment_size': attachmentSize,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });

    if (projectId != null && projectId.isNotEmpty) {
      await _recomputeProjectProgressFromTasks(projectId);
    }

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
    final previousRow = await (_db.select(_db.synchroTasks)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();

    int? effectiveProgress;
    if (status == SynchroTaskStatus.done) {
      effectiveProgress = 100;
    } else if (status == SynchroTaskStatus.todo) {
      if (progress != null) {
        effectiveProgress = progress == 100 ? 0 : progress;
      } else if (previousRow != null && previousRow.progress == 100) {
        effectiveProgress = 0;
      }
    } else {
      effectiveProgress = progress;
    }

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
    await _pushTaskById(id);

    if (status != null &&
        previousRow?.projectId != null &&
        previousRow!.projectId!.isNotEmpty) {
      await _recomputeProjectProgressFromTasks(previousRow.projectId!);
    }

    final transitionedToDone = status == SynchroTaskStatus.done &&
        previousRow != null &&
        previousRow.status != SynchroTaskStatus.done.value;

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

    // Jika tugas berulang baru saja ditandai selesai, buat otomatis siklus berikutnya
    // lengkap dengan salinan subtask (belum dicentang) dan pindahkan aturan pengulangan.
    if (transitionedToDone) {
      final recurrence =
          getTaskRecurrence?.call(id) ?? SynchroRecurrence.none;
      if (recurrence.isRecurring) {
        await _spawnNextRecurringTask(
          completedRow: previousRow,
          recurrence: recurrence,
          actorName: actorName ?? 'Notify',
        );
      }
    }
  }

  /// Memperbarui status banyak tugas sekaligus (mis. `Mark All` di Spreadsheet)
  /// dalam 1 transaksi SQLite + 1 batch sync ke Supabase agar tidak memicu N× rebuild/request.
  Future<void> batchUpdateTasksStatus({
    required List<SynchroTaskModel> tasks,
    required SynchroTaskStatus nextStatus,
    required bool revertCompletedToHalf,
    required String actorName,
  }) async {
    if (tasks.isEmpty) return;
    final now = DateTime.now().toUtc();
    final ids = tasks.map((t) => t.id).toList(growable: false);
    final previousRows = await (_db.select(_db.synchroTasks)
          ..where((t) => t.id.isIn(ids)))
        .get();
    final previousById = {for (final r in previousRows) r.id: r};

    final syncTaskPayloads = <Map<String, dynamic>>[];
    final syncActivityPayloads = <Map<String, dynamic>>[];
    final recurringCompleted = <({SynchroTask row, SynchroRecurrence rule})>[];

    await _db.transaction(() async {
      for (final task in tasks) {
        final effectiveProgress = nextStatus == SynchroTaskStatus.done
            ? 100
            : (revertCompletedToHalf && task.progress >= 100
                ? 50
                : task.progress);

        await (_db.update(_db.synchroTasks)
              ..where((t) => t.id.equals(task.id)))
            .write(
          SynchroTasksCompanion(
            status: Value(nextStatus.value),
            progress: Value(effectiveProgress.clamp(0, 100)),
            updatedAt: Value(now),
          ),
        );

        final prev = previousById[task.id];
        if (prev != null) {
          syncTaskPayloads.add({
            'id': prev.id,
            'workspace_id': prev.workspaceId,
            'project_id': prev.projectId,
            'title': prev.title,
            'description': prev.description,
            'status': nextStatus.value,
            'priority': prev.priority,
            'progress': effectiveProgress.clamp(0, 100),
            'tags_json': prev.tagsJson,
            'assignees_json': prev.assigneesJson,
            'due_date': prev.dueDate.toUtc().toIso8601String(),
            'time_slot': prev.timeSlot,
            'attachment_name': prev.attachmentName,
            'attachment_size': prev.attachmentSize,
            'created_at': prev.createdAt.toUtc().toIso8601String(),
            'updated_at': now.toIso8601String(),
          });

          final transitionedToDone = nextStatus == SynchroTaskStatus.done &&
              prev.status != SynchroTaskStatus.done.value;
          if (transitionedToDone) {
            final rule = getTaskRecurrence?.call(prev.id) ??
                SynchroRecurrence.none;
            if (rule.isRecurring) {
              recurringCompleted.add((row: prev, rule: rule));
            }
          }
        }

        if (nextStatus == SynchroTaskStatus.done) {
          final logId = _uuid.v4();
          await _db.into(_db.synchroActivityLogs).insert(
                SynchroActivityLogsCompanion.insert(
                  id: logId,
                  workspaceId: task.workspaceId,
                  actorName: actorName,
                  actionText: 'marked as complete',
                  targetTitle: task.title,
                  targetType: 'task',
                  targetId: task.id,
                  isMention: const Value(false),
                  createdAt: now,
                ),
              );
          syncActivityPayloads.add({
            'id': logId,
            'workspace_id': task.workspaceId,
            'actor_name': actorName,
            'action_text': 'marked as complete',
            'target_title': task.title,
            'target_type': 'task',
            'target_id': task.id,
            'is_mention': false,
            'created_at': now.toIso8601String(),
          });
        }
      }
    });

    await SynchroCloudSync.upsertRowsBatch('synchro_tasks', syncTaskPayloads);
    if (syncActivityPayloads.isNotEmpty) {
      await SynchroCloudSync.upsertRowsBatch(
        'synchro_activity_logs',
        syncActivityPayloads,
      );
    }

    for (final entry in recurringCompleted) {
      await _spawnNextRecurringTask(
        completedRow: entry.row,
        recurrence: entry.rule,
        actorName: actorName,
      );
    }

    final affectedProjectIds = {
      for (final task in tasks)
        if (task.projectId != null && task.projectId!.isNotEmpty)
          task.projectId!,
    };
    for (final pid in affectedProjectIds) {
      await _recomputeProjectProgressFromTasks(pid);
    }
  }

  Future<SynchroTaskModel> _spawnNextRecurringTask({
    required SynchroTask completedRow,
    required SynchroRecurrence recurrence,
    required String actorName,
  }) async {
    // Hapus aturan dari tugas yang sudah selesai agar toggle ulang tidak menduplikasi
    await setTaskRecurrence?.call(completedRow.id, SynchroRecurrence.none);

    final nextDue = computeNextRecurrenceDate(completedRow.dueDate, recurrence);
    final nextTask = await createTask(
      workspaceId: completedRow.workspaceId,
      projectId: completedRow.projectId,
      title: completedRow.title,
      description: completedRow.description,
      status: SynchroTaskStatus.todo,
      priority: SynchroPriority.fromValue(completedRow.priority),
      progress: 0,
      tags: _decodeStringList(completedRow.tagsJson),
      assignees: _decodeStringList(completedRow.assigneesJson),
      dueDate: nextDue,
      timeSlot: completedRow.timeSlot,
      actorName: actorName,
    );

    final existingSubtasks = await (_db.select(_db.synchroSubtasks)
          ..where((t) => t.taskId.equals(completedRow.id))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    for (final sub in existingSubtasks) {
      await addSubtask(
        taskId: nextTask.id,
        workspaceId: completedRow.workspaceId,
        title: sub.title,
        sectionTitle: sub.sectionTitle,
        note: sub.note,
      );
    }

    await setTaskRecurrence?.call(nextTask.id, recurrence);
    return nextTask;
  }

  Future<void> deleteTask(String id) async {
    final existing = await (_db.select(_db.synchroTasks)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    await _db.transaction(() async {
      await (_db.delete(_db.synchroTasks)..where((t) => t.id.equals(id))).go();
      await (_db.delete(_db.synchroTaskComments)
            ..where((t) => t.targetId.equals(id)))
          .go();
      await (_db.delete(_db.synchroSubtasks)..where((t) => t.taskId.equals(id)))
          .go();
      await (_db.delete(_db.synchroAttachments)
            ..where((t) => t.targetId.equals(id)))
          .go();
    });
    await setTaskRecurrence?.call(id, SynchroRecurrence.none);
    await SynchroCloudSync.deleteWhereTarget('synchro_task_comments', id);
    await SynchroCloudSync.deleteWhereTarget('synchro_attachments', id);
    await SynchroCloudSync.deleteRow('synchro_tasks', id);
    if (existing?.projectId != null && existing!.projectId!.isNotEmpty) {
      await _recomputeProjectProgressFromTasks(existing.projectId!);
    }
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
    final id = _uuid.v4();
    await _db.into(_db.synchroSubtasks).insert(
          SynchroSubtasksCompanion.insert(
            id: id,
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
    await _pushSubtaskById(id);
    await _recomputeTaskProgressFromSubtasks(taskId);
  }

  Future<void> toggleSubtask(SynchroSubtaskModel subtask) async {
    await (_db.update(_db.synchroSubtasks)
          ..where((t) => t.id.equals(subtask.id)))
        .write(SynchroSubtasksCompanion(isDone: Value(!subtask.isDone)));
    await _pushSubtaskById(subtask.id);
    await _recomputeTaskProgressFromSubtasks(subtask.taskId);
  }

  Future<void> deleteSubtask(SynchroSubtaskModel subtask) async {
    await (_db.delete(_db.synchroSubtasks)
          ..where((t) => t.id.equals(subtask.id)))
        .go();
    await SynchroCloudSync.deleteRow('synchro_subtasks', subtask.id);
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
    await _pushSubtaskById(id);
  }

  Future<void> _recomputeProjectProgressFromTasks(String projectId) async {
    final project = await (_db.select(_db.synchroProjects)
          ..where((p) => p.id.equals(projectId)))
        .getSingleOrNull();
    if (project == null) return;

    final tasks = await (_db.select(_db.synchroTasks)
          ..where((t) => t.projectId.equals(projectId)))
        .get();
    final int pct;
    if (tasks.isEmpty) {
      pct = project.status == SynchroTaskStatus.done.value ? 100 : 0;
    } else {
      final doneCount =
          tasks.where((t) => t.status == SynchroTaskStatus.done.value).length;
      pct = ((doneCount / tasks.length) * 100).round().clamp(0, 100);
    }

    await (_db.update(_db.synchroProjects)
          ..where((p) => p.id.equals(projectId)))
        .write(
      SynchroProjectsCompanion(
        progress: Value(pct),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    await _pushProjectById(projectId);
  }

  Future<void> _recomputeTaskProgressFromSubtasks(String taskId) async {
    final items = await (_db.select(_db.synchroSubtasks)
          ..where((t) => t.taskId.equals(taskId)))
        .get();
    final int pct;
    if (items.isEmpty) {
      final task = await (_db.select(_db.synchroTasks)
            ..where((t) => t.id.equals(taskId)))
          .getSingleOrNull();
      pct = task?.status == SynchroTaskStatus.done.value ? 100 : 0;
    } else {
      final doneCount = items.where((item) => item.isDone).length;
      pct = ((doneCount / items.length) * 100).round().clamp(0, 100);
    }
    await (_db.update(_db.synchroTasks)..where((t) => t.id.equals(taskId)))
        .write(
      SynchroTasksCompanion(
        progress: Value(pct),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    await _pushTaskById(taskId);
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
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    await _db.into(_db.synchroAttachments).insert(
          SynchroAttachmentsCompanion.insert(
            id: id,
            targetType: targetType,
            targetId: targetId,
            workspaceId: workspaceId,
            fileName: cleanName,
            fileSize: fileSize,
            filePath: Value(filePath),
            createdAt: now,
          ),
        );
    await SynchroCloudSync.upsertRow('synchro_attachments', {
      'id': id,
      'target_type': targetType,
      'target_id': targetId,
      'workspace_id': workspaceId,
      'file_name': cleanName,
      'file_size': fileSize,
      'file_path': filePath,
      'created_at': now.toIso8601String(),
    });
  }

  Future<void> deleteAttachment(String id) async {
    await (_db.delete(_db.synchroAttachments)..where((t) => t.id.equals(id)))
        .go();
    await SynchroCloudSync.deleteRow('synchro_attachments', id);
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

    await _pushMeetingById(id);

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
    await removeMeetingRecurrence?.call(id);
    await SynchroCloudSync.deleteRow('synchro_meetings', id);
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
    await _pushMeetingById(id);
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
    String? attachmentPath,
  }) async {
    final clean = content.trim();
    if (clean.isEmpty && attachmentName == null) {
      throw const FormatException('Komentar tidak boleh kosong.');
    }
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final effectiveContent = clean.isEmpty ? 'Melampirkan file' : clean;
    await _db.into(_db.synchroTaskComments).insert(
          SynchroTaskCommentsCompanion.insert(
            id: id,
            workspaceId: workspaceId,
            targetType: targetType,
            targetId: targetId,
            parentCommentId: Value(parentCommentId),
            authorName: authorName,
            authorEmail: authorEmail,
            content: effectiveContent,
            attachmentName: Value(attachmentName),
            attachmentSize: Value(attachmentSize),
            createdAt: now,
          ),
        );

    await SynchroCloudSync.upsertRow('synchro_task_comments', {
      'id': id,
      'workspace_id': workspaceId,
      'target_type': targetType,
      'target_id': targetId,
      'parent_comment_id': parentCommentId,
      'author_name': authorName,
      'author_email': authorEmail,
      'content': effectiveContent,
      'attachment_name': attachmentName,
      'attachment_size': attachmentSize,
      'likes_count': 0,
      'is_liked': false,
      'created_at': now.toIso8601String(),
    });

    if (attachmentName != null && attachmentName.trim().isNotEmpty) {
      final attId = _uuid.v4();
      final cleanAttName = attachmentName.trim();
      final cleanAttSize = attachmentSize ?? '';
      await _db.into(_db.synchroAttachments).insert(
            SynchroAttachmentsCompanion.insert(
              id: attId,
              targetType: targetType,
              targetId: targetId,
              workspaceId: workspaceId,
              fileName: cleanAttName,
              fileSize: cleanAttSize,
              filePath: Value(attachmentPath),
              createdAt: now,
            ),
          );
      await SynchroCloudSync.upsertRow('synchro_attachments', {
        'id': attId,
        'target_type': targetType,
        'target_id': targetId,
        'workspace_id': workspaceId,
        'file_name': cleanAttName,
        'file_size': cleanAttSize,
        'file_path': attachmentPath,
        'created_at': now.toIso8601String(),
      });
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
    await SynchroCloudSync.syncCommentLike(
      commentId: comment.id,
      workspaceId: comment.workspaceId,
      liked: nextLiked,
      likesCount: nextCount,
    );
  }

  Future<void> deleteComment(String id) async {
    await (_db.delete(_db.synchroTaskComments)
          ..where((t) => t.id.equals(id) | t.parentCommentId.equals(id)))
        .go();
    await SynchroCloudSync.deleteRow('synchro_task_comments', id);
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
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    await _db.into(_db.synchroActivityLogs).insert(
          SynchroActivityLogsCompanion.insert(
            id: id,
            workspaceId: workspaceId,
            actorName: actorName,
            actionText: actionText,
            targetTitle: targetTitle,
            targetType: targetType,
            targetId: targetId,
            isMention: Value(isMention),
            createdAt: now,
          ),
        );
    await SynchroCloudSync.upsertRow('synchro_activity_logs', {
      'id': id,
      'workspace_id': workspaceId,
      'actor_name': actorName,
      'action_text': actionText,
      'target_title': targetTitle,
      'target_type': targetType,
      'target_id': targetId,
      'is_mention': isMention,
      'created_at': now.toIso8601String(),
    });
  }
}

final synchroRepositoryProvider = Provider<SynchroRepository>((ref) {
  return SynchroRepository(
    db: ref.watch(appDatabaseProvider),
    getTaskRecurrence: (taskId) =>
        ref.read(synchroRecurrenceRulesProvider.notifier).ruleForTask(taskId),
    setTaskRecurrence: (taskId, rule) => ref
        .read(synchroRecurrenceRulesProvider.notifier)
        .setTaskRule(taskId, rule),
    removeMeetingRecurrence: (meetingId) => ref
        .read(synchroRecurrenceRulesProvider.notifier)
        .removeMeetingRule(meetingId),
  );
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
  final repo = ref.watch(synchroRepositoryProvider);
  Future.microtask(() => repo.pullFromCloud(ws.id));
  return repo.watchTasks(ws.id);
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

/// Jumlah item Inbox yang belum dibaca (dan tidak diarsipkan) di workspace aktif.
final synchroUnreadInboxCountProvider = Provider<int>((ref) {
  final activities =
      ref.watch(synchroActivitiesProvider).value ??
          const <SynchroActivityModel>[];
  final readIds = ref.watch(inboxReadActivityIdsProvider);
  final archivedIds = ref.watch(inboxArchivedActivityIdsProvider);
  return activities
      .where((a) => !archivedIds.contains(a.id) && !readIds.contains(a.id))
      .length;
});

/// Nama aktor aktif saat ini untuk mencatat komentar, aktivitas, dan tugas Synchro.
final synchroActorNameProvider = Provider<String>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return 'Gilang';
  final display = user.displayName?.trim() ?? '';
  if (display.isNotEmpty) return display;
  return user.email.split('@').first;
});
