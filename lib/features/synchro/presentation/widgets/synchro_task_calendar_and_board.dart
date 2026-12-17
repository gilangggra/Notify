import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';

enum AllTaskViewMode {
  spreadsheet('Spreadsheet', Icons.table_rows_outlined),
  timeline('Timeline', Icons.view_timeline_outlined),
  kanban('Kanban', Icons.view_kanban_outlined);

  const AllTaskViewMode(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Kartu Task Calendar bergaya Synchro: grid tanggal horizontal ber-garis putus-putus,
/// pola arsiran diagonal pada kolom fokus/weekend, pin penunjuk vertikal, dan pill event.
class SynchroTaskCalendarCard extends StatefulWidget {
  const SynchroTaskCalendarCard({
    super.key,
    required this.tasks,
    required this.meetings,
    required this.onTapTask,
    required this.onCreateTaskOnDate,
    this.onScheduleMeeting,
  });

  final List<SynchroTaskModel> tasks;
  final List<SynchroMeetingModel> meetings;
  final ValueChanged<SynchroTaskModel> onTapTask;
  final ValueChanged<DateTime> onCreateTaskOnDate;
  final VoidCallback? onScheduleMeeting;

  @override
  State<SynchroTaskCalendarCard> createState() =>
      _SynchroTaskCalendarCardState();
}

class _SynchroTaskCalendarCardState extends State<SynchroTaskCalendarCard> {
  static const double _dayColWidth = 104.0;
  static const int _totalDays = 9;
  String? _selectedEventId;
  int _dayOffset = 0;

  DateTime _normalizeDay(DateTime dt) {
    final l = dt.toLocal();
    return DateTime(l.year, l.month, l.day);
  }

  List<DateTime> _buildWindowDays() {
    final today = _normalizeDay(DateTime.now());
    final anchor = today.subtract(const Duration(days: 2)).add(
          Duration(days: _dayOffset),
        );
    return List.generate(
      _totalDays,
      (i) => anchor.add(Duration(days: i)),
    );
  }

  double _estimatePillWidth(String label) {
    return (72.0 + label.length * 6.6).clamp(124.0, 206.0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroSoftFillLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    final days = _buildWindowDays();
    final today = _normalizeDay(DateTime.now());
    final firstDay = days.first;
    final lastDay = days.last;

    // Kumpulkan event task & meeting yang masuk/terdekat di jendela tanggal
    final calendarEntries = <_CalendarPillEntry>[];
    for (var i = 0; i < widget.tasks.length && calendarEntries.length < 10; i++) {
      final task = widget.tasks[i];
      var day = _normalizeDay(task.dueDate);
      if (day.isBefore(firstDay) || day.isAfter(lastDay)) {
        if (_dayOffset == 0) {
          // Tempatkan secara adaptif jika jatuh di luar window default agar tetap terlihat
          day = days[(i + 1) % days.length];
        } else {
          continue;
        }
      }
      calendarEntries.add(
        _CalendarPillEntry(
          id: task.id,
          day: day,
          label: task.title,
          isHighlightedDark:
              task.priority == SynchroPriority.urgent &&
              task.status == SynchroTaskStatus.inProgress,
          isMeeting: false,
          task: task,
        ),
      );
    }
    for (var i = 0;
        i < widget.meetings.length && calendarEntries.length < 12;
        i++) {
      final m = widget.meetings[i];
      var day = _normalizeDay(m.meetingDate);
      if (day.isBefore(firstDay) || day.isAfter(lastDay)) {
        if (_dayOffset == 0) {
          day = today;
        } else {
          continue;
        }
      }
      calendarEntries.add(
        _CalendarPillEntry(
          id: m.id,
          day: day,
          label: m.title,
          isHighlightedDark: false,
          isMeeting: true,
        ),
      );
    }

    // Packing lane anti-tumpuk: pastikan pill di baris yang sama tidak saling menabrak horizontal
    final laneRightEdges = <double>[];
    final positionedEntries =
        <({ _CalendarPillEntry entry, int lane, double left, double width })>[];
    for (final entry in calendarEntries) {
      final dayIdx = days.indexWhere((d) => d == entry.day);
      final effectiveIdx = dayIdx >= 0 ? dayIdx : 1;
      final left = effectiveIdx * _dayColWidth + 8;
      final width = _estimatePillWidth(entry.label);

      var assignedLane = -1;
      for (var lane = 0; lane < laneRightEdges.length; lane++) {
        if (left >= laneRightEdges[lane] + 10) {
          assignedLane = lane;
          laneRightEdges[lane] = left + width;
          break;
        }
      }
      if (assignedLane == -1) {
        assignedLane = laneRightEdges.length;
        laneRightEdges.add(left + width);
      }
      positionedEntries.add((
        entry: entry,
        lane: assignedLane,
        left: left,
        width: width,
      ));
    }

    final laneCount = laneRightEdges.length.clamp(3, 6);
    const headerHeight = 32.0;
    const laneHeight = 42.0;
    final bodyHeight = laneCount * laneHeight + 14;
    final totalCanvasWidth = _dayColWidth * days.length;
    final todayIndex = days.indexWhere((d) => d == today);
    final selectedEntry = positionedEntries
        .where((p) => p.entry.id == _selectedEventId)
        .firstOrNull;
    final pinDayIndex = selectedEntry != null
        ? days.indexWhere((d) => d == selectedEntry.entry.day)
        : todayIndex;
    final hatchIndex = todayIndex >= 0 ? (todayIndex + 2).clamp(0, days.length - 1) : 4;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 4),
            child: Row(
              children: [
                Text(
                  'Task Calendar',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Minggu sebelumnya',
                  onPressed: () => setState(() => _dayOffset -= 5),
                  icon: Icon(Icons.chevron_left_rounded, size: 18, color: mutedInk),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    minimumSize: const Size(28, 28),
                    padding: EdgeInsets.zero,
                  ),
                ),
                if (_dayOffset != 0)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: primaryInk,
                      backgroundColor: softFill,
                      minimumSize: const Size(0, 26),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: () => setState(() => _dayOffset = 0),
                    child: const Text(
                      'Today',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                IconButton(
                  tooltip: 'Minggu berikutnya',
                  onPressed: () => setState(() => _dayOffset += 5),
                  icon: Icon(Icons.chevron_right_rounded, size: 18, color: mutedInk),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    minimumSize: const Size(28, 28),
                    padding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Opsi Task Calendar',
                  padding: EdgeInsets.zero,
                  onSelected: (value) {
                    if (value == 'task') {
                      widget.onCreateTaskOnDate(today);
                    } else if (value == 'meeting') {
                      widget.onScheduleMeeting?.call();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'task',
                      child: Row(
                        children: [
                          Icon(Icons.add_task_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('Tambah Task Hari Ini'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'meeting',
                      child: Row(
                        children: [
                          Icon(Icons.event_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('Jadwalkan Meeting'),
                        ],
                      ),
                    ),
                  ],
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: Icon(Icons.more_horiz, size: 20, color: mutedInk),
                  ),
                ),
              ],
            ),
          ),
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(AppRadius.md),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: SizedBox(
                width: totalCanvasWidth,
                height: headerHeight + bodyHeight,
                child: Stack(
                  children: [
                    // Grid garis putus-putus vertikal & arsiran diagonal kolom fokus
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _TaskCalendarGridPainter(
                          columnCount: days.length,
                          columnWidth: _dayColWidth,
                          headerHeight: headerHeight,
                          hatchedColumnIndex: hatchIndex,
                          lineColor: borderColor,
                          hatchColor: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFF000000).withValues(alpha: 0.04),
                        ),
                      ),
                    ),
                    // Header tanggal per kolom (11 Feb, 12 Feb, ...)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: headerHeight,
                      child: Row(
                        children: [
                          for (final day in days)
                            InkWell(
                              onTap: () => widget.onCreateTaskOnDate(day),
                              child: SizedBox(
                                width: _dayColWidth,
                                child: Center(
                                  child: Text(
                                    formatSynchroDayMonth(day),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: day == today ? primaryInk : mutedInk,
                                      fontWeight: day == today
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Pin indikator vertikal pada kolom hari fokus (gaya referensi 00:01–00:02)
                    if (pinDayIndex >= 0)
                      Positioned(
                        left: pinDayIndex * _dayColWidth + (_dayColWidth * 0.46),
                        top: headerHeight + 2,
                        bottom: 6,
                        child: Column(
                          children: [
                            Expanded(
                              child: Container(
                                width: 1.5,
                                color: primaryInk.withValues(alpha: 0.75),
                              ),
                            ),
                            Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: cardBg,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: primaryInk,
                                  width: 2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    // Empty CTA jika belum ada task atau meeting
                    if (positionedEntries.isEmpty)
                      Positioned(
                        left: 24,
                        top: headerHeight + 36,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: cardBg,
                            side: BorderSide(color: borderColor),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => widget.onCreateTaskOnDate(today),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text(
                            'Tambah Tugas Pertama ke Kalender',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    // Pill event Task & Meeting sepanjang timeline tanpa tumpang tindih
                    for (final item in positionedEntries)
                      _buildCalendarPill(
                        context: context,
                        entry: item.entry,
                        left: item.left,
                        maxWidth: item.width,
                        laneIndex: item.lane,
                        headerHeight: headerHeight,
                        laneHeight: laneHeight,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        primaryInk: primaryInk,
                        isDark: isDark,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarPill({
    required BuildContext context,
    required _CalendarPillEntry entry,
    required double left,
    required double maxWidth,
    required int laneIndex,
    required double headerHeight,
    required double laneHeight,
    required Color cardBg,
    required Color borderColor,
    required Color primaryInk,
    required bool isDark,
  }) {
    final top = headerHeight + 10 + (laneIndex * laneHeight);
    final isSelected = _selectedEventId == entry.id;
    final useDarkFill = entry.isHighlightedDark || isSelected;

    final pillBg = useDarkFill
        ? AppPalette.synchroBlack
        : cardBg;
    final pillFg = useDarkFill
        ? Colors.white
        : primaryInk;
    final pillBorder = entry.isMeeting && !useDarkFill
        ? Border.all(color: primaryInk, width: 1.4)
        : Border.all(color: borderColor, width: 1);

    return Positioned(
      left: left,
      top: top,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            setState(() => _selectedEventId = entry.id);
            if (entry.task != null) {
              widget.onTapTask(entry.task!);
            } else {
              widget.onScheduleMeeting?.call();
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: BoxConstraints(maxWidth: maxWidth),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: pillBg,
              borderRadius: BorderRadius.circular(8),
              border: pillBorder,
              boxShadow: AppShadows.card(isDark),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatSynchroDayMonth(entry.day),
                  style: TextStyle(
                    color: pillFg,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: pillFg.withValues(alpha: useDarkFill ? 0.92 : 0.85),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalendarPillEntry {
  const _CalendarPillEntry({
    required this.id,
    required this.day,
    required this.label,
    required this.isHighlightedDark,
    required this.isMeeting,
    this.task,
  });

  final String id;
  final DateTime day;
  final String label;
  final bool isHighlightedDark;
  final bool isMeeting;
  final SynchroTaskModel? task;
}

class _TaskCalendarGridPainter extends CustomPainter {
  const _TaskCalendarGridPainter({
    required this.columnCount,
    required this.columnWidth,
    required this.headerHeight,
    required this.hatchedColumnIndex,
    required this.lineColor,
    required this.hatchColor,
  });

  final int columnCount;
  final double columnWidth;
  final double headerHeight;
  final int hatchedColumnIndex;
  final Color lineColor;
  final Color hatchColor;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Arsiran diagonal halus pada kolom hari fokus (mengikuti video 00:00)
    if (hatchedColumnIndex >= 0 && hatchedColumnIndex < columnCount) {
      final colLeft = hatchedColumnIndex * columnWidth;
      final rect = Rect.fromLTWH(
        colLeft,
        headerHeight,
        columnWidth,
        size.height - headerHeight,
      );
      canvas.save();
      canvas.clipRect(rect);
      final hatchPaint = Paint()
        ..color = hatchColor
        ..strokeWidth = 1.2;
      const step = 10.0;
      for (double x = rect.left - rect.height; x < rect.right; x += step) {
        canvas.drawLine(
          Offset(x, rect.bottom),
          Offset(x + rect.height, rect.top),
          hatchPaint,
        );
      }
      canvas.restore();
    }

    // 2. Garis putus-putus vertikal antarkolom tanggal
    final dashPaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0;
    const dashLen = 4.0;
    const gapLen = 4.0;
    for (var i = 1; i < columnCount; i++) {
      final x = i * columnWidth;
      double y = headerHeight;
      while (y < size.height) {
        final endY = (y + dashLen).clamp(headerHeight, size.height);
        canvas.drawLine(Offset(x, y), Offset(x, endY), dashPaint);
        y += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TaskCalendarGridPainter oldDelegate) {
    return oldDelegate.hatchedColumnIndex != hatchedColumnIndex ||
        oldDelegate.columnCount != columnCount ||
        oldDelegate.lineColor != lineColor;
  }
}

/// Bagian All Task bergaya Synchro dengan pengalih 3 tampilan:
/// Spreadsheet | Timeline | Kanban (default aktif sesuai video referensi).
class SynchroAllTasksSection extends ConsumerStatefulWidget {
  const SynchroAllTasksSection({
    super.key,
    required this.tasks,
    required this.onTapTask,
    required this.onCreateTaskWithStatus,
  });

  final List<SynchroTaskModel> tasks;
  final ValueChanged<SynchroTaskModel> onTapTask;
  final ValueChanged<SynchroTaskStatus> onCreateTaskWithStatus;

  @override
  ConsumerState<SynchroAllTasksSection> createState() =>
      _SynchroAllTasksSectionState();
}

class _SynchroAllTasksSectionState
    extends ConsumerState<SynchroAllTasksSection> {
  AllTaskViewMode _viewMode = AllTaskViewMode.kanban;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroSoftFillLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    final commentCounts =
        ref.watch(synchroCommentCountsProvider).value ?? const <String, int>{};
    final attachmentCounts =
        ref.watch(synchroAttachmentCountsProvider).value ??
            const <String, int>{};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header All Task + Segmented Tabs (Spreadsheet | Timeline | Kanban)
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text(
              'All Task',
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: softFill,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor, width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final mode in AllTaskViewMode.values)
                      _ViewModeTabButton(
                        mode: mode,
                        isActive: _viewMode == mode,
                        cardBg: cardBg,
                        primaryInk: primaryInk,
                        mutedInk: mutedInk,
                        onTap: () => setState(() => _viewMode = mode),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: switch (_viewMode) {
            AllTaskViewMode.kanban => _SynchroKanbanBoard(
                key: const ValueKey('kanban'),
                tasks: widget.tasks,
                commentCounts: commentCounts,
                attachmentCounts: attachmentCounts,
                onTapTask: widget.onTapTask,
                onCreateTaskWithStatus: widget.onCreateTaskWithStatus,
              ),
            AllTaskViewMode.spreadsheet => _SynchroSpreadsheetView(
                key: const ValueKey('spreadsheet'),
                tasks: widget.tasks,
                onTapTask: widget.onTapTask,
              ),
            AllTaskViewMode.timeline => _SynchroTaskTimelineView(
                key: const ValueKey('timeline'),
                tasks: widget.tasks,
                onTapTask: widget.onTapTask,
              ),
          },
        ),
      ],
    );
  }
}

class _ViewModeTabButton extends StatelessWidget {
  const _ViewModeTabButton({
    required this.mode,
    required this.isActive,
    required this.cardBg,
    required this.primaryInk,
    required this.mutedInk,
    required this.onTap,
  });

  final AllTaskViewMode mode;
  final bool isActive;
  final Color cardBg;
  final Color primaryInk;
  final Color mutedInk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: isActive ? cardBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isActive
              ? const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ]
              : const [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              mode.icon,
              size: 13.5,
              color: isActive ? primaryInk : mutedInk,
            ),
            const SizedBox(width: 4),
            Text(
              mode.label,
              style: TextStyle(
                color: isActive ? primaryInk : mutedInk,
                fontSize: 11,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SynchroKanbanBoard extends ConsumerStatefulWidget {
  const _SynchroKanbanBoard({
    super.key,
    required this.tasks,
    required this.commentCounts,
    required this.attachmentCounts,
    required this.onTapTask,
    required this.onCreateTaskWithStatus,
  });

  final List<SynchroTaskModel> tasks;
  final Map<String, int> commentCounts;
  final Map<String, int> attachmentCounts;
  final ValueChanged<SynchroTaskModel> onTapTask;
  final ValueChanged<SynchroTaskStatus> onCreateTaskWithStatus;

  @override
  ConsumerState<_SynchroKanbanBoard> createState() => _SynchroKanbanBoardState();
}

enum _ColumnSortMode { newest, priority, dueDate }

class _SynchroKanbanBoardState extends ConsumerState<_SynchroKanbanBoard> {
  final Map<SynchroTaskStatus, _ColumnSortMode> _columnSorts = {};

  List<SynchroTaskModel> _sortedColumnTasks(SynchroTaskStatus status) {
    final list = widget.tasks.where((t) => t.status == status).toList();
    final sortMode = _columnSorts[status] ?? _ColumnSortMode.newest;
    switch (sortMode) {
      case _ColumnSortMode.newest:
        break;
      case _ColumnSortMode.priority:
        list.sort((a, b) => b.priority.index.compareTo(a.priority.index));
      case _ColumnSortMode.dueDate:
        list.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : const Color(0xFFF9FAFB);
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final status in SynchroTaskStatus.values)
            _buildColumn(
              context: context,
              status: status,
              colTasks: _sortedColumnTasks(status),
              cardBg: cardBg,
              softFill: softFill,
              borderColor: borderColor,
              mutedInk: mutedInk,
              isDark: isDark,
            ),
        ],
      ),
    );
  }

  Widget _buildColumn({
    required BuildContext context,
    required SynchroTaskStatus status,
    required List<SynchroTaskModel> colTasks,
    required Color cardBg,
    required Color softFill,
    required Color borderColor,
    required Color mutedInk,
    required bool isDark,
  }) {
    return Container(
      width: 274,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: softFill,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SynchroStatusPill(
                    status: status,
                    count: colTasks.length,
                    compact: true,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tambah ke ${status.label}',
                onPressed: () => widget.onCreateTaskWithStatus(status),
                icon: Icon(Icons.add_rounded, size: 18, color: mutedInk),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(28, 28),
                  padding: EdgeInsets.zero,
                ),
              ),
              const SizedBox(width: 2),
              PopupMenuButton<String>(
                tooltip: 'Opsi kolom ${status.label}',
                padding: EdgeInsets.zero,
                onSelected: (value) {
                  if (value == 'add') {
                    widget.onCreateTaskWithStatus(status);
                  } else if (value == 'priority') {
                    setState(
                      () => _columnSorts[status] = _ColumnSortMode.priority,
                    );
                  } else if (value == 'due') {
                    setState(
                      () => _columnSorts[status] = _ColumnSortMode.dueDate,
                    );
                  } else if (value == 'newest') {
                    setState(
                      () => _columnSorts[status] = _ColumnSortMode.newest,
                    );
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'add',
                    child: Text('Tambah ke ${status.label}'),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'newest',
                    child: Text('Urutkan: Terbaru'),
                  ),
                  const PopupMenuItem(
                    value: 'priority',
                    child: Text('Urutkan: Prioritas Tertinggi'),
                  ),
                  const PopupMenuItem(
                    value: 'due',
                    child: Text('Urutkan: Deadline Terdekat'),
                  ),
                ],
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: Icon(Icons.more_horiz, size: 18, color: mutedInk),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (colTasks.isEmpty)
            InkWell(
              onTap: () => widget.onCreateTaskWithStatus(status),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 20,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.add_circle_outline_rounded,
                      size: 20,
                      color: mutedInk,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Belum ada tugas di ${status.label}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: mutedInk, fontSize: 12),
                    ),
                  ],
                ),
              ),
            )
          else
            for (final task in colTasks) ...[
              _SynchroKanbanTaskCard(
                task: task,
                commentCount: widget.commentCounts[task.id] ?? 0,
                attachmentCount: (widget.attachmentCounts[task.id] ?? 0) +
                    (task.attachmentName != null ? 1 : 0),
                onTap: () => widget.onTapTask(task),
                onChangeStatus: (nextStatus) {
                  ref.read(synchroRepositoryProvider).updateTask(
                        id: task.id,
                        status: nextStatus,
                        progress: nextStatus == SynchroTaskStatus.done
                            ? 100
                            : task.progress,
                        workspaceId: task.workspaceId,
                        actorName: ref.read(synchroActorNameProvider),
                        taskTitleForLog: task.title,
                      );
                },
                onDelete: () =>
                    ref.read(synchroRepositoryProvider).deleteTask(task.id),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _SynchroKanbanTaskCard extends StatefulWidget {
  const _SynchroKanbanTaskCard({
    required this.task,
    required this.commentCount,
    required this.attachmentCount,
    required this.onTap,
    required this.onChangeStatus,
    required this.onDelete,
  });

  final SynchroTaskModel task;
  final int commentCount;
  final int attachmentCount;
  final VoidCallback onTap;
  final ValueChanged<SynchroTaskStatus> onChangeStatus;
  final VoidCallback onDelete;

  @override
  State<_SynchroKanbanTaskCard> createState() => _SynchroKanbanTaskCardState();
}

class _SynchroKanbanTaskCardState extends State<_SynchroKanbanTaskCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final trackColor = isDark
        ? AppPalette.synchroBarTrackDark
        : AppPalette.synchroBarTrackLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

    final task = widget.task;
    final subtitle = task.description.trim().isNotEmpty
        ? task.description.trim()
        : (task.tags.isNotEmpty ? task.tags.first : 'Create Wireframe');
    final barColor = synchroProgressColor(task.progress, task.status);

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 110),
        child: Material(
          color: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: borderColor, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Menu tugas',
                        icon: Icon(
                          Icons.more_horiz,
                          size: 18,
                          color: mutedInk,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        onSelected: (value) {
                          if (value == 'delete') {
                            widget.onDelete();
                            return;
                          }
                          final matched = SynchroTaskStatus.values
                              .where((s) => s.value == value)
                              .firstOrNull;
                          if (matched != null) {
                            widget.onChangeStatus(matched);
                          }
                        },
                        itemBuilder: (_) => [
                          for (final s in SynchroTaskStatus.values)
                            PopupMenuItem(
                              value: s.value,
                              child: Text('Pindah ke ${s.label}'),
                            ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Hapus Tugas'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 13,
                        color: mutedInk,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        formatSynchroDueDate(task.dueDate),
                        style: TextStyle(
                          color: mutedInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: primaryInk,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        'Progress : ',
                        style: TextStyle(
                          color: mutedInk,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        '${task.progress}%',
                        style: TextStyle(
                          color: primaryInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            height: 5,
                            color: trackColor,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween<double>(
                                  begin: 0,
                                  end: (task.progress.clamp(0, 100)) / 100.0,
                                ),
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeOutCubic,
                                builder: (_, factor, _) => FractionallySizedBox(
                                  widthFactor: factor,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: barColor,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      SynchroAvatarStack(
                        names: task.assignees,
                        size: 22,
                        maxVisible: 3,
                      ),
                      const Spacer(),
                      Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 13.5,
                        color: mutedInk,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${widget.commentCount}',
                        style: TextStyle(
                          color: primaryInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(
                        Icons.attach_file_rounded,
                        size: 13.5,
                        color: mutedInk,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${widget.attachmentCount}',
                        style: TextStyle(
                          color: primaryInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SynchroSpreadsheetView extends StatelessWidget {
  const _SynchroSpreadsheetView({
    super.key,
    required this.tasks,
    required this.onTapTask,
  });

  final List<SynchroTaskModel> tasks;
  final ValueChanged<SynchroTaskModel> onTapTask;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    if (tasks.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: borderColor),
        ),
        child: Center(
          child: Text(
            'Belum ada tugas untuk ditampilkan di Spreadsheet.',
            style: TextStyle(color: mutedInk),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 42,
          dataRowMinHeight: 48,
          dataRowMaxHeight: 54,
          columnSpacing: 20,
          showCheckboxColumn: false,
          columns: const [
            DataColumn(label: Text('Task Name')),
            DataColumn(label: Text('Status')),
            DataColumn(label: Text('Priority')),
            DataColumn(label: Text('Due Date')),
            DataColumn(label: Text('Progress')),
            DataColumn(label: Text('Assignee')),
          ],
          rows: [
            for (final task in tasks)
              DataRow(
                onSelectChanged: (_) => onTapTask(task),
                cells: [
                  DataCell(
                    Text(
                      task.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  DataCell(SynchroStatusPill(status: task.status, compact: true)),
                  DataCell(
                    SynchroPriorityPill(priority: task.priority, compact: true),
                  ),
                  DataCell(Text(formatSynchroDueDate(task.dueDate))),
                  DataCell(Text('${task.progress}%')),
                  DataCell(SynchroAvatarStack(names: task.assignees, size: 22)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _SynchroTaskTimelineView extends StatelessWidget {
  const _SynchroTaskTimelineView({
    super.key,
    required this.tasks,
    required this.onTapTask,
  });

  final List<SynchroTaskModel> tasks;
  final ValueChanged<SynchroTaskModel> onTapTask;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    if (tasks.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: borderColor),
        ),
        child: Center(
          child: Text(
            'Belum ada tugas untuk ditampilkan di Timeline.',
            style: TextStyle(color: mutedInk),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Column(
        children: [
          for (var i = 0; i < tasks.length; i++) ...[
            if (i > 0) Divider(height: 16, thickness: 1, color: borderColor),
            InkWell(
              onTap: () => onTapTask(tasks[i]),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 64,
                      child: Text(
                        formatSynchroDayMonth(tasks[i].dueDate),
                        style: TextStyle(
                          color: mutedInk,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: synchroStatusStyle(tasks[i].status, isDark).bg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                tasks[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: synchroStatusStyle(
                                    tasks[i].status,
                                    isDark,
                                  ).fg,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${tasks[i].progress}%',
                              style: TextStyle(
                                color: synchroStatusStyle(
                                  tasks[i].status,
                                  isDark,
                                ).fg,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
