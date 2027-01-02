import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/domain/synchro_task_query.dart';

/// Rentang waktu analisis produktivitas.
enum AnalyticsTimeRange {
  days7(7, '7H', '7 Hari Terakhir'),
  days14(14, '14H', '14 Hari Terakhir'),
  days30(30, '30H', '30 Hari Terakhir');

  const AnalyticsTimeRange(this.days, this.shortLabel, this.label);

  final int days;
  final String shortLabel;
  final String label;
}

/// Titik data harian untuk grafik tren penyelesaian & tenggat tugas.
class DailyProductivityPoint {
  const DailyProductivityPoint({
    required this.date,
    required this.shortLabel,
    required this.completedCount,
    required this.dueCount,
  });

  final DateTime date;
  final String shortLabel;
  final int completedCount;
  final int dueCount;
}

/// Ringkasan beban kerja & tingkat penyelesaian per anggota tim.
class AssigneeWorkloadStat {
  const AssigneeWorkloadStat({
    required this.name,
    required this.total,
    required this.completed,
    required this.active,
    required this.overdue,
  });

  final String name;
  final int total;
  final int completed;
  final int active;
  final int overdue;

  double get completionRate => total == 0 ? 0 : completed / total;
  int get completionPercent => (completionRate * 100).round();
}

/// Ringkasan kesehatan per proyek.
class ProjectHealthStat {
  const ProjectHealthStat({
    required this.project,
    required this.totalTasks,
    required this.completedTasks,
    required this.overdueTasks,
  });

  final SynchroProjectModel project;
  final int totalTasks;
  final int completedTasks;
  final int overdueTasks;

  int get effectiveProgress => totalTasks == 0
      ? project.progress
      : ((completedTasks / totalTasks) * 100).round();
}

/// Snapshot lengkap analitik produktivitas workspace.
class SynchroProductivityAnalytics {
  const SynchroProductivityAnalytics({
    required this.range,
    required this.totalTasks,
    required this.completedTasks,
    required this.activeTasks,
    required this.overdueTasks,
    required this.urgentOpenTasks,
    required this.onTimeCompletedCount,
    required this.lateCompletedCount,
    required this.currentStreakDays,
    required this.meetingsInRange,
    required this.dailyTrend,
    required this.statusBreakdown,
    required this.priorityBreakdown,
    required this.workloadByAssignee,
    required this.projectHealth,
  });

  final AnalyticsTimeRange range;
  final int totalTasks;
  final int completedTasks;
  final int activeTasks;
  final int overdueTasks;
  final int urgentOpenTasks;
  final int onTimeCompletedCount;
  final int lateCompletedCount;
  final int currentStreakDays;
  final int meetingsInRange;
  final List<DailyProductivityPoint> dailyTrend;
  final Map<SynchroTaskStatus, int> statusBreakdown;
  final Map<SynchroPriority, int> priorityBreakdown;
  final List<AssigneeWorkloadStat> workloadByAssignee;
  final List<ProjectHealthStat> projectHealth;

  double get completionRate => totalTasks == 0 ? 0 : completedTasks / totalTasks;
  int get completionPercent => (completionRate * 100).round();

  double get onTimeRate {
    final totalDone = onTimeCompletedCount + lateCompletedCount;
    if (totalDone == 0) return 0;
    return onTimeCompletedCount / totalDone;
  }

  int get onTimePercent => (onTimeRate * 100).round();
}

const List<String> _idWeekdays = [
  'Sen',
  'Sel',
  'Rab',
  'Kam',
  'Jum',
  'Sab',
  'Min',
];

DateTime _dayOnly(DateTime dt) {
  final local = dt.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// Menghitung seluruh metrik produktivitas workspace secara murni dan deterministik.
SynchroProductivityAnalytics computeSynchroAnalytics({
  required List<SynchroTaskModel> tasks,
  required List<SynchroProjectModel> projects,
  required List<SynchroMeetingModel> meetings,
  AnalyticsTimeRange range = AnalyticsTimeRange.days7,
  DateTime? now,
}) {
  final refNow = now ?? DateTime.now();
  final today = _dayOnly(refNow);
  final rangeStart = today.subtract(Duration(days: range.days - 1));

  final statusMap = <SynchroTaskStatus, int>{
    for (final s in SynchroTaskStatus.values) s: 0,
  };
  final priorityMap = <SynchroPriority, int>{
    for (final p in SynchroPriority.values) p: 0,
  };

  var completedCount = 0;
  var overdueCount = 0;
  var urgentOpenCount = 0;
  var onTimeDone = 0;
  var lateDone = 0;

  final completedByDay = <DateTime, int>{};
  final dueByDay = <DateTime, int>{};
  final completedDaysSet = <DateTime>{};

  final assigneeAccum = <String, ({int total, int done, int overdue})>{};
  // Agregasi per proyek dalam 1 pass O(T) agar kesehatan proyek O(T + P), bukan O(P * T).
  final projectAccum = <String, ({int total, int done, int overdue})>{};

  for (final task in tasks) {
    statusMap[task.status] = (statusMap[task.status] ?? 0) + 1;
    priorityMap[task.priority] = (priorityMap[task.priority] ?? 0) + 1;

    final dueDay = _dayOnly(task.dueDate);
    dueByDay[dueDay] = (dueByDay[dueDay] ?? 0) + 1;

    final isDone = task.status == SynchroTaskStatus.done;
    final isOverdue = !isDone && dueDay.isBefore(today);

    final projectId = task.projectId;
    if (projectId != null && projectId.isNotEmpty) {
      final prevProj =
          projectAccum[projectId] ?? (total: 0, done: 0, overdue: 0);
      projectAccum[projectId] = (
        total: prevProj.total + 1,
        done: prevProj.done + (isDone ? 1 : 0),
        overdue: prevProj.overdue + (isOverdue ? 1 : 0),
      );
    }

    if (isDone) {
      completedCount++;
      final doneDay = _dayOnly(task.updatedAt);
      completedByDay[doneDay] = (completedByDay[doneDay] ?? 0) + 1;
      completedDaysSet.add(doneDay);

      if (!doneDay.isAfter(dueDay)) {
        onTimeDone++;
      } else {
        lateDone++;
      }
    } else {
      if (isOverdue) overdueCount++;
      if (task.priority == SynchroPriority.urgent) urgentOpenCount++;
    }

    final names = task.assignees
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final effectiveAssignees = names.isEmpty ? const ['Belum Ditugaskan'] : names;
    for (final name in effectiveAssignees) {
      final prev = assigneeAccum[name] ?? (total: 0, done: 0, overdue: 0);
      assigneeAccum[name] = (
        total: prev.total + 1,
        done: prev.done + (isDone ? 1 : 0),
        overdue: prev.overdue + (isOverdue ? 1 : 0),
      );
    }
  }

  // Hitung streak harian berturut-turut (mundur dari hari ini; jika hari ini belum ada,
  // cek dari kemarin agar streak yang sedang berjalan tetap terlihat).
  var streak = 0;
  var cursor = completedDaysSet.contains(today)
      ? today
      : today.subtract(const Duration(days: 1));
  while (completedDaysSet.contains(cursor)) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }

  // Bangun titik grafik harian untuk rentang `range.days`
  final dailyTrend = <DailyProductivityPoint>[];
  for (var i = 0; i < range.days; i++) {
    final day = rangeStart.add(Duration(days: i));
    final label = range.days <= 7
        ? _idWeekdays[day.weekday - 1]
        : '${day.day}/${day.month}';
    dailyTrend.add(
      DailyProductivityPoint(
        date: day,
        shortLabel: label,
        completedCount: completedByDay[day] ?? 0,
        dueCount: dueByDay[day] ?? 0,
      ),
    );
  }

  // Rapat dalam rentang [rangeStart .. today + range.days]
  final meetingsInRange = meetings.where((m) {
    final d = _dayOnly(m.meetingDate);
    return !d.isBefore(rangeStart) && !d.isAfter(today);
  }).length;

  final workload = assigneeAccum.entries
      .map(
        (e) => AssigneeWorkloadStat(
          name: e.key,
          total: e.value.total,
          completed: e.value.done,
          active: e.value.total - e.value.done,
          overdue: e.value.overdue,
        ),
      )
      .toList()
    ..sort((a, b) {
      final activeCmp = b.active.compareTo(a.active);
      if (activeCmp != 0) return activeCmp;
      return b.total.compareTo(a.total);
    });

  final projectHealth = projects.map((project) {
    final acc = projectAccum[project.id] ?? (total: 0, done: 0, overdue: 0);
    return ProjectHealthStat(
      project: project,
      totalTasks: acc.total,
      completedTasks: acc.done,
      overdueTasks: acc.overdue,
    );
  }).toList(growable: false);

  return SynchroProductivityAnalytics(
    range: range,
    totalTasks: tasks.length,
    completedTasks: completedCount,
    activeTasks: tasks.length - completedCount,
    overdueTasks: overdueCount,
    urgentOpenTasks: urgentOpenCount,
    onTimeCompletedCount: onTimeDone,
    lateCompletedCount: lateDone,
    currentStreakDays: streak,
    meetingsInRange: meetingsInRange,
    dailyTrend: dailyTrend,
    statusBreakdown: statusMap,
    priorityBreakdown: priorityMap,
    workloadByAssignee: workload,
    projectHealth: projectHealth,
  );
}
