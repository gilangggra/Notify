import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/domain/synchro_task_query.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_my_tasks_screen.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_task_detail_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_task_calendar_and_board.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_task_detail_modal.dart';

/// Tampilan Projects Board bergaya Synchro (`Projects > ABC Projects - Dashboard`)
/// dengan breadcrumb project switcher, pencarian, kontrol `Spreadsheet | Timeline | Kanban`,
/// filter tanggal (`Today`, `Overdue`), filter status/prioritas/assignee, serta pengurutan.
class SynchroProjectsBoardView extends ConsumerStatefulWidget {
  const SynchroProjectsBoardView({
    super.key,
    required this.canEdit,
    required this.onOpenDrawer,
  });

  final bool canEdit;
  final VoidCallback onOpenDrawer;

  @override
  ConsumerState<SynchroProjectsBoardView> createState() =>
      _SynchroProjectsBoardViewState();
}

class _SynchroProjectsBoardViewState
    extends ConsumerState<SynchroProjectsBoardView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  AllTaskViewMode _viewMode = AllTaskViewMode.spreadsheet;
  SynchroDateFilter _dateScope = SynchroDateFilter.all;
  SynchroTaskStatus? _statusFilter;
  SynchroPriority? _priorityFilter;
  bool _assignedToMeOnly = false;
  SynchroTaskSortOption _sortBy = SynchroTaskSortOption.updatedDesc;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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

    final user = ref.watch(currentUserProvider);
    final actorName = ref.watch(synchroActorNameProvider);
    final projectsAsync = ref.watch(synchroProjectsProvider);
    final allTasks =
        ref.watch(synchroTasksProvider).value ?? const <SynchroTaskModel>[];
    final allMeetings =
        ref.watch(synchroMeetingsProvider).value ??
            const <SynchroMeetingModel>[];
    final unreadInboxCount = ref.watch(synchroUnreadInboxCountProvider);
    final selectedProjectId = ref.watch(selectedProjectIdProvider);

    final displayName = user?.displayName?.trim().isNotEmpty == true
        ? user!.displayName!.trim()
        : actorName;
    final initials =
        displayName.isEmpty ? 'S' : displayName.substring(0, 1).toUpperCase();

    return projectsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Gagal memuat proyek: $err')),
      data: (projects) {
        if (projects.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  8,
                  AppSpacing.md,
                  0,
                ),
                child: Row(
                  children: [
                    SynchroHeaderAvatar(
                      initials: initials,
                      onTap: widget.onOpenDrawer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Projects',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    SynchroHeaderIconButton(
                      tooltip: 'Inbox aktivitas',
                      onPressed: () =>
                          showSynchroInboxSheet(context: context, ref: ref),
                      icon: Icons.notifications_none_rounded,
                      badgeColor: unreadInboxCount > 0
                          ? AppPalette.synchroOrange
                          : null,
                    ),
                    const SizedBox(width: 4),
                    SynchroHeaderIconButton(
                      tooltip: 'Open navigation menu',
                      onPressed: widget.onOpenDrawer,
                      icon: Icons.menu_rounded,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.folder_outlined,
                            size: 42,
                            color: mutedInk,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Belum Ada Proyek',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Buat proyek Synchro untuk mengelola Spreadsheet, Timeline, dan Kanban tim.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: mutedInk,
                            ),
                          ),
                          if (widget.canEdit) ...[
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: primaryInk,
                                foregroundColor: isDark
                                    ? AppPalette.synchroBlack
                                    : Colors.white,
                              ),
                              onPressed: () => showCreateSynchroProjectSheet(
                                context: context,
                                ref: ref,
                              ),
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('New Project'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        final activeProject = projects
                .where((p) => p.id == selectedProjectId)
                .firstOrNull ??
            projects.first;

        final now = DateTime.now();
        final currentUserIdentifiers = <String>{
          displayName,
          actorName,
          if (user != null && user.email.trim().isNotEmpty) user.email.trim(),
          if (user != null && user.email.contains('@'))
            user.email.split('@').first.trim(),
        };
        final projectScopedTasks = allTasks
            .where((t) => t.projectId == activeProject.id)
            .toList(growable: false);
        final projectTasks = applySynchroTaskQuery(
          projectScopedTasks,
          spec: SynchroTaskFilterSpec(
            query: _query,
            status: _statusFilter,
            priority: _priorityFilter,
            dateFilter: _dateScope,
            assignedToMeOnly: _assignedToMeOnly,
            sortBy: _sortBy,
          ),
          currentUserIdentifiers: currentUserIdentifiers,
          now: now,
        );

        final q = _query.trim().toLowerCase();
        final filteredMeetings = allMeetings.where((m) {
          if (!matchesSynchroDateFilter(
            m.meetingDate,
            dateFilter: _dateScope,
            now: now,
          )) {
            return false;
          }
          if (q.isEmpty) return true;
          return m.title.toLowerCase().contains(q) ||
              m.participants.any((p) => p.toLowerCase().contains(q));
        }).toList();

        final activeFilterCount = (_statusFilter != null ? 1 : 0) +
            (_priorityFilter != null ? 1 : 0) +
            (_assignedToMeOnly ? 1 : 0);

        return RefreshIndicator(
          color: primaryInk,
          onRefresh: () =>
              ref.read(workspaceControllerProvider.notifier).sync(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            8,
            AppSpacing.md,
            96,
          ),
          children: [
            // 1. Top Breadcrumb Bar: Avatar + Projects > [Project Switcher] + Share + Inbox + Detail + Drawer
            Row(
              children: [
                SynchroHeaderAvatar(
                  initials: initials,
                  onTap: widget.onOpenDrawer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        flex: 0,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 64),
                          child: Text(
                            'Projects',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: mutedInk,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 15,
                          color: mutedInk,
                        ),
                      ),
                      Expanded(
                        child: PopupMenuButton<String>(
                          tooltip: 'Pilih proyek',
                          onSelected: (value) {
                            if (value == '__new__') {
                              showCreateSynchroProjectSheet(
                                context: context,
                                ref: ref,
                              );
                              return;
                            }
                            ref
                                .read(selectedProjectIdProvider.notifier)
                                .select(value);
                          },
                          itemBuilder: (_) => [
                            for (final p in projects)
                              PopupMenuItem(
                                value: p.id,
                                child: Row(
                                  children: [
                                    Icon(
                                      p.id == activeProject.id
                                          ? Icons.check_circle_rounded
                                          : Icons.folder_outlined,
                                      size: 16,
                                      color: p.id == activeProject.id
                                          ? primaryInk
                                          : mutedInk,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        p.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: p.id == activeProject.id
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (widget.canEdit) ...[
                              const PopupMenuDivider(),
                              const PopupMenuItem(
                                value: '__new__',
                                child: Row(
                                  children: [
                                    Icon(Icons.add_rounded, size: 17),
                                    SizedBox(width: 8),
                                    Text('New Project'),
                                  ],
                                ),
                              ),
                            ],
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: activeProject.isFavorite
                                        ? (isDark
                                            ? AppPalette.synchroPeachBgDark
                                            : AppPalette.synchroPeachBg)
                                        : (isDark
                                            ? AppPalette.synchroBlueBgDark
                                            : AppPalette.synchroBlueBg),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Icon(
                                    activeProject.isFavorite
                                        ? Icons.star_rounded
                                        : Icons.grid_view_rounded,
                                    size: 12,
                                    color: activeProject.isFavorite
                                        ? (isDark
                                            ? AppPalette.synchroPeachFgDark
                                            : AppPalette.synchroPeachFg)
                                        : (isDark
                                            ? AppPalette.synchroBlueFgDark
                                            : AppPalette.synchroBlueFg),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    activeProject.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: primaryInk,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 15,
                                  color: mutedInk,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                SynchroHeaderIconButton(
                  tooltip: 'Bagikan Proyek',
                  onPressed: () => _showShareProjectPopup(
                    context: context,
                    project: activeProject,
                    tasks: projectTasks,
                  ),
                  icon: Icons.share_outlined,
                ),
                const SizedBox(width: 4),
                SynchroHeaderIconButton(
                  tooltip: 'Inbox aktivitas',
                  onPressed: () =>
                      showSynchroInboxSheet(context: context, ref: ref),
                  icon: Icons.notifications_none_rounded,
                  badgeColor: unreadInboxCount > 0
                      ? AppPalette.synchroOrange
                      : null,
                ),
                const SizedBox(width: 4),
                SynchroHeaderIconButton(
                  tooltip: 'Open navigation menu',
                  onPressed: widget.onOpenDrawer,
                  icon: Icons.menu_rounded,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 2. Project Summary Strip: Title, Status, Collaborators, Create Task & Options
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Tooltip(
                        message: 'Lihat & sunting detail proyek',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => showSynchroProjectDetailModal(
                            context: context,
                            project: activeProject,
                          ),
                          child: Text(
                            activeProject.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SynchroStatusPill(
                      status: activeProject.status,
                      compact: true,
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: softFill,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: borderColor),
                      ),
                      child: Text(
                        '${activeProject.progress}%',
                        style: TextStyle(
                          color: primaryInk,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (activeProject.assignees.isNotEmpty) ...[
                      SynchroAvatarStack(
                        names: activeProject.assignees,
                        size: 24,
                        maxVisible: 2,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (widget.canEdit)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppPalette.ctaBg(isDark),
                          foregroundColor: AppPalette.ctaFg(isDark),
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () => showCreateSynchroTaskSheet(
                          context: context,
                          ref: ref,
                          initialProjectId: activeProject.id,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 15),
                        label: const Text(
                          'Create Task',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      tooltip: 'Opsi Proyek',
                      padding: EdgeInsets.zero,
                      onSelected: (value) {
                        if (value == 'detail') {
                          showSynchroProjectDetailModal(
                            context: context,
                            project: activeProject,
                          );
                        } else if (value == 'new_project') {
                          showCreateSynchroProjectSheet(
                            context: context,
                            ref: ref,
                          );
                        } else if (value == 'meeting') {
                          showScheduleSynchroMeetingSheet(
                            context: context,
                            ref: ref,
                          );
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'detail',
                          child: Text('Detail & Sunting Proyek'),
                        ),
                        if (widget.canEdit) ...[
                          const PopupMenuItem(
                            value: 'new_project',
                            child: Text('Buat Proyek Baru'),
                          ),
                          const PopupMenuItem(
                            value: 'meeting',
                            child: Text('Jadwalkan Meeting'),
                          ),
                        ],
                      ],
                      child: Container(
                        width: 32,
                        height: 34,
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: borderColor),
                        ),
                        child: Icon(
                          Icons.more_horiz,
                          size: 18,
                          color: mutedInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 3. Search Bar ("Search projects...")
            SizedBox(
              height: 38,
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                style: const TextStyle(fontSize: 12.5),
                decoration: InputDecoration(
                  hintText: 'Search projects...',
                  hintStyle: TextStyle(color: mutedInk, fontSize: 12.5),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 17,
                    color: mutedInk,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Bersihkan pencarian',
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: mutedInk,
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: cardBg,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    borderSide: BorderSide(color: primaryInk),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 4. Sub-Toolbar: [ Spreadsheet | Timeline | Kanban ] + [ Today v ] + [ Filter ]
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                SynchroViewModeSwitcher(
                  activeMode: _viewMode,
                  onChanged: (mode) => setState(() => _viewMode = mode),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Date Scope Dropdown (All / Overdue / Today / This Week)
                    PopupMenuButton<SynchroDateFilter>(
                      tooltip: 'Rentang tanggal',
                      onSelected: (scope) => setState(() => _dateScope = scope),
                      itemBuilder: (_) => [
                        for (final scope in SynchroDateFilter.values)
                          PopupMenuItem(
                            value: scope,
                            child: Row(
                              children: [
                                Icon(
                                  _dateScope == scope
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  size: 15,
                                ),
                                const SizedBox(width: 8),
                                Text(scope.shortLabel),
                              ],
                            ),
                          ),
                      ],
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: _dateScope != SynchroDateFilter.all
                              ? softFill
                              : cardBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _dateScope != SynchroDateFilter.all
                                ? primaryInk
                                : borderColor,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 13.5,
                              color: primaryInk,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _dateScope.shortLabel,
                              style: TextStyle(
                                color: primaryInk,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 15,
                              color: mutedInk,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Filter Button (Status + Priority + Assigned to Me)
                    PopupMenuButton<String>(
                      tooltip: 'Filter proyek',
                      onSelected: (value) {
                        if (value == 'reset') {
                          setState(() {
                            _statusFilter = null;
                            _priorityFilter = null;
                            _dateScope = SynchroDateFilter.all;
                            _assignedToMeOnly = false;
                            _sortBy = SynchroTaskSortOption.updatedDesc;
                          });
                        } else if (value == 'assigned_me') {
                          setState(
                            () => _assignedToMeOnly = !_assignedToMeOnly,
                          );
                        } else if (value.startsWith('status:')) {
                          final raw = value.substring('status:'.length);
                          setState(() {
                            final st = SynchroTaskStatus.fromValue(raw);
                            _statusFilter = _statusFilter == st ? null : st;
                          });
                        } else if (value.startsWith('priority:')) {
                          final raw = value.substring('priority:'.length);
                          setState(() {
                            final p = SynchroPriority.fromValue(raw);
                            _priorityFilter = _priorityFilter == p ? null : p;
                          });
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'reset',
                          child: Text('Reset Semua Filter'),
                        ),
                        const PopupMenuDivider(),
                        PopupMenuItem(
                          value: 'assigned_me',
                          child: Row(
                            children: [
                              Icon(
                                _assignedToMeOnly
                                    ? Icons.check_box_rounded
                                    : Icons.check_box_outline_blank_rounded,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              const Text('Tugas Saya'),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(),
                        for (final s in SynchroTaskStatus.values)
                          PopupMenuItem(
                            value: 'status:${s.value}',
                            child: Row(
                              children: [
                                Icon(
                                  _statusFilter == s
                                      ? Icons.check_box_rounded
                                      : Icons.check_box_outline_blank_rounded,
                                  size: 16,
                                ),
                                const SizedBox(width: 8),
                                SynchroStatusPill(status: s, compact: true),
                              ],
                            ),
                          ),
                        const PopupMenuDivider(),
                        for (final p in SynchroPriority.values)
                          PopupMenuItem(
                            value: 'priority:${p.value}',
                            child: Row(
                              children: [
                                Icon(
                                  _priorityFilter == p
                                      ? Icons.check_box_rounded
                                      : Icons.check_box_outline_blank_rounded,
                                  size: 16,
                                ),
                                const SizedBox(width: 8),
                                SynchroPriorityPill(
                                  priority: p,
                                  compact: true,
                                ),
                              ],
                            ),
                          ),
                      ],
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: activeFilterCount > 0 ? primaryInk : cardBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: activeFilterCount > 0
                                ? primaryInk
                                : borderColor,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              size: 14,
                              color: activeFilterCount > 0
                                  ? (isDark
                                      ? AppPalette.synchroBlack
                                      : Colors.white)
                                  : primaryInk,
                            ),
                            const SizedBox(width: 5),
                              Text(
                              activeFilterCount > 0
                                  ? 'Filter ($activeFilterCount)'
                                  : 'Filter',
                              style: TextStyle(
                                color: activeFilterCount > 0
                                    ? (isDark
                                        ? AppPalette.synchroBlack
                                        : Colors.white)
                                    : primaryInk,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Sort Button
                    PopupMenuButton<SynchroTaskSortOption>(
                      tooltip: 'Urutkan tugas',
                      onSelected: (opt) => setState(() => _sortBy = opt),
                      itemBuilder: (_) => [
                        for (final opt in SynchroTaskSortOption.values)
                          PopupMenuItem(
                            value: opt,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _sortBy == opt
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  size: 15,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    opt.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        decoration: BoxDecoration(
                          color: _sortBy != SynchroTaskSortOption.updatedDesc
                              ? primaryInk
                              : cardBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _sortBy != SynchroTaskSortOption.updatedDesc
                                ? primaryInk
                                : borderColor,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.swap_vert_rounded,
                              size: 15,
                              color: _sortBy != SynchroTaskSortOption.updatedDesc
                                  ? (isDark
                                      ? AppPalette.synchroBlack
                                      : Colors.white)
                                  : primaryInk,
                            ),
                            if (_sortBy != SynchroTaskSortOption.updatedDesc) ...[
                              const SizedBox(width: 4),
                              Text(
                                _sortBy.shortLabel,
                                style: TextStyle(
                                  color: isDark
                                      ? AppPalette.synchroBlack
                                      : Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (_statusFilter != null ||
                _priorityFilter != null ||
                _assignedToMeOnly ||
                _sortBy != SynchroTaskSortOption.updatedDesc) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (_assignedToMeOnly)
                    _FilterDismissChip(
                      label: 'Tugas Saya',
                      onDismiss: () =>
                          setState(() => _assignedToMeOnly = false),
                    ),
                  if (_statusFilter != null)
                    _FilterDismissChip(
                      label: 'Status: ${_statusFilter!.label}',
                      onDismiss: () => setState(() => _statusFilter = null),
                    ),
                  if (_priorityFilter != null)
                    _FilterDismissChip(
                      label: 'Priority: ${_priorityFilter!.label}',
                      onDismiss: () => setState(() => _priorityFilter = null),
                    ),
                  if (_sortBy != SynchroTaskSortOption.updatedDesc)
                    _FilterDismissChip(
                      label: 'Urut: ${_sortBy.shortLabel}',
                      onDismiss: () => setState(
                        () => _sortBy = SynchroTaskSortOption.updatedDesc,
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),

            if (projectTasks.isEmpty &&
                (_query.trim().isNotEmpty ||
                    _statusFilter != null ||
                    _priorityFilter != null ||
                    _assignedToMeOnly ||
                    _dateScope != SynchroDateFilter.all)) ...[
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: softFill,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: borderColor),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    Text(
                      'Tidak ada tugas yang cocok dengan pencarian atau filter.',
                      style: TextStyle(color: mutedInk, fontSize: 12.5),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primaryInk,
                        side: BorderSide(color: borderColor),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {
                          _query = '';
                          _statusFilter = null;
                          _priorityFilter = null;
                          _assignedToMeOnly = false;
                          _dateScope = SynchroDateFilter.all;
                          _sortBy = SynchroTaskSortOption.updatedDesc;
                        });
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      label: const Text(
                        'Reset Filter',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // 5. Multi-View Board (Spreadsheet | Timeline | Kanban)
            SynchroAllTasksSection(
              tasks: projectTasks,
              meetings: filteredMeetings,
              canEdit: widget.canEdit,
              showHeader: false,
              controlledViewMode: _viewMode,
              onViewModeChanged: (m) => setState(() => _viewMode = m),
              onTapTask: (task) => openSynchroTaskDetailScreen(context, task),
              onTapMeeting: (meeting) => showMeetingDetailPopup(
                context: context,
                ref: ref,
                meeting: meeting,
                canEdit: widget.canEdit,
              ),
              onCreateTaskWithStatus: (status) {
                if (!widget.canEdit) return;
                showCreateSynchroTaskSheet(
                  context: context,
                  ref: ref,
                  initialProjectId: activeProject.id,
                  initialStatus: status,
                );
              },
              onCreateTaskInSection: (status, sectionTag) {
                if (!widget.canEdit) return;
                showCreateSynchroTaskSheet(
                  context: context,
                  ref: ref,
                  initialProjectId: activeProject.id,
                  initialStatus: status,
                  initialTag: sectionTag,
                );
              },
            ),
          ],
          ),
        );
      },
    );
  }

  Future<void> _showShareProjectPopup({
    required BuildContext context,
    required SynchroProjectModel project,
    required List<SynchroTaskModel> tasks,
  }) async {
    final link = 'synchro://project/${project.id}';
    final summary = StringBuffer()
      ..writeln('${project.title} (${tasks.length} tugas)')
      ..writeln('Status: ${project.status.label} · Progress: ${project.progress}%');
    for (final t in tasks.take(12)) {
      summary.writeln('• [${t.status.label}] ${t.title}');
    }

    await showSynchroPopupDialog<void>(
      context: context,
      barrierLabel: 'Bagikan Proyek',
      maxWidth: 440,
      maxHeight: 340,
      builder: (dialogContext) {
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        final softFill = isDark
            ? AppPalette.synchroSoftFillDark
            : AppPalette.synchroSoftFillLight;
        final borderColor = isDark
            ? AppPalette.synchroBorderDark
            : AppPalette.synchroBorderLight;
        final primaryInk =
            isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
        final mutedInk =
            isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SynchroPopupHeader(
              title: 'Bagikan Proyek',
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Bagikan tautan atau ringkasan proyek "${project.title}".',
                    style: TextStyle(color: mutedInk, fontSize: 12.5),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: softFill,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderColor),
                    ),
                    child: Text(
                      link,
                      style: TextStyle(
                        color: primaryInk,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: link));
                            Navigator.of(dialogContext).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Tautan proyek disalin.'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.link_rounded, size: 16),
                          label: const Text('Salin Tautan'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: primaryInk,
                            foregroundColor: isDark
                                ? AppPalette.synchroBlack
                                : Colors.white,
                          ),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: summary.toString()),
                            );
                            Navigator.of(dialogContext).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Ringkasan proyek disalin.'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Salin Ringkasan'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FilterDismissChip extends StatelessWidget {
  const _FilterDismissChip({
    required this.label,
    required this.onDismiss,
  });

  final String label;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroSoftFillLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      onTap: onDismiss,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: softFill,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: primaryInk,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.close_rounded, size: 13, color: primaryInk),
          ],
        ),
      ),
    );
  }
}
