import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Satu item kegiatan/tugas untuk hari ini yang diambil dari Task atau Meeting Synchro.
class TodayActivityItem {
  const TodayActivityItem({
    required this.title,
    required this.sourceLabel,
    required this.isDone,
    this.synchroTaskId,
    this.synchroMeetingId,
  });

  final String title;
  final String sourceLabel;
  final bool isDone;
  final String? synchroTaskId;
  final String? synchroMeetingId;
}

/// Ringkasan daftar kegiatan pada hari ini untuk kartu Kegiatan Hari Ini di Dashboard.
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

/// Mengumpulkan daftar kegiatan hari ini dari Tugas dan Meeting Synchro di workspace aktif.
Future<TodayActivitiesSummary> buildTodayActivitiesSummary({
  required AppDatabase db,
  required String workspaceId,
  DateTime? now,
}) async {
  final today = (now ?? DateTime.now()).toLocal();
  final items = <TodayActivityItem>[];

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
  final db = ref.watch(appDatabaseProvider);
  ref.watch(_synchroTasksTickProvider(workspace.id));
  ref.watch(_synchroMeetingsTickProvider(workspace.id));
  return buildTodayActivitiesSummary(
    db: db,
    workspaceId: workspace.id,
  );
});

final _synchroTasksTickProvider =
    StreamProvider.family<String, String>((ref, workspaceId) {
  final db = ref.watch(appDatabaseProvider);
  final query = db.select(db.synchroTasks)
    ..where((t) => t.workspaceId.equals(workspaceId));
  return query.watch().map(
        (rows) => rows
            .map(
              (r) =>
                  '${r.id}:${r.title}:${r.status}:${r.dueDate.microsecondsSinceEpoch}:${r.timeSlot}:${r.updatedAt.microsecondsSinceEpoch}',
            )
            .join('|'),
      );
});

final _synchroMeetingsTickProvider =
    StreamProvider.family<String, String>((ref, workspaceId) {
  final db = ref.watch(appDatabaseProvider);
  final query = db.select(db.synchroMeetings)
    ..where((t) => t.workspaceId.equals(workspaceId));
  return query.watch().map(
        (rows) => rows
            .map(
              (r) =>
                  '${r.id}:${r.title}:${r.meetingDate.microsecondsSinceEpoch}:${r.timeRange}',
            )
            .join('|'),
      );
});
