import 'package:notify/features/synchro/domain/synchro_models.dart';

/// Filter rentang tenggat waktu tugas pada `My Task` dan `Projects`.
enum SynchroDateFilter {
  all('All', 'Semua'),
  overdue('Overdue', 'Terlambat'),
  today('Today', 'Hari Ini'),
  thisWeek('This Week', 'Minggu Ini');

  const SynchroDateFilter(this.shortLabel, this.labelId);
  final String shortLabel;
  final String labelId;
}

/// Pilihan pengurutan daftar tugas pada `My Task` dan `Projects`.
enum SynchroTaskSortOption {
  updatedDesc('Terbaru Diubah', 'Terbaru'),
  dueDateAsc('Deadline Terdekat', 'Deadline'),
  priorityDesc('Prioritas Tertinggi', 'Prioritas'),
  titleAsc('Judul (A–Z)', 'A–Z');

  const SynchroTaskSortOption(this.label, this.shortLabel);
  final String label;
  final String shortLabel;
}

/// Spesifikasi lengkap pencarian, filter, dan pengurutan tugas Synchro.
class SynchroTaskFilterSpec {
  const SynchroTaskFilterSpec({
    this.query = '',
    this.status,
    this.priority,
    this.dateFilter = SynchroDateFilter.all,
    this.assignedToMeOnly = false,
    this.sortBy = SynchroTaskSortOption.updatedDesc,
  });

  final String query;
  final SynchroTaskStatus? status;
  final SynchroPriority? priority;
  final SynchroDateFilter dateFilter;
  final bool assignedToMeOnly;
  final SynchroTaskSortOption sortBy;

  int get activeFilterCount =>
      (status != null ? 1 : 0) +
      (priority != null ? 1 : 0) +
      (dateFilter != SynchroDateFilter.all ? 1 : 0) +
      (assignedToMeOnly ? 1 : 0);

  bool get hasAnyFilterOrQuery =>
      query.trim().isNotEmpty ||
      activeFilterCount > 0 ||
      sortBy != SynchroTaskSortOption.updatedDesc;

  SynchroTaskFilterSpec copyWith({
    String? query,
    SynchroTaskStatus? status,
    bool clearStatus = false,
    SynchroPriority? priority,
    bool clearPriority = false,
    SynchroDateFilter? dateFilter,
    bool? assignedToMeOnly,
    SynchroTaskSortOption? sortBy,
  }) {
    return SynchroTaskFilterSpec(
      query: query ?? this.query,
      status: clearStatus ? null : (status ?? this.status),
      priority: clearPriority ? null : (priority ?? this.priority),
      dateFilter: dateFilter ?? this.dateFilter,
      assignedToMeOnly: assignedToMeOnly ?? this.assignedToMeOnly,
      sortBy: sortBy ?? this.sortBy,
    );
  }
}

/// Memeriksa apakah tugas ditugaskan ke pengguna aktif berdasarkan nama / email / prefix email.
bool isTaskAssignedToUser(
  SynchroTaskModel task,
  Iterable<String> userIdentifiers,
) {
  final targets = userIdentifiers
      .map((e) => e.trim().toLowerCase())
      .where((e) => e.isNotEmpty)
      .toSet();
  if (targets.isEmpty || task.assignees.isEmpty) return false;

  for (final rawAssignee in task.assignees) {
    final normalized = rawAssignee.trim().toLowerCase();
    if (normalized.isEmpty) continue;
    if (targets.contains(normalized)) return true;
    final emailPrefix = normalized.contains('@')
        ? normalized.split('@').first.trim()
        : normalized;
    if (targets.contains(emailPrefix)) return true;
  }
  return false;
}

/// Memeriksa apakah tugas melewati tenggat hari ini dan belum selesai.
bool isTaskOverdue(SynchroTaskModel task, DateTime now) {
  if (task.status == SynchroTaskStatus.done) return false;
  final today = DateTime(now.year, now.month, now.day);
  final localDue = task.dueDate.toLocal();
  final dueDay = DateTime(localDue.year, localDue.month, localDue.day);
  return dueDay.isBefore(today);
}

/// Memeriksa apakah tanggal sesuai dengan filter [dateFilter].
bool matchesSynchroDateFilter(
  DateTime dt, {
  required SynchroDateFilter dateFilter,
  required DateTime now,
  bool isCompleted = false,
}) {
  if (dateFilter == SynchroDateFilter.all) return true;
  final today = DateTime(now.year, now.month, now.day);
  final local = dt.toLocal();
  final target = DateTime(local.year, local.month, local.day);
  switch (dateFilter) {
    case SynchroDateFilter.all:
      return true;
    case SynchroDateFilter.overdue:
      return !isCompleted && target.isBefore(today);
    case SynchroDateFilter.today:
      return target == today;
    case SynchroDateFilter.thisWeek:
      final weekStart = today.subtract(Duration(days: today.weekday - 1));
      final weekEnd = weekStart.add(const Duration(days: 6));
      return !target.isBefore(weekStart) && !target.isAfter(weekEnd);
  }
}

int _priorityRank(SynchroPriority priority) => switch (priority) {
      SynchroPriority.urgent => 3,
      SynchroPriority.medium => 2,
      SynchroPriority.normal => 1,
    };

/// Menerapkan pencarian, filter (status, prioritas, tenggat, assignee), dan pengurutan tugas.
List<SynchroTaskModel> applySynchroTaskQuery(
  List<SynchroTaskModel> tasks, {
  required SynchroTaskFilterSpec spec,
  Iterable<String> currentUserIdentifiers = const [],
  DateTime? now,
}) {
  final referenceNow = now ?? DateTime.now();
  final q = spec.query.trim().toLowerCase();

  final result = tasks.where((task) {
    if (spec.status != null && task.status != spec.status) return false;
    if (spec.priority != null && task.priority != spec.priority) return false;
    if (spec.assignedToMeOnly &&
        !isTaskAssignedToUser(task, currentUserIdentifiers)) {
      return false;
    }
    if (!matchesSynchroDateFilter(
      task.dueDate,
      dateFilter: spec.dateFilter,
      now: referenceNow,
      isCompleted: task.status == SynchroTaskStatus.done,
    )) {
      return false;
    }
    if (q.isEmpty) return true;
    return task.title.toLowerCase().contains(q) ||
        task.description.toLowerCase().contains(q) ||
        task.tags.any((tag) => tag.toLowerCase().contains(q)) ||
        task.assignees.any((a) => a.toLowerCase().contains(q));
  }).toList();

  switch (spec.sortBy) {
    case SynchroTaskSortOption.updatedDesc:
      result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    case SynchroTaskSortOption.dueDateAsc:
      result.sort((a, b) {
        final dueCmp = a.dueDate.compareTo(b.dueDate);
        if (dueCmp != 0) return dueCmp;
        return _priorityRank(b.priority).compareTo(_priorityRank(a.priority));
      });
    case SynchroTaskSortOption.priorityDesc:
      result.sort((a, b) {
        final prioCmp =
            _priorityRank(b.priority).compareTo(_priorityRank(a.priority));
        if (prioCmp != 0) return prioCmp;
        return a.dueDate.compareTo(b.dueDate);
      });
    case SynchroTaskSortOption.titleAsc:
      result.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
  }

  return result;
}
