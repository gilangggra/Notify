part of 'synchro_task_calendar_and_board.dart';

/// Kartu Task Calendar bergaya Synchro: grid tanggal horizontal ber-garis putus-putus,
/// pola arsiran diagonal pada kolom fokus/weekend, pin penunjuk vertikal, dan pill event.
class SynchroTaskCalendarCard extends StatefulWidget {
  const SynchroTaskCalendarCard({
    super.key,
    required this.tasks,
    required this.meetings,
    required this.onTapTask,
    required this.onCreateTaskOnDate,
    this.onTapMeeting,
    this.onScheduleMeeting,
    this.canEdit = true,
  });

  final List<SynchroTaskModel> tasks;
  final List<SynchroMeetingModel> meetings;
  final ValueChanged<SynchroTaskModel> onTapTask;
  final ValueChanged<DateTime> onCreateTaskOnDate;
  final ValueChanged<SynchroMeetingModel>? onTapMeeting;
  final VoidCallback? onScheduleMeeting;
  final bool canEdit;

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

    // Kumpulkan event task & meeting yang benar-benar jatuh di dalam jendela tanggal
    final calendarEntries = <_CalendarPillEntry>[];
    for (var i = 0; i < widget.tasks.length && calendarEntries.length < 10; i++) {
      final task = widget.tasks[i];
      final day = _normalizeDay(task.dueDate);
      if (day.isBefore(firstDay) || day.isAfter(lastDay)) {
        continue;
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
      final day = _normalizeDay(m.meetingDate);
      if (day.isBefore(firstDay) || day.isAfter(lastDay)) {
        continue;
      }
      calendarEntries.add(
        _CalendarPillEntry(
          id: m.id,
          day: day,
          label: m.title,
          isHighlightedDark: false,
          isMeeting: true,
          meeting: m,
        ),
      );
    }

    // Urutkan berdasarkan tanggal (start time) sebelum greedy interval partitioning
    // agar jumlah lane selalu minimal dan tidak ada pill yang terlempar ke lane baru sia-sia.
    calendarEntries.sort((a, b) {
      final dayCmp = a.day.compareTo(b.day);
      if (dayCmp != 0) return dayCmp;
      return b.label.length.compareTo(a.label.length);
    });

    // Packing lane anti-tumpuk dengan lookup hari O(1) via selisih tanggal.
    final laneRightEdges = <double>[];
    final positionedEntries =
        <({ _CalendarPillEntry entry, int lane, double left, double width })>[];
    for (final entry in calendarEntries) {
      final dayIdx = entry.day.difference(firstDay).inDays;
      final effectiveIdx =
          (dayIdx >= 0 && dayIdx < days.length) ? dayIdx : 1;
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
    final rawTodayIdx = today.difference(firstDay).inDays;
    final todayIndex =
        (rawTodayIdx >= 0 && rawTodayIdx < days.length) ? rawTodayIdx : -1;
    final selectedEntry = positionedEntries
        .where((p) => p.entry.id == _selectedEventId)
        .firstOrNull;
    final rawSelectedIdx = selectedEntry?.entry.day.difference(firstDay).inDays;
    final pinDayIndex = rawSelectedIdx != null &&
            rawSelectedIdx >= 0 &&
            rawSelectedIdx < days.length
        ? rawSelectedIdx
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
                Expanded(
                  child: Text(
                    'Task Calendar',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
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
                if (widget.canEdit)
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
                              : Colors.black.withValues(alpha: 0.04),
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
                              onTap: widget.canEdit
                                  ? () => widget.onCreateTaskOnDate(day)
                                  : null,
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
                    // Empty CTA jika belum ada task atau meeting pada rentang tanggal ini
                    if (positionedEntries.isEmpty)
                      Positioned(
                        left: 24,
                        top: headerHeight + 36,
                        child: widget.canEdit
                            ? OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: cardBg,
                                  side: BorderSide(color: borderColor),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: () =>
                                    widget.onCreateTaskOnDate(today),
                                icon: const Icon(Icons.add_rounded, size: 16),
                                label: const Text(
                                  'Tambah Tugas ke Kalender',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              )
                            : Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Text(
                                  'Tidak ada jadwal di rentang tanggal ini',
                                  style: TextStyle(
                                    color: mutedInk,
                                    fontSize: 12,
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
        ? AppPalette.ctaBg(isDark)
        : AppPalette.elevatedCard(isDark);
    final pillFg = useDarkFill
        ? AppPalette.ctaFg(isDark)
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
            } else if (entry.meeting != null && widget.onTapMeeting != null) {
              widget.onTapMeeting!(entry.meeting!);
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
    this.meeting,
  });

  final String id;
  final DateTime day;
  final String label;
  final bool isHighlightedDark;
  final bool isMeeting;
  final SynchroTaskModel? task;
  final SynchroMeetingModel? meeting;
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
