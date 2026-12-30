part of 'synchro_task_calendar_and_board.dart';

/// Tampilan Timeline per jam (`09:00 AM`–`03:00 PM`) sesuai referensi Synchro (`00:04`–`00:05`):
/// header jam aktif berwarna hitam pekat + garis indikator vertikal,
/// kolom istirahat `12:00 PM` berarsir diagonal, serta kartu event putih mengambang
/// untuk Tugas maupun Meeting.
class _SynchroTaskTimelineView extends StatefulWidget {
  const _SynchroTaskTimelineView({
    super.key,
    required this.tasks,
    required this.meetings,
    required this.onTapTask,
    this.onTapMeeting,
  });

  final List<SynchroTaskModel> tasks;
  final List<SynchroMeetingModel> meetings;
  final ValueChanged<SynchroTaskModel> onTapTask;
  final ValueChanged<SynchroMeetingModel>? onTapMeeting;

  @override
  State<_SynchroTaskTimelineView> createState() =>
      _SynchroTaskTimelineViewState();
}

class _SynchroTaskTimelineViewState extends State<_SynchroTaskTimelineView> {
  static const List<String> _hourLabels = [
    '09:00 AM',
    '10:00 AM',
    '11:00 AM',
    '12:00 PM',
    '01:00 PM',
    '02:00 PM',
    '03:00 PM',
  ];

  // Default aktif di 10:00 AM mengikuti referensi visual Synchro (00:04).
  int _selectedHourIndex = 1;

  /// Mengonversi teks jam seperti `"10:00 AM"`, `"01:30 PM"`, `"14:00"` menjadi
  /// indeks kolom pecahan relatif terhadap `09:00 AM` (0.0 .. 6.0).
  double? _parseHourOffset(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final match = RegExp(
      r'(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?',
      caseSensitive: false,
    ).firstMatch(raw.trim());
    if (match == null) return null;
    var hour = int.tryParse(match.group(1)!) ?? 9;
    final minute = int.tryParse(match.group(2) ?? '0') ?? 0;
    final meridiem = match.group(3)?.toUpperCase();
    if (meridiem == 'PM' && hour < 12) hour += 12;
    if (meridiem == 'AM' && hour == 12) hour = 0;
    final fractional = (hour - 9) + (minute / 60.0);
    return fractional.clamp(0.0, (_hourLabels.length - 1).toDouble());
  }

  String _formatDefaultRange(double slotOffset) {
    final startTotalMin = (9 * 60 + (slotOffset * 60).round()).clamp(540, 960);
    final endTotalMin = startTotalMin + 45;
    String fmt(int mins) {
      final h24 = (mins ~/ 60) % 24;
      final m = mins % 60;
      final period = h24 >= 12 ? 'PM' : 'AM';
      final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
      return '${h12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $period';
    }

    return '${fmt(startTotalMin)} - ${fmt(endTotalMin)}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroBgLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    if (widget.tasks.isEmpty && widget.meetings.isEmpty) {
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

    const colWidth = 172.0;
    const headerHeight = 44.0;
    const cardHeight = 64.0;
    const laneHeight = 76.0;
    const cardWidth = 250.0;
    final totalWidth = colWidth * _hourLabels.length;

    const fallbackSlots = [0.0, 1.0, 2.0, 4.0, 5.0, 0.5, 1.5];

    final entries = <({
      String title,
      String timeLabel,
      List<String> assignees,
      double slotOffset,
      Color badgeBg,
      Color badgeFg,
      IconData badgeIcon,
      VoidCallback onTap,
    })>[];

    for (var i = 0; i < widget.tasks.length; i++) {
      final task = widget.tasks[i];
      final slot = _parseHourOffset(task.timeSlot) ??
          fallbackSlots[i % fallbackSlots.length];
      final style = synchroStatusStyle(task.status, isDark);
      entries.add((
        title: task.title,
        timeLabel: (task.timeSlot != null && task.timeSlot!.trim().isNotEmpty)
            ? task.timeSlot!.trim()
            : _formatDefaultRange(slot),
        assignees: task.assignees,
        slotOffset: slot,
        badgeBg: style.bg,
        badgeFg: style.fg,
        badgeIcon: style.icon,
        onTap: () => widget.onTapTask(task),
      ));
    }

    for (var i = 0; i < widget.meetings.length; i++) {
      final meeting = widget.meetings[i];
      final slot = _parseHourOffset(meeting.timeRange) ??
          fallbackSlots[(widget.tasks.length + i) % fallbackSlots.length];
      entries.add((
        title: meeting.title,
        timeLabel: meeting.timeRange.trim().isNotEmpty
            ? meeting.timeRange.trim()
            : _formatDefaultRange(slot),
        assignees: meeting.participants,
        slotOffset: slot,
        badgeBg: isDark
            ? AppPalette.synchroBlueBgDark
            : AppPalette.synchroBlueBg,
        badgeFg: isDark
            ? AppPalette.synchroBlueFgDark
            : AppPalette.synchroBlueFg,
        badgeIcon: Icons.videocam_outlined,
        onTap: () => widget.onTapMeeting?.call(meeting),
      ));
    }

    final bodyHeight = (entries.length * laneHeight + 24.0).clamp(220.0, 960.0);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: SizedBox(
          width: totalWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header jam horizontal (09:00 AM .. 03:00 PM)
              Container(
                height: headerHeight,
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border(
                    bottom: BorderSide(color: borderColor, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    for (var c = 0; c < _hourLabels.length; c++)
                      SizedBox(
                        width: colWidth,
                        child: InkWell(
                          onTap: () => setState(() => _selectedHourIndex = c),
                          child: Container(
                            decoration: BoxDecoration(
                              border: c > 0
                                  ? Border(
                                      left: BorderSide(
                                        color: borderColor.withValues(
                                          alpha: 0.65,
                                        ),
                                        width: 0.8,
                                      ),
                                    )
                                  : null,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            alignment: Alignment.center,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 5,
                              ),
                              decoration: _selectedHourIndex == c
                                  ? BoxDecoration(
                                      color: primaryInk,
                                      borderRadius: BorderRadius.circular(6),
                                    )
                                  : null,
                              child: Text(
                                _hourLabels[c],
                                style: TextStyle(
                                  color: _selectedHourIndex == c
                                      ? (isDark
                                          ? AppPalette.synchroBlack
                                          : Colors.white)
                                      : mutedInk,
                                  fontSize: 11.5,
                                  fontWeight: _selectedHourIndex == c
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Grid tubuh Timeline + arsir 12:00 PM + garis indikator aktif + floating event cards
              SizedBox(
                height: bodyHeight,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _HourlyTimelineGridPainter(
                          columnCount: _hourLabels.length,
                          colWidth: colWidth,
                          selectedColumnIndex: _selectedHourIndex,
                          hatchedColumnIndex: 3, // 12:00 PM lunch/break
                          gridColor: borderColor.withValues(alpha: 0.7),
                          hatchColor:
                              mutedInk.withValues(alpha: isDark ? 0.14 : 0.16),
                          hatchBg: softFill.withValues(alpha: 0.55),
                          indicatorColor: primaryInk,
                        ),
                      ),
                    ),
                    for (var i = 0; i < entries.length; i++)
                      Positioned(
                        left: (entries[i].slotOffset * colWidth + 10)
                            .clamp(10.0, totalWidth - cardWidth - 10.0),
                        top: 14.0 + i * laneHeight,
                        width: cardWidth,
                        height: cardHeight,
                        child: _SynchroTimelineEventCard(
                          title: entries[i].title,
                          timeLabel: entries[i].timeLabel,
                          assignees: entries[i].assignees,
                          badgeBg: entries[i].badgeBg,
                          badgeFg: entries[i].badgeFg,
                          badgeIcon: entries[i].badgeIcon,
                          onTap: entries[i].onTap,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HourlyTimelineGridPainter extends CustomPainter {
  const _HourlyTimelineGridPainter({
    required this.columnCount,
    required this.colWidth,
    required this.selectedColumnIndex,
    required this.hatchedColumnIndex,
    required this.gridColor,
    required this.hatchColor,
    required this.hatchBg,
    required this.indicatorColor,
  });

  final int columnCount;
  final double colWidth;
  final int selectedColumnIndex;
  final int hatchedColumnIndex;
  final Color gridColor;
  final Color hatchColor;
  final Color hatchBg;
  final Color indicatorColor;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Kolom istirahat berarsir diagonal (12:00 PM)
    if (hatchedColumnIndex >= 0 && hatchedColumnIndex < columnCount) {
      final hatchRect = Rect.fromLTWH(
        hatchedColumnIndex * colWidth,
        0,
        colWidth,
        size.height,
      );
      canvas.drawRect(hatchRect, Paint()..color = hatchBg);

      canvas.save();
      canvas.clipRect(hatchRect);
      final stripePaint = Paint()
        ..color = hatchColor
        ..strokeWidth = 1.1;
      const step = 12.0;
      for (double offset = -size.height;
          offset < colWidth + size.height;
          offset += step) {
        canvas.drawLine(
          Offset(hatchRect.left + offset, 0),
          Offset(hatchRect.left + offset - size.height, size.height),
          stripePaint,
        );
      }
      canvas.restore();
    }

    // 2. Garis pembatas vertikal tiap kolom jam
    final linePaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.85;
    for (var c = 1; c < columnCount; c++) {
      final x = c * colWidth;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }

    // 3. Garis vertikal hitam pekat pada kolom jam terpilih
    if (selectedColumnIndex >= 0 && selectedColumnIndex < columnCount) {
      final activeX = selectedColumnIndex * colWidth + (colWidth / 2);
      final activePaint = Paint()
        ..color = indicatorColor
        ..strokeWidth = 1.6;
      canvas.drawLine(
        Offset(activeX, 0),
        Offset(activeX, size.height),
        activePaint,
      );
      canvas.drawCircle(
        Offset(activeX, 4),
        3.5,
        Paint()..color = indicatorColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HourlyTimelineGridPainter oldDelegate) {
    return oldDelegate.selectedColumnIndex != selectedColumnIndex ||
        oldDelegate.hatchedColumnIndex != hatchedColumnIndex ||
        oldDelegate.columnCount != columnCount ||
        oldDelegate.gridColor != gridColor;
  }
}

class _SynchroTimelineEventCard extends StatelessWidget {
  const _SynchroTimelineEventCard({
    required this.title,
    required this.timeLabel,
    required this.assignees,
    required this.badgeBg,
    required this.badgeFg,
    required this.badgeIcon,
    required this.onTap,
  });

  final String title;
  final String timeLabel;
  final List<String> assignees;
  final Color badgeBg;
  final Color badgeFg;
  final IconData badgeIcon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Color(isDark ? 0x33000000 : 0x0D000000),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(badgeIcon, size: 17, color: badgeFg),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: primaryInk,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        timeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: mutedInk,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                if (assignees.isNotEmpty)
                  SynchroAvatarStack(
                    names: assignees,
                    size: 20,
                    maxVisible: 2,
                  ),
                const SizedBox(width: 2),
                Icon(Icons.more_horiz, size: 16, color: mutedInk),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
