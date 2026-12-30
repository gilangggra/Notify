import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/database/app_database.dart';

/// Sinkronisasi offline-safe antara cache lokal (Drift) dan Supabase PostgreSQL
/// untuk seluruh tabel Synchro (`synchro_*`), lengkap dengan antrean retry
/// dan rekonsiliasi data yang dihapus di server.
class SynchroCloudSync {
  const SynchroCloudSync._();

  static const String _pendingUpsertsKey = 'synchro_pending_upserts_v1';
  static const String _pendingDeletesKey = 'synchro_pending_deletes_v1';

  static const List<String> _tablePushOrder = [
    'synchro_projects',
    'synchro_tasks',
    'synchro_meetings',
    'synchro_subtasks',
    'synchro_attachments',
    'synchro_task_comments',
    'synchro_activity_logs',
  ];

  static final Map<String, Map<String, dynamic>> _pendingUpserts = {};
  static final Set<String> _pendingDeletes = {};
  static bool _queueLoaded = false;
  static Future<void> _tail = Future<void>.value();

  static Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _tail.then((_) => action());
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  static SupabaseClient? _clientOrNull() {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return null;
      return client;
    } catch (_) {
      return null;
    }
  }

  static String _entryKey(String table, String id) => '$table::$id';

  static Future<void> _ensureQueueLoaded() async {
    if (_queueLoaded) return;
    _queueLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawUpserts = prefs.getString(_pendingUpsertsKey);
      if (rawUpserts != null && rawUpserts.isNotEmpty) {
        final decoded = jsonDecode(rawUpserts);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            if (entry.value is Map) {
              _pendingUpserts[entry.key.toString()] =
                  Map<String, dynamic>.from(entry.value as Map);
            }
          }
        }
      }
      final rawDeletes = prefs.getStringList(_pendingDeletesKey);
      if (rawDeletes != null) {
        _pendingDeletes.addAll(rawDeletes);
      }
    } catch (_) {
      // Aman di lingkungan test tanpa SharedPreferences native.
    }
  }

  static Future<void> _persistQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingUpsertsKey, jsonEncode(_pendingUpserts));
      await prefs.setStringList(
        _pendingDeletesKey,
        _pendingDeletes.toList(growable: false),
      );
    } catch (_) {}
  }

  static Future<void> upsertRow(
    String table,
    Map<String, dynamic> data,
  ) {
    if (!SupabaseConfig.isConfigured) return Future<void>.value();
    return _serialized(() async {
      await _ensureQueueLoaded();
      final id = data['id']?.toString();
      final key = id != null ? _entryKey(table, id) : null;
      if (key != null) {
        _pendingDeletes.remove(key);
      }

      final client = _clientOrNull();
      if (client == null) {
        if (key != null) {
          _pendingUpserts[key] = Map<String, dynamic>.from(data);
          await _persistQueue();
        }
        return;
      }

      try {
        await client.from(table).upsert(data);
        if (key != null && _pendingUpserts.remove(key) != null) {
          await _persistQueue();
        }
      } catch (e) {
        debugPrint('[SynchroCloudSync] Gagal upsert $table (diantrekan): $e');
        if (key != null) {
          _pendingUpserts[key] = Map<String, dynamic>.from(data);
          await _persistQueue();
        }
      }
    });
  }

  static Future<void> deleteRow(String table, String id) {
    if (!SupabaseConfig.isConfigured) return Future<void>.value();
    return _serialized(() async {
      await _ensureQueueLoaded();
      final key = _entryKey(table, id);
      _pendingUpserts.remove(key);

      final client = _clientOrNull();
      if (client == null) {
        _pendingDeletes.add(key);
        await _persistQueue();
        return;
      }

      try {
        await client.from(table).delete().eq('id', id);
        if (_pendingDeletes.remove(key)) {
          await _persistQueue();
        }
      } catch (e) {
        debugPrint('[SynchroCloudSync] Gagal delete $table/$id (diantrekan): $e');
        _pendingDeletes.add(key);
        await _persistQueue();
      }
    });
  }

  /// Menghapus baris polimorfik (`synchro_task_comments` / `synchro_attachments`)
  /// berdasarkan `target_id` saat induknya (task/project) dihapus.
  static Future<void> deleteWhereTarget(String table, String targetId) {
    if (!SupabaseConfig.isConfigured) return Future<void>.value();
    return _serialized(() async {
      await _ensureQueueLoaded();
      _pendingUpserts.removeWhere(
        (key, row) =>
            key.startsWith('$table::') && row['target_id'] == targetId,
      );
      final client = _clientOrNull();
      if (client == null) {
        await _persistQueue();
        return;
      }
      try {
        await client.from(table).delete().eq('target_id', targetId);
      } catch (e) {
        debugPrint(
          '[SynchroCloudSync] Gagal hapus target $table/$targetId: $e',
        );
      }
      await _persistQueue();
    });
  }

  /// Menyinkronkan status like komentar per-user melalui tabel `synchro_comment_likes`
  /// sekaligus memperbarui agregat `likes_count` pada `synchro_task_comments`.
  static Future<void> syncCommentLike({
    required String commentId,
    required String workspaceId,
    required bool liked,
    required int likesCount,
  }) {
    if (!SupabaseConfig.isConfigured) return Future<void>.value();
    return _serialized(() async {
      final client = _clientOrNull();
      final userId = client?.auth.currentUser?.id;
      if (client == null || userId == null) return;

      try {
        if (liked) {
          await client.from('synchro_comment_likes').upsert({
            'comment_id': commentId,
            'user_id': userId,
            'workspace_id': workspaceId,
          });
        } else {
          await client
              .from('synchro_comment_likes')
              .delete()
              .eq('comment_id', commentId)
              .eq('user_id', userId);
        }
      } catch (e) {
        debugPrint('[SynchroCloudSync] Fallback like tanpa tabel relasi: $e');
      }

      try {
        await client
            .from('synchro_task_comments')
            .update({'likes_count': likesCount})
            .eq('id', commentId);
      } catch (e) {
        debugPrint('[SynchroCloudSync] Gagal update likes_count: $e');
      }
    });
  }

  /// Mengirim ulang seluruh upsert & delete yang sempat tertunda saat offline.
  static Future<void> flushPending() {
    if (!SupabaseConfig.isConfigured) return Future<void>.value();
    return _serialized(_flushPendingUnlocked);
  }

  static Future<void> _flushPendingUnlocked() async {
    await _ensureQueueLoaded();
    final client = _clientOrNull();
    if (client == null) return;

    var changed = false;

    for (final table in _tablePushOrder) {
      final prefix = '$table::';
      final matchingKeys = _pendingUpserts.keys
          .where((k) => k.startsWith(prefix))
          .toList(growable: false);
      for (final key in matchingKeys) {
        final payload = _pendingUpserts[key];
        if (payload == null) continue;
        try {
          await client.from(table).upsert(payload);
          _pendingUpserts.remove(key);
          changed = true;
        } catch (e) {
          debugPrint('[SynchroCloudSync] Retry upsert $key gagal: $e');
        }
      }
    }

    final deleteKeys = _pendingDeletes.toList(growable: false);
    for (final key in deleteKeys) {
      final sep = key.indexOf('::');
      if (sep <= 0) {
        _pendingDeletes.remove(key);
        changed = true;
        continue;
      }
      final table = key.substring(0, sep);
      final id = key.substring(sep + 2);
      try {
        await client.from(table).delete().eq('id', id);
        _pendingDeletes.remove(key);
        changed = true;
      } catch (e) {
        debugPrint('[SynchroCloudSync] Retry delete $key gagal: $e');
      }
    }

    if (changed) {
      await _persistQueue();
    }
  }

  /// Mendorong seluruh data Synchro lokal sebuah workspace ke Supabase
  /// (misalnya setelah adopsi data tamu saat pengguna login pertama kali).
  static Future<void> pushAllForWorkspace(
    AppDatabase db,
    String workspaceId,
  ) {
    if (!SupabaseConfig.isConfigured) return Future<void>.value();
    return _serialized(() async {
      await _ensureQueueLoaded();
      final client = _clientOrNull();
      if (client == null) return;

      final projects = await (db.select(db.synchroProjects)
            ..where((t) => t.workspaceId.equals(workspaceId)))
          .get();
      for (final r in projects) {
        await _upsertDirectOrQueue(client, 'synchro_projects', {
          'id': r.id,
          'workspace_id': r.workspaceId,
          'title': r.title,
          'description': r.description,
          'status': r.status,
          'priority': r.priority,
          'progress': r.progress,
          'tags_json': r.tagsJson,
          'assignees_json': r.assigneesJson,
          'due_date': r.dueDate.toUtc().toIso8601String(),
          'is_favorite': r.isFavorite,
          'created_at': r.createdAt.toUtc().toIso8601String(),
          'updated_at': r.updatedAt.toUtc().toIso8601String(),
        });
      }

      final tasks = await (db.select(db.synchroTasks)
            ..where((t) => t.workspaceId.equals(workspaceId)))
          .get();
      for (final r in tasks) {
        await _upsertDirectOrQueue(client, 'synchro_tasks', {
          'id': r.id,
          'workspace_id': r.workspaceId,
          'project_id': r.projectId,
          'title': r.title,
          'description': r.description,
          'status': r.status,
          'priority': r.priority,
          'progress': r.progress,
          'tags_json': r.tagsJson,
          'assignees_json': r.assigneesJson,
          'due_date': r.dueDate.toUtc().toIso8601String(),
          'time_slot': r.timeSlot,
          'attachment_name': r.attachmentName,
          'attachment_size': r.attachmentSize,
          'created_at': r.createdAt.toUtc().toIso8601String(),
          'updated_at': r.updatedAt.toUtc().toIso8601String(),
        });
      }

      final meetings = await (db.select(db.synchroMeetings)
            ..where((t) => t.workspaceId.equals(workspaceId)))
          .get();
      for (final r in meetings) {
        await _upsertDirectOrQueue(client, 'synchro_meetings', {
          'id': r.id,
          'workspace_id': r.workspaceId,
          'title': r.title,
          'meeting_date': r.meetingDate.toUtc().toIso8601String(),
          'time_range': r.timeRange,
          'participants_json': r.participantsJson,
          'attachment_count': r.attachmentCount,
          'created_at': r.createdAt.toUtc().toIso8601String(),
        });
      }

      final subtasks = await (db.select(db.synchroSubtasks)
            ..where((t) => t.workspaceId.equals(workspaceId)))
          .get();
      for (final r in subtasks) {
        await _upsertDirectOrQueue(client, 'synchro_subtasks', {
          'id': r.id,
          'task_id': r.taskId,
          'workspace_id': r.workspaceId,
          'section_title': r.sectionTitle,
          'title': r.title,
          'note': r.note,
          'is_done': r.isDone,
          'sort_order': r.sortOrder,
          'created_at': r.createdAt.toUtc().toIso8601String(),
        });
      }

      final attachments = await (db.select(db.synchroAttachments)
            ..where((t) => t.workspaceId.equals(workspaceId)))
          .get();
      for (final r in attachments) {
        await _upsertDirectOrQueue(client, 'synchro_attachments', {
          'id': r.id,
          'target_type': r.targetType,
          'target_id': r.targetId,
          'workspace_id': r.workspaceId,
          'file_name': r.fileName,
          'file_size': r.fileSize,
          'file_path': r.filePath,
          'created_at': r.createdAt.toUtc().toIso8601String(),
        });
      }

      final comments = await (db.select(db.synchroTaskComments)
            ..where((t) => t.workspaceId.equals(workspaceId))
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      for (final r in comments) {
        await _upsertDirectOrQueue(client, 'synchro_task_comments', {
          'id': r.id,
          'workspace_id': r.workspaceId,
          'target_type': r.targetType,
          'target_id': r.targetId,
          'parent_comment_id': r.parentCommentId,
          'author_name': r.authorName,
          'author_email': r.authorEmail,
          'content': r.content,
          'attachment_name': r.attachmentName,
          'attachment_size': r.attachmentSize,
          'likes_count': r.likesCount,
          'is_liked': false,
          'created_at': r.createdAt.toUtc().toIso8601String(),
        });
      }

      final activities = await (db.select(db.synchroActivityLogs)
            ..where((t) => t.workspaceId.equals(workspaceId)))
          .get();
      for (final r in activities) {
        await _upsertDirectOrQueue(client, 'synchro_activity_logs', {
          'id': r.id,
          'workspace_id': r.workspaceId,
          'actor_name': r.actorName,
          'action_text': r.actionText,
          'target_title': r.targetTitle,
          'target_type': r.targetType,
          'target_id': r.targetId,
          'is_mention': r.isMention,
          'created_at': r.createdAt.toUtc().toIso8601String(),
        });
      }

      await _persistQueue();
    });
  }

  static Future<void> _upsertDirectOrQueue(
    SupabaseClient client,
    String table,
    Map<String, dynamic> data,
  ) async {
    final key = _entryKey(table, data['id'] as String);
    try {
      await client.from(table).upsert(data);
      _pendingUpserts.remove(key);
    } catch (e) {
      debugPrint('[SynchroCloudSync] Gagal push adopsi $key: $e');
      _pendingUpserts[key] = data;
    }
  }

  static DateTime _parseDate(dynamic v) {
    if (v is DateTime) return v;
    if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
    return DateTime.now();
  }

  static bool _isLocallyPending(String table, String id) {
    final key = _entryKey(table, id);
    return _pendingUpserts.containsKey(key) || _pendingDeletes.contains(key);
  }

  static Set<String> _pendingIdsForTable(String table) {
    final prefix = '$table::';
    return _pendingUpserts.keys
        .where((k) => k.startsWith(prefix))
        .map((k) => k.substring(prefix.length))
        .toSet();
  }

  /// Menarik seluruh data Synchro terbaru dari Supabase ke cache lokal untuk `workspaceId`,
  /// sambil mempertahankan perubahan lokal yang tertunda dan menghapus baris yang telah dihapus di server.
  static Future<void> pullWorkspace(AppDatabase db, String workspaceId) {
    if (!SupabaseConfig.isConfigured) return Future<void>.value();
    return _serialized(() async {
      await _flushPendingUnlocked();
      final client = _clientOrNull();
      if (client == null) return;
      final currentUserId = client.auth.currentUser?.id;

      try {
        final results = await Future.wait([
          client
              .from('synchro_projects')
              .select()
              .eq('workspace_id', workspaceId),
          client.from('synchro_tasks').select().eq('workspace_id', workspaceId),
          client
              .from('synchro_meetings')
              .select()
              .eq('workspace_id', workspaceId),
          client
              .from('synchro_subtasks')
              .select()
              .eq('workspace_id', workspaceId),
          client
              .from('synchro_attachments')
              .select()
              .eq('workspace_id', workspaceId),
          client
              .from('synchro_task_comments')
              .select()
              .eq('workspace_id', workspaceId),
          client
              .from('synchro_activity_logs')
              .select()
              .eq('workspace_id', workspaceId),
        ]);

        // Ambil like per-user secara best-effort (kompatibel jika tabel belum dimigrasi).
        Map<String, int>? likeCountsByComment;
        Set<String>? likedByMe;
        try {
          final likeRows = List<Map<String, dynamic>>.from(
            await client
                .from('synchro_comment_likes')
                .select('comment_id, user_id')
                .eq('workspace_id', workspaceId),
          );
          likeCountsByComment = <String, int>{};
          likedByMe = <String>{};
          for (final lr in likeRows) {
            final cid = lr['comment_id'] as String?;
            final uid = lr['user_id'] as String?;
            if (cid == null) continue;
            likeCountsByComment[cid] = (likeCountsByComment[cid] ?? 0) + 1;
            if (currentUserId != null && uid == currentUserId) {
              likedByMe.add(cid);
            }
          }
        } catch (_) {}

        final projects = List<Map<String, dynamic>>.from(results[0]);
        final tasks = List<Map<String, dynamic>>.from(results[1]);
        final meetings = List<Map<String, dynamic>>.from(results[2]);
        final subtasks = List<Map<String, dynamic>>.from(results[3]);
        final attachments = List<Map<String, dynamic>>.from(results[4]);
        final comments = List<Map<String, dynamic>>.from(results[5]);
        final activities = List<Map<String, dynamic>>.from(results[6]);

        await db.transaction(() async {
          // 1. Projects
          final remoteProjectIds = <String>{};
          for (final r in projects) {
            final id = r['id'] as String;
            remoteProjectIds.add(id);
            if (_isLocallyPending('synchro_projects', id)) continue;
            await db.into(db.synchroProjects).insertOnConflictUpdate(
                  SynchroProjectsCompanion(
                    id: Value(id),
                    workspaceId: Value(r['workspace_id'] as String),
                    title: Value((r['title'] ?? '') as String),
                    description: Value((r['description'] ?? '') as String),
                    status: Value((r['status'] ?? 'in_progress') as String),
                    priority: Value((r['priority'] ?? 'medium') as String),
                    progress: Value((r['progress'] ?? 0) as int),
                    tagsJson: Value((r['tags_json'] ?? '[]') as String),
                    assigneesJson:
                        Value((r['assignees_json'] ?? '[]') as String),
                    dueDate: Value(_parseDate(r['due_date'])),
                    isFavorite: Value((r['is_favorite'] ?? false) as bool),
                    createdAt: Value(_parseDate(r['created_at'])),
                    updatedAt: Value(_parseDate(r['updated_at'])),
                  ),
                );
          }
          final keepProjects = {
            ...remoteProjectIds,
            ..._pendingIdsForTable('synchro_projects'),
          };
          await (db.delete(db.synchroProjects)
                ..where(
                  (t) =>
                      t.workspaceId.equals(workspaceId) &
                      t.id.isNotIn(keepProjects),
                ))
              .go();

          // 2. Tasks
          final remoteTaskIds = <String>{};
          for (final r in tasks) {
            final id = r['id'] as String;
            remoteTaskIds.add(id);
            if (_isLocallyPending('synchro_tasks', id)) continue;
            await db.into(db.synchroTasks).insertOnConflictUpdate(
                  SynchroTasksCompanion(
                    id: Value(id),
                    workspaceId: Value(r['workspace_id'] as String),
                    projectId: Value(r['project_id'] as String?),
                    title: Value((r['title'] ?? '') as String),
                    description: Value((r['description'] ?? '') as String),
                    status: Value((r['status'] ?? 'todo') as String),
                    priority: Value((r['priority'] ?? 'medium') as String),
                    progress: Value((r['progress'] ?? 0) as int),
                    tagsJson: Value((r['tags_json'] ?? '[]') as String),
                    assigneesJson:
                        Value((r['assignees_json'] ?? '[]') as String),
                    dueDate: Value(_parseDate(r['due_date'])),
                    timeSlot: Value(r['time_slot'] as String?),
                    attachmentName: Value(r['attachment_name'] as String?),
                    attachmentSize: Value(r['attachment_size'] as String?),
                    createdAt: Value(_parseDate(r['created_at'])),
                    updatedAt: Value(_parseDate(r['updated_at'])),
                  ),
                );
          }
          final keepTasks = {
            ...remoteTaskIds,
            ..._pendingIdsForTable('synchro_tasks'),
          };
          await (db.delete(db.synchroTasks)
                ..where(
                  (t) =>
                      t.workspaceId.equals(workspaceId) &
                      t.id.isNotIn(keepTasks),
                ))
              .go();

          // 3. Meetings
          final remoteMeetingIds = <String>{};
          for (final r in meetings) {
            final id = r['id'] as String;
            remoteMeetingIds.add(id);
            if (_isLocallyPending('synchro_meetings', id)) continue;
            await db.into(db.synchroMeetings).insertOnConflictUpdate(
                  SynchroMeetingsCompanion(
                    id: Value(id),
                    workspaceId: Value(r['workspace_id'] as String),
                    title: Value((r['title'] ?? '') as String),
                    meetingDate: Value(_parseDate(r['meeting_date'])),
                    timeRange: Value((r['time_range'] ?? '') as String),
                    participantsJson:
                        Value((r['participants_json'] ?? '[]') as String),
                    attachmentCount: Value((r['attachment_count'] ?? 0) as int),
                    createdAt: Value(_parseDate(r['created_at'])),
                  ),
                );
          }
          final keepMeetings = {
            ...remoteMeetingIds,
            ..._pendingIdsForTable('synchro_meetings'),
          };
          await (db.delete(db.synchroMeetings)
                ..where(
                  (t) =>
                      t.workspaceId.equals(workspaceId) &
                      t.id.isNotIn(keepMeetings),
                ))
              .go();

          // 4. Subtasks
          final remoteSubtaskIds = <String>{};
          for (final r in subtasks) {
            final id = r['id'] as String;
            remoteSubtaskIds.add(id);
            if (_isLocallyPending('synchro_subtasks', id)) continue;
            await db.into(db.synchroSubtasks).insertOnConflictUpdate(
                  SynchroSubtasksCompanion(
                    id: Value(id),
                    taskId: Value(r['task_id'] as String),
                    workspaceId: Value(r['workspace_id'] as String),
                    sectionTitle: Value(
                      (r['section_title'] ?? 'Our Design Process') as String,
                    ),
                    title: Value((r['title'] ?? '') as String),
                    note: Value((r['note'] ?? '') as String),
                    isDone: Value((r['is_done'] ?? false) as bool),
                    sortOrder: Value((r['sort_order'] ?? 0) as int),
                    createdAt: Value(_parseDate(r['created_at'])),
                  ),
                );
          }
          final keepSubtasks = {
            ...remoteSubtaskIds,
            ..._pendingIdsForTable('synchro_subtasks'),
          };
          await (db.delete(db.synchroSubtasks)
                ..where(
                  (t) =>
                      t.workspaceId.equals(workspaceId) &
                      t.id.isNotIn(keepSubtasks),
                ))
              .go();

          // 5. Attachments
          final remoteAttachmentIds = <String>{};
          for (final r in attachments) {
            final id = r['id'] as String;
            remoteAttachmentIds.add(id);
            if (_isLocallyPending('synchro_attachments', id)) continue;
            await db.into(db.synchroAttachments).insertOnConflictUpdate(
                  SynchroAttachmentsCompanion(
                    id: Value(id),
                    targetType: Value(r['target_type'] as String),
                    targetId: Value(r['target_id'] as String),
                    workspaceId: Value(r['workspace_id'] as String),
                    fileName: Value((r['file_name'] ?? '') as String),
                    fileSize: Value((r['file_size'] ?? '') as String),
                    filePath: Value(r['file_path'] as String?),
                    createdAt: Value(_parseDate(r['created_at'])),
                  ),
                );
          }
          final keepAttachments = {
            ...remoteAttachmentIds,
            ..._pendingIdsForTable('synchro_attachments'),
          };
          await (db.delete(db.synchroAttachments)
                ..where(
                  (t) =>
                      t.workspaceId.equals(workspaceId) &
                      t.id.isNotIn(keepAttachments),
                ))
              .go();

          // 6. Comments (dengan like per-user bila tersedia)
          final remoteCommentIds = <String>{};
          for (final r in comments) {
            final id = r['id'] as String;
            remoteCommentIds.add(id);
            if (_isLocallyPending('synchro_task_comments', id)) continue;
            final likesCount = likeCountsByComment != null
                ? (likeCountsByComment[id] ?? 0)
                : ((r['likes_count'] ?? 0) as int);
            final isLiked = likedByMe != null
                ? likedByMe.contains(id)
                : false;
            await db.into(db.synchroTaskComments).insertOnConflictUpdate(
                  SynchroTaskCommentsCompanion(
                    id: Value(id),
                    workspaceId: Value(r['workspace_id'] as String),
                    targetType: Value(r['target_type'] as String),
                    targetId: Value(r['target_id'] as String),
                    parentCommentId: Value(r['parent_comment_id'] as String?),
                    authorName: Value((r['author_name'] ?? '') as String),
                    authorEmail: Value((r['author_email'] ?? '') as String),
                    content: Value((r['content'] ?? '') as String),
                    attachmentName: Value(r['attachment_name'] as String?),
                    attachmentSize: Value(r['attachment_size'] as String?),
                    likesCount: Value(likesCount),
                    isLiked: Value(isLiked),
                    createdAt: Value(_parseDate(r['created_at'])),
                  ),
                );
          }
          final keepComments = {
            ...remoteCommentIds,
            ..._pendingIdsForTable('synchro_task_comments'),
          };
          await (db.delete(db.synchroTaskComments)
                ..where(
                  (t) =>
                      t.workspaceId.equals(workspaceId) &
                      t.id.isNotIn(keepComments),
                ))
              .go();

          // 7. Activity logs
          final remoteActivityIds = <String>{};
          for (final r in activities) {
            final id = r['id'] as String;
            remoteActivityIds.add(id);
            if (_isLocallyPending('synchro_activity_logs', id)) continue;
            await db.into(db.synchroActivityLogs).insertOnConflictUpdate(
                  SynchroActivityLogsCompanion(
                    id: Value(id),
                    workspaceId: Value(r['workspace_id'] as String),
                    actorName: Value((r['actor_name'] ?? '') as String),
                    actionText: Value((r['action_text'] ?? '') as String),
                    targetTitle: Value((r['target_title'] ?? '') as String),
                    targetType: Value((r['target_type'] ?? '') as String),
                    targetId: Value((r['target_id'] ?? '') as String),
                    isMention: Value((r['is_mention'] ?? false) as bool),
                    createdAt: Value(_parseDate(r['created_at'])),
                  ),
                );
          }
          final keepActivities = {
            ...remoteActivityIds,
            ..._pendingIdsForTable('synchro_activity_logs'),
          };
          await (db.delete(db.synchroActivityLogs)
                ..where(
                  (t) =>
                      t.workspaceId.equals(workspaceId) &
                      t.id.isNotIn(keepActivities),
                ))
              .go();
        });
      } catch (e) {
        debugPrint('[SynchroCloudSync] Gagal pull workspace $workspaceId: $e');
      }
    });
  }
}
