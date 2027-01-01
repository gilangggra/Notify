import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/ai/presentation/widgets/workspace_qa_sheet.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_analytics.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';

/// Membuka halaman penuh Statistik Produktivitas Workspace.
Future<void> openSynchroAnalyticsScreen(BuildContext context) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, _, _) => const SynchroAnalyticsScreen(),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

/// Kartu ringkas Statistik Produktivitas di Home Dashboard dengan mini-grafik 7 hari.
class SynchroProductivitySummaryCard extends StatelessWidget {
  const SynchroProductivitySummaryCard({
    super.key,
    required this.tasks,
    required this.projects,
    required this.meetings,
    required this.onOpenAnalytics,
  });

  final List<SynchroTaskModel> tasks;
  final List<SynchroProjectModel> projects;
  final List<SynchroMeetingModel> meetings;
  final VoidCallback onOpenAnalytics;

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

    final stats = computeSynchroAnalytics(
      tasks: tasks,
      projects: projects,
      meetings: meetings,
      range: AnalyticsTimeRange.days7,
    );
    final maxBar = stats.dailyTrend.fold<int>(
      1,
      (prev, e) => math.max(prev, math.max(e.completedCount, e.dueCount)),
    );

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        key: const ValueKey('home_productivity_card'),
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onOpenAnalytics,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppPalette.synchroPurpleBgDark
                          : AppPalette.synchroPurpleBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.insights_rounded,
                      size: 16,
                      color: isDark
                          ? AppPalette.synchroPurpleFgDark
                          : AppPalette.synchroPurpleFg,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Statistik Produktivitas',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    'Lihat Detail',
                    style: TextStyle(
                      color: mutedInk,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 17, color: mutedInk),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MiniMetricTile(
                      label: 'Selesai',
                      value: '${stats.completionPercent}%',
                      bg: softFill,
                      fg: primaryInk,
                      muted: mutedInk,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniMetricTile(
                      label: 'Tepat Waktu',
                      value: '${stats.onTimePercent}%',
                      bg: softFill,
                      fg: isDark
                          ? AppPalette.synchroGreenFgDark
                          : AppPalette.synchroGreenFg,
                      muted: mutedInk,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniMetricTile(
                      label: 'Streak',
                      value: '${stats.currentStreakDays} hr',
                      bg: softFill,
                      fg: AppPalette.synchroOrange,
                      muted: mutedInk,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Mini sparkline 7 hari
              SizedBox(
                height: 44,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final day in stats.dailyTrend)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    heightFactor: day.completedCount == 0
                                        ? 0.12
                                        : (day.completedCount / maxBar)
                                            .clamp(0.18, 1.0),
                                    child: Container(
                                      width: 12,
                                      decoration: BoxDecoration(
                                        color: day.completedCount > 0
                                            ? primaryInk
                                            : borderColor,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                day.shortLabel,
                                style: TextStyle(
                                  color: mutedInk,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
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

class _MiniMetricTile extends StatelessWidget {
  const _MiniMetricTile({
    required this.label,
    required this.value,
    required this.bg,
    required this.fg,
    required this.muted,
  });

  final String label;
  final String value;
  final Color bg;
  final Color fg;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              color: fg,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              color: muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Halaman penuh Statistik Produktivitas & Beban Kerja Tim Notify.
class SynchroAnalyticsScreen extends ConsumerStatefulWidget {
  const SynchroAnalyticsScreen({super.key});

  @override
  ConsumerState<SynchroAnalyticsScreen> createState() =>
      _SynchroAnalyticsScreenState();
}

class _SynchroAnalyticsScreenState
    extends ConsumerState<SynchroAnalyticsScreen> {
  AnalyticsTimeRange _range = AnalyticsTimeRange.days7;
  int? _selectedBarIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? AppPalette.synchroBgDark : AppPalette.synchroBgLight;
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

    final tasks =
        ref.watch(synchroTasksProvider).value ?? const <SynchroTaskModel>[];
    final projects =
        ref.watch(synchroProjectsProvider).value ??
            const <SynchroProjectModel>[];
    final meetings =
        ref.watch(synchroMeetingsProvider).value ??
            const <SynchroMeetingModel>[];

    final stats = computeSynchroAnalytics(
      tasks: tasks,
      projects: projects,
      meetings: meetings,
      range: _range,
    );

    final selectedPoint = (_selectedBarIndex != null &&
            _selectedBarIndex! >= 0 &&
            _selectedBarIndex! < stats.dailyTrend.length)
        ? stats.dailyTrend[_selectedBarIndex!]
        : null;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Statistik Produktivitas',
          style: TextStyle(
            color: primaryInk,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Tanya AI tentang Statistik',
            icon: const Icon(Icons.auto_awesome, size: 19),
            onPressed: () => showWorkspaceQaSheet(context: context, ref: ref),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: borderColor),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          32,
        ),
        children: [
          // 1. Selector Rentang Waktu (7H | 14H | 30H)
          Row(
            children: [
              Expanded(
                child: Text(
                  _range.label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: softFill,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final option in AnalyticsTimeRange.values)
                      GestureDetector(
                        onTap: () => setState(() {
                          _range = option;
                          _selectedBarIndex = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _range == option
                                ? primaryInk
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            option.shortLabel,
                            style: TextStyle(
                              color: _range == option
                                  ? (isDark
                                      ? AppPalette.synchroBlack
                                      : Colors.white)
                                  : mutedInk,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. Hero Ring Card (Completion Rate + On-Time + Streak + Overdue)
          _AnalyticsCard(
            cardBg: cardBg,
            borderColor: borderColor,
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  height: 96,
                  child: CustomPaint(
                    painter: _CompletionRingPainter(
                      progress: stats.completionRate,
                      trackColor: borderColor,
                      fillColor: primaryInk,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${stats.completionPercent}%',
                            style: TextStyle(
                              color: primaryInk,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Selesai',
                            style: TextStyle(color: mutedInk, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _HeroStatRow(
                        label: 'Tugas Selesai',
                        value: '${stats.completedTasks} / ${stats.totalTasks}',
                        valueColor: primaryInk,
                        mutedInk: mutedInk,
                      ),
                      const SizedBox(height: 6),
                      _HeroStatRow(
                        label: 'Ketepatan Deadline',
                        value: '${stats.onTimePercent}%',
                        valueColor: isDark
                            ? AppPalette.synchroGreenFgDark
                            : AppPalette.synchroGreenFg,
                        mutedInk: mutedInk,
                      ),
                      const SizedBox(height: 6),
                      _HeroStatRow(
                        label: 'Streak Aktif',
                        value: '${stats.currentStreakDays} hari',
                        valueColor: AppPalette.synchroOrange,
                        mutedInk: mutedInk,
                      ),
                      const SizedBox(height: 6),
                      _HeroStatRow(
                        label: 'Terlambat (Overdue)',
                        value: '${stats.overdueTasks}',
                        valueColor: stats.overdueTasks > 0
                            ? (isDark
                                ? AppPalette.synchroRedFgDark
                                : AppPalette.synchroRedFg)
                            : mutedInk,
                        mutedInk: mutedInk,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Tren Harian (Completed vs Due Bar Chart)
          _AnalyticsCard(
            cardBg: cardBg,
            borderColor: borderColor,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Tren Penyelesaian Tugas',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    _LegendDot(color: primaryInk, label: 'Selesai'),
                    const SizedBox(width: 10),
                    _LegendDot(color: borderColor, label: 'Tenggat'),
                  ],
                ),
                if (selectedPoint != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${selectedPoint.shortLabel} (${selectedPoint.date.day}/${selectedPoint.date.month}): '
                    '${selectedPoint.completedCount} selesai · ${selectedPoint.dueCount} tenggat',
                    style: TextStyle(
                      color: mutedInk,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _DailyTrendBarChart(
                  points: stats.dailyTrend,
                  selectedIndex: _selectedBarIndex,
                  primaryInk: primaryInk,
                  dueColor: borderColor,
                  mutedInk: mutedInk,
                  onTapIndex: (idx) => setState(
                    () => _selectedBarIndex = _selectedBarIndex == idx ? null : idx,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 4. Distribusi Status & Prioritas
          _AnalyticsCard(
            cardBg: cardBg,
            borderColor: borderColor,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Distribusi Status Tugas',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                if (stats.totalTasks == 0)
                  Text(
                    'Belum ada tugas untuk dianalisis.',
                    style: TextStyle(color: mutedInk, fontSize: 12.5),
                  )
                else ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: SizedBox(
                      height: 10,
                      child: Row(
                        children: [
                          for (final st in SynchroTaskStatus.values)
                            if ((stats.statusBreakdown[st] ?? 0) > 0)
                              Expanded(
                                flex: stats.statusBreakdown[st]!,
                                child: Container(
                                  color: synchroStatusStyle(st, isDark).fg,
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final st in SynchroTaskStatus.values)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: synchroStatusStyle(st, isDark).bg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${st.label}: ${stats.statusBreakdown[st] ?? 0}',
                            style: TextStyle(
                              color: synchroStatusStyle(st, isDark).fg,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Divider(height: 1, color: borderColor),
                const SizedBox(height: 12),
                Text(
                  'Distribusi Prioritas',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final pr in SynchroPriority.values)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: synchroPriorityStyle(pr, isDark).bg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${pr.label}: ${stats.priorityBreakdown[pr] ?? 0}',
                          style: TextStyle(
                            color: synchroPriorityStyle(pr, isDark).fg,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 5. Beban Kerja Tim (Workload per Assignee)
          _AnalyticsCard(
            cardBg: cardBg,
            borderColor: borderColor,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Beban Kerja Tim',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                if (stats.workloadByAssignee.isEmpty)
                  Text(
                    'Belum ada penugasan anggota.',
                    style: TextStyle(color: mutedInk, fontSize: 12.5),
                  )
                else
                  for (var i = 0; i < stats.workloadByAssignee.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _WorkloadRow(
                      stat: stats.workloadByAssignee[i],
                      primaryInk: primaryInk,
                      mutedInk: mutedInk,
                      trackColor: softFill,
                    ),
                  ],
              ],
            ),
          ),
          if (stats.projectHealth.isNotEmpty) ...[
            const SizedBox(height: 12),
            // 6. Kesehatan Proyek
            _AnalyticsCard(
              cardBg: cardBg,
              borderColor: borderColor,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Kesehatan Proyek',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < stats.projectHealth.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _ProjectHealthRow(
                      stat: stats.projectHealth[i],
                      primaryInk: primaryInk,
                      mutedInk: mutedInk,
                      trackColor: softFill,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AnalyticsCard extends StatelessWidget {
  const _AnalyticsCard({
    required this.cardBg,
    required this.borderColor,
    required this.child,
  });

  final Color cardBg;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }
}

class _HeroStatRow extends StatelessWidget {
  const _HeroStatRow({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.mutedInk,
  });

  final String label;
  final String value;
  final Color valueColor;
  final Color mutedInk;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: mutedInk, fontSize: 12),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ],
    );
  }
}

class _CompletionRingPainter extends CustomPainter {
  const _CompletionRingPainter({
    required this.progress,
    required this.trackColor,
    required this.fillColor,
  });

  final double progress;
  final Color trackColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 9.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final fillPaint = Paint()
        ..color = fillColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        fillPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CompletionRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.fillColor != fillColor;
  }
}

class _DailyTrendBarChart extends StatelessWidget {
  const _DailyTrendBarChart({
    required this.points,
    required this.selectedIndex,
    required this.primaryInk,
    required this.dueColor,
    required this.mutedInk,
    required this.onTapIndex,
  });

  final List<DailyProductivityPoint> points;
  final int? selectedIndex;
  final Color primaryInk;
  final Color dueColor;
  final Color mutedInk;
  final ValueChanged<int> onTapIndex;

  @override
  Widget build(BuildContext context) {
    final maxVal = points.fold<int>(
      1,
      (prev, e) => math.max(prev, math.max(e.completedCount, e.dueCount)),
    );
    final showEvery = points.length <= 7
        ? 1
        : (points.length <= 14 ? 2 : 5);

    return SizedBox(
      height: 132,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < points.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTapIndex(i),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Flexible(
                              child: FractionallySizedBox(
                                heightFactor: points[i].dueCount == 0
                                    ? 0.06
                                    : (points[i].dueCount / maxVal)
                                        .clamp(0.12, 1.0),
                                child: Container(
                                  width: points.length <= 7 ? 10 : 5,
                                  decoration: BoxDecoration(
                                    color: dueColor,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(width: points.length <= 7 ? 3 : 1),
                            Flexible(
                              child: FractionallySizedBox(
                                heightFactor: points[i].completedCount == 0
                                    ? 0.06
                                    : (points[i].completedCount / maxVal)
                                        .clamp(0.12, 1.0),
                                child: Container(
                                  width: points.length <= 7 ? 10 : 5,
                                  decoration: BoxDecoration(
                                    color: selectedIndex == i
                                        ? AppPalette.synchroOrange
                                        : primaryInk,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 14,
                      child: (i % showEvery == 0 || i == points.length - 1)
                          ? Text(
                              points[i].shortLabel,
                              style: TextStyle(
                                color: selectedIndex == i
                                    ? primaryInk
                                    : mutedInk,
                                fontSize: 9.5,
                                fontWeight: selectedIndex == i
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.visible,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WorkloadRow extends StatelessWidget {
  const _WorkloadRow({
    required this.stat,
    required this.primaryInk,
    required this.mutedInk,
    required this.trackColor,
  });

  final AssigneeWorkloadStat stat;
  final Color primaryInk;
  final Color mutedInk;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final initials =
        stat.name.isEmpty ? '?' : stat.name.substring(0, 1).toUpperCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: primaryInk,
              child: Text(
                initials,
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppPalette.synchroBlack
                      : Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                stat.name,
                style: TextStyle(
                  color: primaryInk,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '${stat.completed}/${stat.total} selesai',
              style: TextStyle(color: mutedInk, fontSize: 11.5),
            ),
            if (stat.overdue > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppPalette.synchroRedBgDark
                      : AppPalette.synchroRedBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${stat.overdue} telat',
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppPalette.synchroRedFgDark
                        : AppPalette.synchroRedFg,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: stat.completionRate,
            minHeight: 6,
            backgroundColor: trackColor,
            color: primaryInk,
          ),
        ),
      ],
    );
  }
}

class _ProjectHealthRow extends StatelessWidget {
  const _ProjectHealthRow({
    required this.stat,
    required this.primaryInk,
    required this.mutedInk,
    required this.trackColor,
  });

  final ProjectHealthStat stat;
  final Color primaryInk;
  final Color mutedInk;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                stat.project.title,
                style: TextStyle(
                  color: primaryInk,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '${stat.effectiveProgress}% (${stat.completedTasks}/${stat.totalTasks})',
              style: TextStyle(color: mutedInk, fontSize: 11.5),
            ),
            if (stat.overdueTasks > 0) ...[
              const SizedBox(width: 6),
              Text(
                '· ${stat.overdueTasks} telat',
                style: TextStyle(
                  color: isDark
                      ? AppPalette.synchroRedFgDark
                      : AppPalette.synchroRedFg,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: stat.effectiveProgress / 100,
            minHeight: 6,
            backgroundColor: trackColor,
            color: stat.overdueTasks > 0
                ? AppPalette.synchroOrange
                : (isDark
                    ? AppPalette.synchroGreenFgDark
                    : AppPalette.synchroGreenFg),
          ),
        ),
      ],
    );
  }
}
