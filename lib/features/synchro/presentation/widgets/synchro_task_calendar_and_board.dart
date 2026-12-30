import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

part 'synchro_task_calendar_card.dart';
part 'synchro_kanban_board.dart';
part 'synchro_spreadsheet_view.dart';
part 'synchro_timeline_view.dart';

enum AllTaskViewMode {
  spreadsheet('Spreadsheet', Icons.table_rows_outlined),
  timeline('Timeline', Icons.view_timeline_outlined),
  kanban('Kanban', Icons.view_kanban_outlined);

  const AllTaskViewMode(this.label, this.icon);
  final String label;
  final IconData icon;
}


/// Segmented switcher 3 mode Synchro (`Spreadsheet | Timeline | Kanban`).
class SynchroViewModeSwitcher extends StatelessWidget {
  const SynchroViewModeSwitcher({
    super.key,
    required this.activeMode,
    required this.onChanged,
  });

  final AllTaskViewMode activeMode;
  final ValueChanged<AllTaskViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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

    return SingleChildScrollView(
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
                isActive: activeMode == mode,
                cardBg: cardBg,
                primaryInk: primaryInk,
                mutedInk: mutedInk,
                onTap: () => onChanged(mode),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bagian All Task bergaya Synchro dengan pengalih 3 tampilan:
/// Spreadsheet | Timeline | Kanban.
class SynchroAllTasksSection extends ConsumerStatefulWidget {
  const SynchroAllTasksSection({
    super.key,
    required this.tasks,
    required this.onTapTask,
    required this.onCreateTaskWithStatus,
    this.onCreateTaskInSection,
    this.meetings = const [],
    this.onTapMeeting,
    this.canEdit = true,
    this.initialViewMode = AllTaskViewMode.kanban,
    this.controlledViewMode,
    this.onViewModeChanged,
    this.showHeader = true,
  });

  final List<SynchroTaskModel> tasks;
  final ValueChanged<SynchroTaskModel> onTapTask;
  final ValueChanged<SynchroTaskStatus> onCreateTaskWithStatus;
  final void Function(SynchroTaskStatus status, String sectionTag)?
      onCreateTaskInSection;
  final List<SynchroMeetingModel> meetings;
  final ValueChanged<SynchroMeetingModel>? onTapMeeting;
  final bool canEdit;
  final AllTaskViewMode initialViewMode;
  final AllTaskViewMode? controlledViewMode;
  final ValueChanged<AllTaskViewMode>? onViewModeChanged;
  final bool showHeader;

  @override
  ConsumerState<SynchroAllTasksSection> createState() =>
      _SynchroAllTasksSectionState();
}

class _SynchroAllTasksSectionState
    extends ConsumerState<SynchroAllTasksSection> {
  late AllTaskViewMode _viewMode;

  @override
  void initState() {
    super.initState();
    _viewMode = widget.controlledViewMode ?? widget.initialViewMode;
  }

  AllTaskViewMode get _effectiveViewMode =>
      widget.controlledViewMode ?? _viewMode;

  void _selectViewMode(AllTaskViewMode mode) {
    if (widget.controlledViewMode == null) {
      setState(() => _viewMode = mode);
    }
    widget.onViewModeChanged?.call(mode);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final commentCounts =
        ref.watch(synchroCommentCountsProvider).value ?? const <String, int>{};
    final attachmentCounts =
        ref.watch(synchroAttachmentCountsProvider).value ??
            const <String, int>{};
    final activeMode = _effectiveViewMode;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeader) ...[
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
              SynchroViewModeSwitcher(
                activeMode: activeMode,
                onChanged: _selectViewMode,
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: switch (activeMode) {
            AllTaskViewMode.kanban => _SynchroKanbanBoard(
                key: const ValueKey('kanban'),
                tasks: widget.tasks,
                commentCounts: commentCounts,
                attachmentCounts: attachmentCounts,
                canEdit: widget.canEdit,
                onTapTask: widget.onTapTask,
                onCreateTaskWithStatus: widget.onCreateTaskWithStatus,
              ),
            AllTaskViewMode.spreadsheet => _SynchroSpreadsheetView(
                key: const ValueKey('spreadsheet'),
                tasks: widget.tasks,
                canEdit: widget.canEdit,
                onTapTask: widget.onTapTask,
                onCreateTaskWithStatus: widget.onCreateTaskWithStatus,
                onCreateTaskInSection: widget.onCreateTaskInSection,
              ),
            AllTaskViewMode.timeline => _SynchroTaskTimelineView(
                key: const ValueKey('timeline'),
                tasks: widget.tasks,
                meetings: widget.meetings,
                onTapTask: widget.onTapTask,
                onTapMeeting: widget.onTapMeeting,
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
    return Semantics(
      button: true,
      selected: isActive,
      label: 'Tampilan ${mode.label}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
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
      ),
    );
  }
}

