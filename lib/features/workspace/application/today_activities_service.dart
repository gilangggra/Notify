import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

/// Satu item kegiatan/tugas untuk hari ini yang diambil dari halaman atau database.
class TodayActivityItem {
  const TodayActivityItem({
    required this.title,
    required this.sourceLabel,
    required this.isDone,
    this.pageId,
    this.databaseId,
    this.synchroTaskId,
    this.synchroMeetingId,
  });

  final String title;
  final String sourceLabel;
  final bool isDone;
  final String? pageId;
  final String? databaseId;
  final String? synchroTaskId;
  final String? synchroMeetingId;
}

/// Ringkasan daftar kegiatan pada hari ini untuk Hero Card di Home Dashboard.
class TodayActivitiesSummary {
  const TodayActivitiesSummary({
    required this.items,
    required this.dateLabel,
  });

  final List<TodayActivityItem> items;
  final String dateLabel;

  int get totalCount => items.length;
  int get completedCount => items.where((item) => item.isDone).length;
  int get pendingCount => totalCount - completedCount;
}

/// Mengekstrak checklist (`todo_list`) dari `pages.contentJson` AppFlowyEditor.
List<TodayActivityItem> extractChecklistItemsFromPage(PageNode page) {
  if (page.contentJson.trim().isEmpty || page.contentJson == '{}') {
    return const [];
  }
  try {
    final decoded = jsonDecode(page.contentJson);
    final results = <TodayActivityItem>[];

    void visit(Object? node) {
      if (node is Map) {
        if (node['type'] == 'todo_list') {
          final data = node['data'];
          if (data is Map) {
            final checked = data['checked'] == true;
            final delta = data['delta'];
            final buffer = StringBuffer();
            if (delta is List) {
              for (final op in delta) {
                if (op is Map && op['insert'] is String) {
                  buffer.write(op['insert']);
                }
              }
            }
            final title = buffer.toString().trim();
            if (title.isNotEmpty) {
              results.add(
                TodayActivityItem(
                  title: title,
                  sourceLabel: page.title,
                  isDone: checked,
                  pageId: page.id,
                ),
              );
            }
          }
        }
        for (final value in node.values) {
          visit(value);
        }
      } else if (node is List) {
        for (final item in node) {
          visit(item);
        }
      }
    }

    visit(decoded);
    return results;
  } catch (_) {
    return const [];
  }
}

/// Memformat tanggal lokal ke bentuk ringkas berbahasa Indonesia, misal `15 Des 2026`.
String formatShortIndonesianDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agt',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final d = date.toLocal();
  final day = d.day.toString().padLeft(2, '0');
  return '$day ${months[d.month - 1]} ${d.year}';
}

/// Mengumpulkan daftar kegiatan hari ini dari Database (kolom Date = hari ini)
/// dan Checklist (`todo_list`) di halaman aktif workspace.
Future<TodayActivitiesSummary> buildTodayActivitiesSummary({
  required AppDatabase db,
  required String workspaceId,
  required List<PageNode> pages,
  DateTime? now,
}) async {
  final today = (now ?? DateTime.now()).toLocal();
  final items = <TodayActivityItem>[];

  final dbs = await (db.select(db.databases)
        ..where((t) => t.workspaceId.equals(workspaceId)))
      .get();

  for (final database in dbs) {
    final fields = await (db.select(db.databaseFields)
          ..where((t) => t.databaseId.equals(database.id))
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();
    final dateFieldIds = fields
        .where((f) => f.fieldType == DatabaseFieldType.date.value)
        .map((f) => f.id)
        .toList();
    if (dateFieldIds.isEmpty) continue;

    String? primaryTextId;
    for (final f in fields) {
      if (f.fieldType == DatabaseFieldType.text.value) {
        primaryTextId = f.id;
        break;
      }
    }
    String? checkboxId;
    for (final f in fields) {
      if (f.fieldType == DatabaseFieldType.checkbox.value) {
        checkboxId = f.id;
        break;
      }
    }

    final rows = await (db.select(db.databaseRows)
          ..where((t) => t.databaseId.equals(database.id)))
        .get();

    for (final row in rows) {
      Map<String, dynamic> cells = const {};
      try {
        final decoded = jsonDecode(row.cellsJson);
        if (decoded is Map<String, dynamic>) cells = decoded;
      } catch (_) {}

      var isToday = false;
      for (final dateId in dateFieldIds) {
        final raw = cells[dateId]?.toString();
        if (raw == null || raw.isEmpty) continue;
        final parsed = DateTime.tryParse(raw)?.toLocal();
        if (parsed != null &&
            parsed.year == today.year &&
            parsed.month == today.month &&
            parsed.day == today.day) {
          isToday = true;
          break;
        }
      }
      if (!isToday) continue;

      final title = primaryTextId != null
          ? (cells[primaryTextId]?.toString().trim() ?? '')
          : '';
      final isDone = checkboxId != null && cells[checkboxId] == true;
      items.add(
        TodayActivityItem(
          title: title.isEmpty ? 'Kegiatan (${database.title})' : title,
          sourceLabel: database.title,
          isDone: isDone,
          databaseId: database.id,
        ),
      );
    }
  }

  for (final page in pages) {
    items.addAll(extractChecklistItemsFromPage(page));
  }

  final tasks = await (db.select(db.synchroTasks)
        ..where((t) => t.workspaceId.equals(workspaceId)))
      .get();
  for (final task in tasks) {
    final d = task.dueDate.toLocal();
    if (d.year == today.year && d.month == today.month && d.day == today.day) {
      items.add(
        TodayActivityItem(
          title: task.title,
          sourceLabel: task.timeSlot ?? 'Task Synchro',
          isDone: task.status == 'done',
          synchroTaskId: task.id,
        ),
      );
    }
  }

  final meetings = await (db.select(db.synchroMeetings)
        ..where((t) => t.workspaceId.equals(workspaceId)))
      .get();
  for (final meeting in meetings) {
    final d = meeting.meetingDate.toLocal();
    if (d.year == today.year && d.month == today.month && d.day == today.day) {
      items.add(
        TodayActivityItem(
          title: meeting.title,
          sourceLabel: 'Meeting • ${meeting.timeRange}',
          isDone: false,
          synchroMeetingId: meeting.id,
        ),
      );
    }
  }

  // Tampilkan kegiatan yang belum selesai lebih dulu.
  items.sort((a, b) {
    if (a.isDone == b.isDone) return 0;
    return a.isDone ? 1 : -1;
  });

  return TodayActivitiesSummary(
    items: items,
    dateLabel: formatShortIndonesianDate(today),
  );
}

final todayActivitiesProvider = FutureProvider<TodayActivitiesSummary>((ref) async {
  final workspace = await ref.watch(activeWorkspaceProvider.future);
  final pages = ref.watch(activePagesProvider).value ?? const <PageNode>[];
  final db = ref.watch(appDatabaseProvider);
  // Dengarkan perubahan rows, tugas & meeting Synchro agar Hero/Summary reaktif.
  ref.watch(_databaseRowsTickProvider);
  ref.watch(_synchroTasksTickProvider);
  ref.watch(_synchroMeetingsTickProvider);
  return buildTodayActivitiesSummary(
    db: db,
    workspaceId: workspace.id,
    pages: pages,
  );
});

final _databaseRowsTickProvider = StreamProvider<String>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.select(db.databaseRows).watch().map(
        (rows) => rows
            .map((r) => '${r.id}:${r.updatedAt.microsecondsSinceEpoch}')
            .join('|'),
      );
});

final _synchroTasksTickProvider = StreamProvider<String>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.select(db.synchroTasks).watch().map(
        (rows) => rows
            .map((r) => '${r.id}:${r.status}:${r.updatedAt.microsecondsSinceEpoch}')
            .join('|'),
      );
});

final _synchroMeetingsTickProvider = StreamProvider<String>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.select(db.synchroMeetings).watch().map(
        (rows) => rows.map((r) => r.id).join('|'),
      );
});
