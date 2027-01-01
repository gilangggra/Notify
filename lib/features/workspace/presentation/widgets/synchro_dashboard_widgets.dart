import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';

class _DashedVerticalGridPainter extends CustomPainter {
  const _DashedVerticalGridPainter({
    required this.columns,
    required this.color,
  });

  final int columns;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (columns <= 0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var i = 0; i < columns; i++) {
      final x = size.width * ((i + 0.5) / columns);
      double y = 0;
      while (y < size.height) {
        final endY = (y + 3.5).clamp(0.0, size.height);
        canvas.drawLine(Offset(x, y), Offset(x, endY), paint);
        y += 7;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedVerticalGridPainter oldDelegate) =>
      oldDelegate.columns != columns || oldDelegate.color != color;
}

/// 1. Quick Actions 2x2 bergaya Synchro: akses langsung buat Tugas, Proyek, Rapat, atau AI Assistant.
class SynchroQuickActionsSection extends StatelessWidget {
  const SynchroQuickActionsSection({
    super.key,
    required this.canEdit,
    required this.onCreateTask,
    required this.onCreateProject,
    required this.onScheduleMeeting,
    required this.onOpenAiAssistant,
  });

  final bool canEdit;
  final VoidCallback onCreateTask;
  final VoidCallback onCreateProject;
  final VoidCallback onScheduleMeeting;
  final VoidCallback onOpenAiAssistant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Quick Actions',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: mutedInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  canEdit ? 'Synchro Actions' : 'Read-only',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: mutedInk),
                ),
              ),
            ],
          ),
        ),
        if (canEdit) ...[
          Row(
            children: [
              Expanded(
                child: _SynchroActionTile(
                  icon: Icons.add_task_rounded,
                  label: 'Create Task',
                  onTap: onCreateTask,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SynchroActionTile(
                  icon: Icons.create_new_folder_outlined,
                  label: 'New Project',
                  onTap: onCreateProject,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _SynchroActionTile(
                  icon: Icons.event_available_outlined,
                  label: 'Add Meeting',
                  onTap: onScheduleMeeting,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SynchroActionTile(
                  icon: Icons.auto_awesome_outlined,
                  label: 'AI Assistant',
                  onTap: onOpenAiAssistant,
                ),
              ),
            ],
          ),
        ] else
          _SynchroActionTile(
            icon: Icons.auto_awesome_outlined,
            label: 'AI Assistant',
            onTap: onOpenAiAssistant,
          ),
      ],
    );
  }
}

class _SynchroActionTile extends StatelessWidget {
  const _SynchroActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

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

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: softFill,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: borderColor, width: 0.8),
                  ),
                  child: Icon(icon, size: 17, color: primaryInk),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: primaryInk,
                      fontSize: 12.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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

/// 2. Section "Kegiatan Hari Ini" & "Today Projects" Synchro dengan data Proyek & Tugas nyata.
class SynchroTodayProjectsSection extends StatelessWidget {
  const SynchroTodayProjectsSection({
    super.key,
    required this.summary,
    required this.projects,
    required this.tasks,
    required this.commentCounts,
    required this.attachmentCounts,
    required this.canEdit,
    required this.onOpenAgendaSheet,
    required this.onCreateProject,
    required this.onTapProject,
    required this.onTapTask,
  });

  final TodayActivitiesSummary summary;
  final List<SynchroProjectModel> projects;
  final List<SynchroTaskModel> tasks;
  final Map<String, int> commentCounts;
  final Map<String, int> attachmentCounts;
  final bool canEdit;
  final VoidCallback onOpenAgendaSheet;
  final VoidCallback onCreateProject;
  final ValueChanged<SynchroProjectModel> onTapProject;
  final ValueChanged<SynchroTaskModel> onTapTask;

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

    final progressText = summary.totalCount > 0
        ? '${summary.completedCount}/${summary.totalCount} Selesai'
        : '${projects.length + tasks.length} Item';
    final previewAgenda = summary.items.isNotEmpty
        ? 'Agenda: ${summary.items.first.title}'
        : 'Belum ada tugas/agenda untuk hari ini';

    final cards = <Widget>[
      for (final project in projects.take(5))
        _SynchroProjectCarouselCard(
          title: project.title,
          subtitle: project.description.isEmpty
              ? 'Proyek • ${project.status.label}'
              : project.description,
          priority: project.priority,
          progressPct: project.progress,
          assignees: project.assignees,
          isFavorite: project.isFavorite,
          commentCount: commentCounts[project.id] ?? 0,
          attachmentCount: attachmentCounts[project.id] ?? 0,
          icon: Icons.description_outlined,
          onTap: () => onTapProject(project),
        ),
      for (final task in tasks.take(5))
        _SynchroProjectCarouselCard(
          title: task.title,
          subtitle: task.description.isEmpty
              ? 'Task • ${task.status.label}'
              : task.description,
          priority: task.priority,
          progressPct: task.progress,
          assignees: task.assignees,
          isFavorite: false,
          commentCount: commentCounts[task.id] ?? 0,
          attachmentCount: (attachmentCounts[task.id] ?? 0) +
              (task.attachmentName != null ? 1 : 0),
          icon: Icons.description_outlined,
          onTap: () => onTapTask(task),
        ),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Kegiatan Hari Ini',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: summary.totalCount > 0
                              ? (isDark
                                  ? AppPalette.synchroPeachBgDark
                                  : AppPalette.synchroPeachBg)
                              : softFill,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          progressText,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: summary.totalCount > 0
                                ? (isDark
                                    ? AppPalette.synchroPeachFgDark
                                    : AppPalette.synchroPeachFg)
                                : mutedInk,
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    previewAgenda,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: mutedInk,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize:
                          const Size(0, SynchroControlSizes.compactHeight),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                    ),
                    onPressed: onOpenAgendaSheet,
                    child: const Text(
                      'Lihat Agenda',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (canEdit)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppPalette.ctaBg(isDark),
                        foregroundColor: AppPalette.ctaFg(isDark),
                        minimumSize:
                            const Size(0, SynchroControlSizes.compactHeight),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                      ),
                      onPressed: onCreateProject,
                      icon: const Icon(Icons.add_rounded, size: 15),
                      label: const Text(
                        'New Project',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (cards.isNotEmpty) ...[
            const SizedBox(height: 12),
            if (cards.length == 1)
              cards.first
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final cardWidth =
                      (constraints.maxWidth * 0.80).clamp(250.0, 304.0);
                  final textScale = MediaQuery.textScalerOf(context)
                      .scale(1.0)
                      .clamp(1.0, 1.4);
                  final carouselHeight = (186 * textScale).ceilToDouble();
                  return SizedBox(
                    height: carouselHeight,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: cards.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, idx) => SizedBox(
                        width: cardWidth,
                        child: cards[idx],
                      ),
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _SynchroProjectCarouselCard extends StatelessWidget {
  const _SynchroProjectCarouselCard({
    required this.title,
    required this.subtitle,
    required this.priority,
    required this.progressPct,
    required this.assignees,
    required this.isFavorite,
    required this.commentCount,
    required this.attachmentCount,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final SynchroPriority priority;
  final int progressPct;
  final List<String> assignees;
  final bool isFavorite;
  final int commentCount;
  final int attachmentCount;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = AppPalette.elevatedCard(isDark);
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppPalette.synchroSoftFillDark
                          : AppPalette.synchroBgLight,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderColor),
                    ),
                    child: Icon(
                      icon,
                      size: 16,
                      color: isFavorite ? AppPalette.iosYellow : primaryInk,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.more_horiz_rounded,
                    size: 18,
                    color: mutedInk,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  SynchroPriorityPill(priority: priority, compact: true),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: mutedInk,
                  fontSize: 11.5,
                  height: 1.35,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: LinearProgressIndicator(
                        value: (progressPct.clamp(0, 100)) / 100.0,
                        minHeight: 4,
                        backgroundColor: isDark
                            ? AppPalette.synchroBarTrackDark
                            : AppPalette.synchroBarTrackLight,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isDark ? AppPalette.synchroAccentDark : primaryInk,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Progress : $progressPct%',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: mutedInk,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, thickness: 1, color: borderColor),
              const SizedBox(height: 10),
              Row(
                children: [
                  SynchroAvatarStack(
                    names: assignees,
                    size: 22,
                    maxVisible: 3,
                  ),
                  const Spacer(),
                  Icon(Icons.sms_outlined, size: 14, color: mutedInk),
                  const SizedBox(width: 4),
                  Text(
                    '$commentCount',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: mutedInk,
                      fontWeight: FontWeight.w500,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(Icons.link_rounded, size: 15, color: mutedInk),
                  const SizedBox(width: 4),
                  Text(
                    '$attachmentCount',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: mutedInk,
                      fontWeight: FontWeight.w500,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 3. Strip 4 Kartu KPI (2x2 mobile) dari proyek & tugas Synchro nyata; ketuk untuk buka My Tasks.
class SynchroKpiGrid extends StatelessWidget {
  const SynchroKpiGrid({
    super.key,
    required this.projectsCount,
    required this.tasks,
    required this.summary,
    required this.onTapKpiFilter,
  });

  final int projectsCount;
  final List<SynchroTaskModel> tasks;
  final TodayActivitiesSummary summary;
  final ValueChanged<SynchroTaskStatus?> onTapKpiFilter;

  @override
  Widget build(BuildContext context) {
    final activeProjects = projectsCount;
    final totalTasks = tasks.length;
    final inProgressCount = tasks
        .where((t) =>
            t.status == SynchroTaskStatus.inProgress ||
            t.status == SynchroTaskStatus.review)
        .length;
    final completedCount =
        tasks.where((t) => t.status == SynchroTaskStatus.done).length;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _SynchroKpiCard(
                label: 'Total Projects',
                value: '$activeProjects',
                caption: 'Proyek Aktif',
                accentColor:
                    isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg,
                onTap: () => onTapKpiFilter(null),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SynchroKpiCard(
                label: 'Total Task',
                value: '$totalTasks',
                caption: 'Semua Tugas',
                accentColor: AppPalette.synchroOrange,
                onTap: () => onTapKpiFilter(null),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _SynchroKpiCard(
                label: 'In Progress',
                value: '$inProgressCount',
                caption: 'Sedang Berjalan',
                accentColor: isDark
                    ? AppPalette.synchroPurpleFgDark
                    : AppPalette.synchroPurpleFg,
                onTap: () => onTapKpiFilter(SynchroTaskStatus.inProgress),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SynchroKpiCard(
                label: 'Completed',
                value: '$completedCount',
                caption: 'Tugas Selesai',
                accentColor: isDark
                    ? AppPalette.synchroGreenFgDark
                    : AppPalette.synchroGreenFg,
                onTap: () => onTapKpiFilter(SynchroTaskStatus.done),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SynchroKpiCard extends StatelessWidget {
  const _SynchroKpiCard({
    required this.label,
    required this.value,
    required this.caption,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final String value;
  final String caption;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: mutedInk,
                        fontWeight: FontWeight.w500,
                        fontSize: 11.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.more_horiz_rounded,
                    size: 14,
                    color: mutedInk,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    value,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      caption,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: mutedInk,
                        fontSize: 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 4. Time-based Activity Map (00:01–00:03) terhubung langsung ke Tasks, Meetings & Projects nyata.
class SynchroActivityMapCard extends StatefulWidget {
  const SynchroActivityMapCard({
    super.key,
    required this.tasks,
    required this.projects,
    required this.meetings,
    required this.onTapTask,
    required this.onTapProject,
    this.onTapMeeting,
  });

  final List<SynchroTaskModel> tasks;
  final List<SynchroProjectModel> projects;
  final List<SynchroMeetingModel> meetings;
  final ValueChanged<SynchroTaskModel> onTapTask;
  final ValueChanged<SynchroProjectModel> onTapProject;
  final ValueChanged<SynchroMeetingModel>? onTapMeeting;

  @override
  State<SynchroActivityMapCard> createState() => _SynchroActivityMapCardState();
}

class _SynchroActivityMapCardState extends State<SynchroActivityMapCard> {
  static const _ranges = ['Daily', 'Weekly', 'Monthly', 'Yearly'];
  int _selectedRange = 0;
  int _selectedSlotIndex = 3; // 01:00 PM

  List<String> get _slotLabels => switch (_selectedRange) {
        1 => const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'],
        2 => const ['Mgg 1', 'Mgg 2', 'Mgg 3', 'Mgg 4', 'Akhir', 'Rev'],
        3 => const ['Jan', 'Mar', 'Mei', 'Jul', 'Sep', 'Nov'],
        _ => const ['09:00', '10:00', '11:00', '01:00 PM', '02:00', '03:00'],
      };

  double _startFractionForDate(DateTime date, String? slot, int fallbackIndex) {
    final local = date.toLocal();
    return switch (_selectedRange) {
      1 => ((local.weekday - 1) / 6.0).clamp(0.0, 0.48),
      2 => (((local.day - 1) / 30.0) * 0.48).clamp(0.0, 0.48),
      3 => (((local.month - 1) / 11.0) * 0.48).clamp(0.0, 0.48),
      _ => _startFractionForSlot(slot, fallbackIndex),
    };
  }

  bool _inSelectedRange(DateTime date) {
    final now = DateTime.now();
    final d = date.toLocal();
    return switch (_selectedRange) {
      0 => d.year == now.year && d.month == now.month && d.day == now.day,
      1 => d.difference(DateTime(now.year, now.month, now.day)).inDays.abs() <=
          7,
      2 => d.year == now.year && d.month == now.month,
      _ => d.year == now.year,
    };
  }

  double _startFractionForSlot(String? slot, int fallbackIndex) {
    if (slot == null) return 0.1 + (fallbackIndex * 0.18);
    if (slot.contains('09')) return 0.02;
    if (slot.contains('10')) return 0.16;
    if (slot.contains('11')) return 0.30;
    if (slot.contains('01')) return 0.44;
    if (slot.contains('02')) return 0.52;
    return 0.38;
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

    final filteredTasks = widget.tasks
        .where((t) => _inSelectedRange(t.dueDate))
        .toList();
    final visibleTasks =
        filteredTasks.isNotEmpty ? filteredTasks : widget.tasks;
    final filteredProjects = widget.projects
        .where((p) => _inSelectedRange(p.dueDate))
        .toList();
    final visibleProjects =
        filteredProjects.isNotEmpty ? filteredProjects : widget.projects;
    final filteredMeetings = widget.meetings
        .where((m) => _inSelectedRange(m.meetingDate))
        .toList();
    final visibleMeetings =
        filteredMeetings.isNotEmpty ? filteredMeetings : widget.meetings;

    final tracks = <({
      String category,
      String title,
      int pct,
      double startFrac,
      VoidCallback? onTap,
    })>[
      for (var i = 0; i < visibleTasks.take(2).length; i++)
        (
          category: 'Task',
          title: visibleTasks[i].title,
          pct: visibleTasks[i].progress,
          startFrac: _startFractionForDate(
            visibleTasks[i].dueDate,
            visibleTasks[i].timeSlot,
            i,
          ),
          onTap: () => widget.onTapTask(visibleTasks[i]),
        ),
      if (visibleProjects.isNotEmpty)
        (
          category: 'Project',
          title: visibleProjects.first.title,
          pct: visibleProjects.first.progress,
          startFrac: _startFractionForDate(
            visibleProjects.first.dueDate,
            null,
            1,
          ),
          onTap: () => widget.onTapProject(visibleProjects.first),
        ),
      if (visibleMeetings.isNotEmpty)
        (
          category: 'Meeting',
          title: visibleMeetings.first.title,
          pct: 100,
          startFrac: _startFractionForDate(
            visibleMeetings.first.meetingDate,
            visibleMeetings.first.timeRange,
            2,
          ),
          onTap: widget.onTapMeeting != null
              ? () => widget.onTapMeeting!(visibleMeetings.first)
              : null,
        ),
    ];

    if (tracks.isEmpty) {
      tracks.addAll([
        (
          category: 'Design',
          title: 'Buat tugas atau proyek',
          pct: 60,
          startFrac: 0.04,
          onTap: null,
        ),
        (
          category: 'Schedule',
          title: 'Tambahkan jadwal meeting',
          pct: 40,
          startFrac: 0.28,
          onTap: null,
        ),
      ]);
    }

    final slots = _slotLabels;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                'Time-based Activity Map',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    color: softFill,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor, width: 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _ranges.length; i++)
                        GestureDetector(
                          onTap: () => setState(() => _selectedRange = i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _selectedRange == i
                                  ? cardBg
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                              border: _selectedRange == i
                                  ? Border.all(color: borderColor, width: 0.8)
                                  : null,
                            ),
                            child: Text(
                              _ranges[i],
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10.5,
                                color:
                                    _selectedRange == i ? primaryInk : mutedInk,
                                fontWeight: _selectedRange == i
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              const labelWidth = 62.0;
              final trackWidth =
                  (constraints.maxWidth - labelWidth).clamp(160.0, 600.0);
              final markerFraction =
                  ((_selectedSlotIndex + 0.5) / slots.length).clamp(0.1, 0.9);
              final markerLeft = labelWidth + trackWidth * markerFraction;

              return Stack(
                children: [
                  Positioned(
                    left: labelWidth,
                    right: 0,
                    top: 0,
                    bottom: 24,
                    child: CustomPaint(
                      painter: _DashedVerticalGridPainter(
                        columns: slots.length,
                        color: borderColor.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                  Column(
                    children: [
                      for (var i = 0; i < tracks.length; i++) ...[
                        SizedBox(
                          height: 36,
                          child: Row(
                            children: [
                              SizedBox(
                                width: labelWidth,
                                child: Text(
                                  tracks[i].category,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: mutedInk,
                                    fontSize: 11,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (ctx, barBox) {
                                    final startFrac = tracks[i]
                                        .startFrac
                                        .clamp(0.0, 0.48);
                                    const widthFrac = 0.50;
                                    final (bg, fg) = switch (i % 3) {
                                      0 => (
                                          isDark
                                              ? AppPalette.synchroBlueBgDark
                                              : AppPalette.synchroBlueBg,
                                          isDark
                                              ? AppPalette.synchroBlueFgDark
                                              : AppPalette.synchroBlueFg,
                                        ),
                                      1 => (
                                          isDark
                                              ? AppPalette.synchroPeachBgDark
                                              : AppPalette.synchroPeachBg,
                                          isDark
                                              ? AppPalette.synchroPeachFgDark
                                              : AppPalette.synchroPeachFg,
                                        ),
                                      _ => (
                                          isDark
                                              ? AppPalette.synchroPurpleBgDark
                                              : AppPalette.synchroPurpleBg,
                                          isDark
                                              ? AppPalette.synchroPurpleFgDark
                                              : AppPalette.synchroPurpleFg,
                                        ),
                                    };

                                    return Stack(
                                      alignment: Alignment.centerLeft,
                                      children: [
                                        AnimatedPositioned(
                                          duration:
                                              const Duration(milliseconds: 240),
                                          curve: Curves.easeOutCubic,
                                          left: barBox.maxWidth * startFrac,
                                          width: barBox.maxWidth * widthFrac,
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.pill,
                                            ),
                                            onTap: tracks[i].onTap,
                                            child: Container(
                                              height: 28,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: bg,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  AppRadius.pill,
                                                ),
                                              ),
                                              child: Row(
                                                children: [
                                                  CircleAvatar(
                                                    radius: 9,
                                                    backgroundColor: fg,
                                                    child: Text(
                                                      tracks[i].title.trim().isEmpty
                                                          ? '?'
                                                          : tracks[i]
                                                              .title
                                                              .trim()
                                                              .substring(0, 1)
                                                              .toUpperCase(),
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 9,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Expanded(
                                                    child: Text(
                                                      tracks[i].title,
                                                      style: theme.textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                        color: primaryInk,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 10.5,
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 5,
                                                      vertical: 1,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: cardBg.withValues(
                                                        alpha: 0.75,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        AppRadius.pill,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      '${tracks[i].pct}%',
                                                      style: TextStyle(
                                                        color: fg,
                                                        fontSize: 9.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (i < tracks.length - 1) const SizedBox(height: 6),
                      ],
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.only(left: labelWidth),
                        child: Row(
                          children: [
                            for (var s = 0; s < slots.length; s++)
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () =>
                                      setState(() => _selectedSlotIndex = s),
                                  child: Center(
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _selectedSlotIndex == s
                                            ? primaryInk
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        slots[s],
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: _selectedSlotIndex == s
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: _selectedSlotIndex == s
                                              ? (isDark
                                                  ? AppPalette.synchroBlack
                                                  : Colors.white)
                                              : mutedInk,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.clip,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    left: markerLeft - 4,
                    top: 0,
                    bottom: 22,
                    child: IgnorePointer(
                      child: Column(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: cardBg,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: primaryInk,
                                width: 1.8,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Container(
                              width: 1.5,
                              color: primaryInk.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// 5. Milestone Tracker Dual Bar Chart dihitung dari jumlah tugas selesai vs target.
class SynchroMilestoneTrackerCard extends StatefulWidget {
  const SynchroMilestoneTrackerCard({
    super.key,
    required this.tasks,
    required this.projectsCount,
    required this.completedCount,
  });

  final List<SynchroTaskModel> tasks;
  final int projectsCount;
  final int completedCount;

  @override
  State<SynchroMilestoneTrackerCard> createState() =>
      _SynchroMilestoneTrackerCardState();
}

class _SynchroMilestoneTrackerCardState
    extends State<SynchroMilestoneTrackerCard> {
  static const _periods = ['1M', '3M', '6M', '1Y'];
  int _selectedPeriod = 2;
  int _selectedBarIndex = 3;

  static const _monthNames = [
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

  int _bucketCountForPeriod(int period) => switch (period) {
        0 => 4,
        1 => 3,
        3 => 4,
        _ => 6,
      };

  /// Single-pass O(N) aggregation ke seluruh bucket (menggantikan multi-pass B * N).
  List<({String label, int year, int target, int actual})> get _series {
    final now = DateTime.now();
    final bucketCount = _bucketCountForPeriod(_selectedPeriod);
    final targets = List<int>.filled(bucketCount, 0);
    final actuals = List<int>.filled(bucketCount, 0);

    switch (_selectedPeriod) {
      case 0:
        for (final t in widget.tasks) {
          final d = t.dueDate.toLocal();
          if (d.year == now.year && d.month == now.month) {
            final idx = ((d.day - 1) ~/ 7).clamp(0, 3);
            targets[idx]++;
            if (t.status == SynchroTaskStatus.done) actuals[idx]++;
          }
        }
        return [
          for (var w = 0; w < 4; w++)
            (
              label: 'M${w + 1}',
              year: now.year,
              target: targets[w],
              actual: actuals[w],
            ),
        ];
      case 1:
        final months = [
          for (var offset = 2; offset >= 0; offset--)
            DateTime(now.year, now.month - offset, 1),
        ];
        final indexByYm = {
          for (var i = 0; i < months.length; i++)
            months[i].year * 12 + months[i].month: i,
        };
        for (final t in widget.tasks) {
          final d = t.dueDate.toLocal();
          final idx = indexByYm[d.year * 12 + d.month];
          if (idx != null) {
            targets[idx]++;
            if (t.status == SynchroTaskStatus.done) actuals[idx]++;
          }
        }
        return [
          for (var i = 0; i < months.length; i++)
            (
              label: _monthNames[months[i].month - 1],
              year: months[i].year,
              target: targets[i],
              actual: actuals[i],
            ),
        ];
      case 3:
        for (final t in widget.tasks) {
          final d = t.dueDate.toLocal();
          if (d.year == now.year) {
            final idx = ((d.month - 1) ~/ 3).clamp(0, 3);
            targets[idx]++;
            if (t.status == SynchroTaskStatus.done) actuals[idx]++;
          }
        }
        return [
          for (var q = 0; q < 4; q++)
            (
              label: 'Q${q + 1}',
              year: now.year,
              target: targets[q],
              actual: actuals[q],
            ),
        ];
      default:
        final months = [
          for (var offset = 5; offset >= 0; offset--)
            DateTime(now.year, now.month - offset, 1),
        ];
        final indexByYm = {
          for (var i = 0; i < months.length; i++)
            months[i].year * 12 + months[i].month: i,
        };
        for (final t in widget.tasks) {
          final d = t.dueDate.toLocal();
          final idx = indexByYm[d.year * 12 + d.month];
          if (idx != null) {
            targets[idx]++;
            if (t.status == SynchroTaskStatus.done) actuals[idx]++;
          }
        }
        return [
          for (var i = 0; i < months.length; i++)
            (
              label: _monthNames[months[i].month - 1],
              year: months[i].year,
              target: targets[i],
              actual: actuals[i],
            ),
        ];
    }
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
    final barTrack = isDark
        ? AppPalette.synchroBarTrackDark
        : AppPalette.synchroBarTrackLight;

    final data = _series;
    final safeIdx = _selectedBarIndex.clamp(0, data.length - 1);
    final selectedPoint = data[safeIdx];
    final maxVal = data
        .expand((e) => [e.target, e.actual])
        .fold<int>(1, (prev, el) => el > prev ? el : prev);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Milestone Tracker',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  color: softFill,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor, width: 0.8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < _periods.length; i++)
                      GestureDetector(
                        onTap: () => setState(() {
                          _selectedPeriod = i;
                          _selectedBarIndex = _bucketCountForPeriod(i) - 1;
                        }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedPeriod == i
                                ? cardBg
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            border: _selectedPeriod == i
                                ? Border.all(color: borderColor, width: 0.8)
                                : null,
                          ),
                          child: Text(
                            _periods[i],
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color:
                                  _selectedPeriod == i ? primaryInk : mutedInk,
                              fontWeight: _selectedPeriod == i
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppPalette.synchroSoftFillDark
                          : AppPalette.synchroBlack,
                      borderRadius: BorderRadius.circular(8),
                      border: isDark
                          ? Border.all(color: AppPalette.synchroBorderDark)
                          : null,
                      boxShadow: AppShadows.card(isDark),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${selectedPoint.label} ${selectedPoint.year}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppPalette.synchroGreenFgDark
                                : AppPalette.synchroGreenFg,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Target: ${selectedPoint.target}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: AppPalette.synchroOrange,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Actual: ${selectedPoint.actual}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < data.length; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _selectedBarIndex = i),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 240),
                                  curve: Curves.easeOutCubic,
                                  width: 11,
                                  height: (88 * (data[i].target / maxVal))
                                      .clamp(
                                        data[i].target == 0 ? 4.0 : 10.0,
                                        88.0,
                                      ),
                                  decoration: BoxDecoration(
                                    color: safeIdx == i ? primaryInk : barTrack,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(4),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 240),
                                  curve: Curves.easeOutCubic,
                                  width: 11,
                                  height: (88 * (data[i].actual / maxVal))
                                      .clamp(
                                        data[i].actual == 0 ? 4.0 : 8.0,
                                        88.0,
                                      ),
                                  decoration: BoxDecoration(
                                    color: safeIdx == i
                                        ? AppPalette.synchroOrangeBright
                                        : AppPalette.synchroOrange
                                            .withValues(alpha: 0.78),
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(4),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            data[i].label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: safeIdx == i ? primaryInk : mutedInk,
                              fontWeight: safeIdx == i
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontSize: 11,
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
    );
  }
}

/// 6. Kartu "Upcoming Meeting" & "Team" bergaya Synchro.
class SynchroUpcomingMeetingsCard extends StatelessWidget {
  const SynchroUpcomingMeetingsCard({
    super.key,
    required this.meetings,
    required this.canEdit,
    required this.onScheduleMeeting,
    required this.onDeleteMeeting,
  });

  final List<SynchroMeetingModel> meetings;
  final bool canEdit;
  final VoidCallback onScheduleMeeting;
  final ValueChanged<String> onDeleteMeeting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Upcoming Meeting',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
              const Spacer(),
              if (canEdit)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: onScheduleMeeting,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Meeting', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (meetings.isEmpty)
            Text(
              'Belum ada jadwal rapat. Ketuk "+ Meeting" untuk menambahkan.',
              style: theme.textTheme.bodySmall?.copyWith(color: mutedInk),
            )
          else
            ...() {
              final now = DateTime.now();
              final todayStart = DateTime(now.year, now.month, now.day);
              final upcoming = meetings
                  .where((m) => !m.meetingDate.toLocal().isBefore(todayStart))
                  .take(3)
                  .toList();
              final visibleMeetings =
                  upcoming.isNotEmpty ? upcoming : meetings.take(3).toList();
              return [
                for (var i = 0; i < visibleMeetings.length; i++) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: EdgeInsets.only(
                      bottom: i < visibleMeetings.length - 1 ? 8 : 0,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppPalette.synchroSoftFillDark
                              .withValues(alpha: 0.45)
                          : AppPalette.synchroBgLight,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    visibleMeetings[i].title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${formatShortIndonesianDate(visibleMeetings[i].meetingDate)} • ${visibleMeetings[i].timeRange}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: mutedInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (canEdit)
                              IconButton(
                                tooltip: 'Hapus meeting',
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    onDeleteMeeting(visibleMeetings[i].id),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 17,
                                  color: mutedInk,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Divider(height: 1, thickness: 1, color: borderColor),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            SynchroAvatarStack(
                              names: visibleMeetings[i].participants.isEmpty
                                  ? const ['G', 'K']
                                  : visibleMeetings[i].participants,
                              size: 20,
                              maxVisible: 3,
                            ),
                            const Spacer(),
                            Icon(
                              Icons.people_outline_rounded,
                              size: 14,
                              color: mutedInk,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${visibleMeetings[i].participants.length}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: mutedInk,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Icon(Icons.link_rounded, size: 14, color: mutedInk),
                            const SizedBox(width: 4),
                            Text(
                              '${visibleMeetings[i].attachmentCount}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: mutedInk,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ];
            }(),
        ],
      ),
    );
  }
}

/// 7. Kartu "Activity" bergaya Synchro: menampilkan ActivityLogs nyata.
class SynchroRecentActivityFeedCard extends StatelessWidget {
  const SynchroRecentActivityFeedCard({
    super.key,
    required this.activities,
    required this.onOpenInbox,
  });

  final List<SynchroActivityModel> activities;
  final VoidCallback onOpenInbox;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
    final linkColor =
        isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Activity',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: onOpenInbox,
                child: Text(
                  'Inbox',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: linkColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (activities.isNotEmpty) ...[
            for (var i = 0; i < activities.take(4).length; i++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: theme.textTheme.bodySmall,
                        children: [
                          TextSpan(
                            text: '${activities[i].actorName} ',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(text: '${activities[i].actionText} '),
                          TextSpan(
                            text: activities[i].targetTitle,
                            style: TextStyle(
                              color: linkColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatShortIndonesianDate(activities[i].createdAt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: mutedInk,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (i < activities.take(4).length - 1)
                Divider(height: 1, thickness: 1, color: borderColor),
            ],
          ] else
            Text(
              'Belum ada aktivitas di workspace ini.',
              style: theme.textTheme.bodySmall?.copyWith(color: mutedInk),
            ),
        ],
      ),
    );
  }
}

/// 8. Kartu "Team" bergaya Synchro: menampilkan anggota aktif workspace & akses Invite.
class SynchroTeamCard extends StatelessWidget {
  const SynchroTeamCard({
    super.key,
    required this.members,
    required this.canEdit,
    required this.onInvite,
  });

  final List<({String name, String role})> members;
  final bool canEdit;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Team',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
              const Spacer(),
              if (canEdit)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: onInvite,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 15),
                  label: const Text('Invite', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < members.take(4).length; i++) ...[
            InkWell(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              onTap: canEdit ? onInvite : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor:
                          synchroAssigneeChipColors(members[i].name, isDark).bg,
                      child: Text(
                        members[i].name.isEmpty
                            ? 'U'
                            : members[i].name.substring(0, 1).toUpperCase(),
                        style: TextStyle(
                          color:
                              synchroAssigneeChipColors(members[i].name, isDark)
                                  .fg,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            members[i].name,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            members[i].role,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: mutedInk,
                              fontSize: 11,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (canEdit)
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: mutedInk,
                      ),
                  ],
                ),
              ),
            ),
            if (i < members.take(4).length - 1)
              Divider(height: 1, thickness: 1, color: borderColor),
          ],
        ],
      ),
    );
  }
}
