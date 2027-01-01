import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/domain/synchro_task_query.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_inbox_screen.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_task_detail_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_task_calendar_and_board.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/global_search_sheet.dart';
import 'package:notify/features/workspace/presentation/widgets/workspace_members_sheet.dart';

/// Tab view "My Task" terintegrasi langsung di Bottom Navbar (`WorkspaceHomeScreen`)
/// sehingga Bottom Navbar tetap tampil dan menyorot tab `My Task` saat aktif.
class SynchroMyTasksTabView extends ConsumerStatefulWidget {
  const SynchroMyTasksTabView({
    super.key,
    required this.onOpenDrawer,
    required this.onOpenWorkspaceSwitcher,
    this.showCustomHeader = true,
  });

  final VoidCallback onOpenDrawer;
  final VoidCallback onOpenWorkspaceSwitcher;
  final bool showCustomHeader;

  @override
  ConsumerState<SynchroMyTasksTabView> createState() =>
      _SynchroMyTasksTabViewState();
}

class _SynchroMyTasksTabViewState extends ConsumerState<SynchroMyTasksTabView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  SynchroPriority? _priorityFilter;
  SynchroDateFilter _dateFilter = SynchroDateFilter.all;
  bool _assignedToMeOnly = false;
  SynchroTaskSortOption _sortBy = SynchroTaskSortOption.updatedDesc;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _resetAllFilters() {
    _searchCtrl.clear();
    setState(() {
      _query = '';
      _priorityFilter = null;
      _dateFilter = SynchroDateFilter.all;
      _assignedToMeOnly = false;
      _sortBy = SynchroTaskSortOption.updatedDesc;
    });
    ref.read(myTaskStatusFilterProvider.notifier).select(null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final workspace = ref.watch(activeWorkspaceProvider).value;
    final members =
        ref.watch(activeWorkspaceMembersProvider).value ?? const [];
    final user = ref.watch(currentUserProvider);
    final tasksAsync = ref.watch(synchroTasksProvider);
    final meetings =
        ref.watch(synchroMeetingsProvider).value ??
            const <SynchroMeetingModel>[];
    final unreadInboxCount = ref.watch(synchroUnreadInboxCountProvider);
    final role = ref.watch(activeWorkspaceRoleProvider);
    final canEdit = role.canEdit;
    final canManageMembers = role.canManageMembers;
    final actorName = ref.watch(synchroActorNameProvider);
    final statusFilter = ref.watch(myTaskStatusFilterProvider);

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

    final displayName = user?.displayName?.trim().isNotEmpty == true
        ? user!.displayName!.trim()
        : actorName;
    final initials =
        displayName.isEmpty ? 'S' : displayName.substring(0, 1).toUpperCase();

    final collaboratorNames = <String>{
      displayName,
      for (final m in members) m.email.split('@').first,
    }.toList();

    final currentUserIdentifiers = <String>{
      displayName,
      actorName,
      if (user != null && user.email.trim().isNotEmpty) user.email.trim(),
      if (user != null && user.email.contains('@'))
        user.email.split('@').first.trim(),
    };

    return tasksAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Gagal memuat tugas: $err')),
      data: (tasks) {
        final now = DateTime.now();
        final filterSpec = SynchroTaskFilterSpec(
          query: _query,
          status: statusFilter,
          priority: _priorityFilter,
          dateFilter: _dateFilter,
          assignedToMeOnly: _assignedToMeOnly,
          sortBy: _sortBy,
        );
        final filtered = applySynchroTaskQuery(
          tasks,
          spec: filterSpec,
          currentUserIdentifiers: currentUserIdentifiers,
          now: now,
        );
        final overdueCount = tasks.where((t) => isTaskOverdue(t, now)).length;
        final popupFilterCount =
            (statusFilter != null ? 1 : 0) + (_priorityFilter != null ? 1 : 0);

        final lastUpdatedLabel = _formatRelativeUpdate(tasks);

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
            if (widget.showCustomHeader) ...[
              // Top Bar: Avatar + Breadcrumb (Synchro > My Task) + Search/Inbox/Invite/Drawer
              Row(
                children: [
                  SynchroHeaderAvatar(
                    initials: initials,
                    onTap: widget.onOpenDrawer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => InkWell(
                        onTap: widget.onOpenWorkspaceSwitcher,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  workspace?.name ?? 'Synchro',
                                  style: TextStyle(
                                    color: primaryInk,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (box.maxWidth >= 32) ...[
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 15,
                                  color: mutedInk,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  SynchroHeaderIconButton(
                    tooltip: 'Cari global',
                    onPressed: () =>
                        showGlobalSearchSheet(context: context, ref: ref),
                    icon: Icons.search_rounded,
                  ),
                  const SizedBox(width: 4),
                  SynchroHeaderIconButton(
                    tooltip: 'Bagikan My Task',
                    onPressed: () => _showShareBoardPopup(
                      context: context,
                      workspaceName: workspace?.name ?? 'Synchro',
                      workspaceId: workspace?.id ?? 'local',
                      tasks: filtered,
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
                  if (workspace != null && canManageMembers) ...[
                    const SizedBox(width: 4),
                    SynchroInviteButton(
                      onPressed: () => showWorkspaceMembersPopup(
                        context: context,
                        workspace: workspace,
                      ),
                    ),
                  ],
                  const SizedBox(width: 4),
                  SynchroHeaderIconButton(
                    tooltip: 'Open navigation menu',
                    onPressed: widget.onOpenDrawer,
                    icon: Icons.menu_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            // Sub-header: My Task + status aktif + Collaborators + Create Task CTA
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'My Task',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 21,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppPalette.synchroGreenFgDark
                            : AppPalette.synchroGreenFg,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      lastUpdatedLabel,
                      style: TextStyle(
                        color: mutedInk,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SynchroAvatarStack(
                      names: collaboratorNames,
                      size: 24,
                      maxVisible: 2,
                    ),
                    if (canEdit) ...[
                      const SizedBox(width: 8),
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
                    ],
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      tooltip: 'Menu My Task',
                      padding: EdgeInsets.zero,
                      onSelected: (value) {
                        if (value == 'meeting') {
                          showScheduleSynchroMeetingSheet(
                            context: context,
                            ref: ref,
                          );
                        } else if (value == 'share') {
                          _showShareBoardPopup(
                            context: context,
                            workspaceName: workspace?.name ?? 'Synchro',
                            workspaceId: workspace?.id ?? 'local',
                            tasks: filtered,
                          );
                        } else if (value == 'reset') {
                          _resetAllFilters();
                        }
                      },
                      itemBuilder: (_) => [
                        if (canEdit)
                          const PopupMenuItem(
                            value: 'meeting',
                            child: Text('Jadwalkan Meeting'),
                          ),
                        const PopupMenuItem(
                          value: 'share',
                          child: Text('Bagikan Ringkasan Board'),
                        ),
                        const PopupMenuItem(
                          value: 'reset',
                          child: Text('Reset Pencarian & Filter'),
                        ),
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

            // Search bar ramping + Filter Status Popup (mengikuti desain bersih video)
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _query = v),
                      style: const TextStyle(fontSize: 12.5),
                      decoration: InputDecoration(
                        hintText: 'Search task...',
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
                ),
                const SizedBox(width: 6),
                PopupMenuButton<String>(
                  tooltip: 'Filter status',
                  onSelected: (value) {
                    if (value == 'reset') {
                      _resetAllFilters();
                      return;
                    }
                    if (value == 'status:all') {
                      ref
                          .read(myTaskStatusFilterProvider.notifier)
                          .select(null);
                      return;
                    }
                    if (value.startsWith('status:')) {
                      final st = SynchroTaskStatus.fromValue(
                        value.substring('status:'.length),
                      );
                      ref
                          .read(myTaskStatusFilterProvider.notifier)
                          .select(statusFilter == st ? null : st);
                      return;
                    }
                    if (value.startsWith('priority:')) {
                      final pr = SynchroPriority.fromValue(
                        value.substring('priority:'.length),
                      );
                      setState(() {
                        _priorityFilter = _priorityFilter == pr ? null : pr;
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
                      value: 'status:all',
                      child: Row(
                        children: [
                          Icon(
                            statusFilter == null
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          const Text('Semua Status'),
                        ],
                      ),
                    ),
                    for (final st in SynchroTaskStatus.values)
                      PopupMenuItem(
                        value: 'status:${st.value}',
                        child: Row(
                          children: [
                            Icon(
                              statusFilter == st
                                  ? Icons.check_box_rounded
                                  : Icons.check_box_outline_blank_rounded,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            SynchroStatusPill(status: st, compact: true),
                          ],
                        ),
                      ),
                    const PopupMenuDivider(),
                    for (final pr in SynchroPriority.values)
                      PopupMenuItem(
                        value: 'priority:${pr.value}',
                        child: Row(
                          children: [
                            Icon(
                              _priorityFilter == pr
                                  ? Icons.check_box_rounded
                                  : Icons.check_box_outline_blank_rounded,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            SynchroPriorityPill(priority: pr, compact: true),
                          ],
                        ),
                      ),
                  ],
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: popupFilterCount > 0
                          ? AppPalette.ctaBg(isDark)
                          : (isDark ? AppPalette.synchroSoftFillDark : cardBg),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                        color: popupFilterCount > 0
                            ? AppPalette.ctaBg(isDark)
                            : borderColor,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 16,
                          color: popupFilterCount > 0
                              ? AppPalette.ctaFg(isDark)
                              : primaryInk,
                        ),
                        if (popupFilterCount > 0) ...[
                          const SizedBox(width: 4),
                          Text(
                            '$popupFilterCount',
                            style: TextStyle(
                              color: AppPalette.ctaFg(isDark),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<SynchroTaskSortOption>(
                  tooltip: 'Urutkan tugas',
                  onSelected: (option) => setState(() => _sortBy = option),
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
                              size: 16,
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
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      color: _sortBy != SynchroTaskSortOption.updatedDesc
                          ? primaryInk
                          : cardBg,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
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
                          size: 17,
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
            const SizedBox(height: 8),

            // Quick Filter Chips (Tugas Saya, Terlambat, Hari Ini, Minggu Ini, Urgent)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _QuickFilterPill(
                    label: 'Tugas Saya',
                    icon: Icons.person_outline_rounded,
                    selected: _assignedToMeOnly,
                    isDark: isDark,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    primaryInk: primaryInk,
                    onTap: () => setState(
                      () => _assignedToMeOnly = !_assignedToMeOnly,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _QuickFilterPill(
                    label: overdueCount > 0
                        ? 'Terlambat ($overdueCount)'
                        : 'Terlambat',
                    icon: Icons.schedule_rounded,
                    selected: _dateFilter == SynchroDateFilter.overdue,
                    accentDanger: overdueCount > 0,
                    isDark: isDark,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    primaryInk: primaryInk,
                    onTap: () => setState(() {
                      _dateFilter = _dateFilter == SynchroDateFilter.overdue
                          ? SynchroDateFilter.all
                          : SynchroDateFilter.overdue;
                    }),
                  ),
                  const SizedBox(width: 6),
                  _QuickFilterPill(
                    label: 'Hari Ini',
                    icon: Icons.today_rounded,
                    selected: _dateFilter == SynchroDateFilter.today,
                    isDark: isDark,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    primaryInk: primaryInk,
                    onTap: () => setState(() {
                      _dateFilter = _dateFilter == SynchroDateFilter.today
                          ? SynchroDateFilter.all
                          : SynchroDateFilter.today;
                    }),
                  ),
                  const SizedBox(width: 6),
                  _QuickFilterPill(
                    label: 'Minggu Ini',
                    icon: Icons.date_range_rounded,
                    selected: _dateFilter == SynchroDateFilter.thisWeek,
                    isDark: isDark,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    primaryInk: primaryInk,
                    onTap: () => setState(() {
                      _dateFilter = _dateFilter == SynchroDateFilter.thisWeek
                          ? SynchroDateFilter.all
                          : SynchroDateFilter.thisWeek;
                    }),
                  ),
                  const SizedBox(width: 6),
                  _QuickFilterPill(
                    label: 'Urgent',
                    icon: Icons.flag_rounded,
                    selected: _priorityFilter == SynchroPriority.urgent,
                    isDark: isDark,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    primaryInk: primaryInk,
                    onTap: () => setState(() {
                      _priorityFilter =
                          _priorityFilter == SynchroPriority.urgent
                              ? null
                              : SynchroPriority.urgent;
                    }),
                  ),
                  if (filterSpec.hasAnyFilterOrQuery) ...[
                    const SizedBox(width: 6),
                    _QuickFilterPill(
                      label: 'Reset',
                      icon: Icons.close_rounded,
                      selected: false,
                      isDark: isDark,
                      cardBg: softFill,
                      borderColor: borderColor,
                      primaryInk: mutedInk,
                      onTap: _resetAllFilters,
                    ),
                  ],
                ],
              ),
            ),
            if (statusFilter != null ||
                (_priorityFilter != null &&
                    _priorityFilter != SynchroPriority.urgent)) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (statusFilter != null)
                    InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      onTap: () => ref
                          .read(myTaskStatusFilterProvider.notifier)
                          .select(null),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: synchroStatusStyle(statusFilter, isDark).bg,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Filter: ${statusFilter.label}',
                              style: TextStyle(
                                color:
                                    synchroStatusStyle(statusFilter, isDark).fg,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.close_rounded,
                              size: 14,
                              color:
                                  synchroStatusStyle(statusFilter, isDark).fg,
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_priorityFilter != null &&
                      _priorityFilter != SynchroPriority.urgent)
                    InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      onTap: () => setState(() => _priorityFilter = null),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color:
                              synchroPriorityStyle(_priorityFilter!, isDark).bg,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Prioritas: ${_priorityFilter!.label}',
                              style: TextStyle(
                                color: synchroPriorityStyle(
                                  _priorityFilter!,
                                  isDark,
                                ).fg,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: synchroPriorityStyle(
                                _priorityFilter!,
                                isDark,
                              ).fg,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),

            // 1. Task Calendar Card
            SynchroTaskCalendarCard(
              tasks: filtered,
              meetings: meetings,
              canEdit: canEdit,
              onTapTask: (task) => openSynchroTaskDetailScreen(context, task),
              onTapMeeting: (meeting) => showMeetingDetailPopup(
                context: context,
                ref: ref,
                meeting: meeting,
                canEdit: canEdit,
              ),
              onCreateTaskOnDate: (day) {
                if (!canEdit) return;
                showCreateSynchroTaskSheet(
                  context: context,
                  ref: ref,
                  initialDueDate: day,
                );
              },
              onScheduleMeeting: canEdit
                  ? () => showScheduleSynchroMeetingSheet(
                        context: context,
                        ref: ref,
                      )
                  : null,
            ),
            const SizedBox(height: 16),

            // 2. All Task Multi-View Section (Spreadsheet | Timeline | Kanban)
            SynchroAllTasksSection(
              tasks: filtered,
              meetings: meetings,
              canEdit: canEdit,
              onTapTask: (task) => openSynchroTaskDetailScreen(context, task),
              onTapMeeting: (meeting) => showMeetingDetailPopup(
                context: context,
                ref: ref,
                meeting: meeting,
                canEdit: canEdit,
              ),
              onCreateTaskWithStatus: (status) {
                if (!canEdit) return;
                showCreateSynchroTaskSheet(
                  context: context,
                  ref: ref,
                  initialStatus: status,
                );
              },
              onCreateTaskInSection: (status, sectionTag) {
                if (!canEdit) return;
                showCreateSynchroTaskSheet(
                  context: context,
                  ref: ref,
                  initialStatus: status,
                  initialTag: sectionTag,
                );
              },
            ),
            if (filtered.isEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: softFill,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tasks.isEmpty
                          ? 'Belum ada tugas. Ketuk Create Task untuk membuat tugas pertama.'
                          : 'Tidak ada tugas yang cocok dengan filter atau pencarian.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: mutedInk, fontSize: 12.5),
                    ),
                    if (tasks.isNotEmpty &&
                        filterSpec.hasAnyFilterOrQuery) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primaryInk,
                          side: BorderSide(color: borderColor),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: _resetAllFilters,
                        icon: const Icon(Icons.refresh_rounded, size: 15),
                        label: const Text(
                          'Reset Filter',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
          ),
        );
      },
    );
  }

  String _formatRelativeUpdate(List<SynchroTaskModel> tasks) {
    if (tasks.isEmpty) return 'Aktif';
    var latest = tasks.first.updatedAt;
    for (final t in tasks) {
      if (t.updatedAt.isAfter(latest)) latest = t.updatedAt;
    }
    final diff = DateTime.now().toUtc().difference(latest.toUtc());
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Future<void> _showShareBoardPopup({
    required BuildContext context,
    required String workspaceName,
    required String workspaceId,
    required List<SynchroTaskModel> tasks,
  }) async {
    final link = 'synchro://workspace/$workspaceId/my-tasks';
    final summaryBuffer = StringBuffer()
      ..writeln('$workspaceName — My Task (${tasks.length} tugas)')
      ..writeln('---');
    for (final t in tasks.take(15)) {
      summaryBuffer.writeln(
        '• [${t.status.label}] ${t.title} (${t.progress}% • ${formatSynchroDueDate(t.dueDate)})',
      );
    }

    await showSynchroPopupDialog<void>(
      context: context,
      barrierLabel: 'Bagikan My Task',
      maxWidth: 440,
      maxHeight: 400,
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
              title: 'Bagikan My Task',
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Salin tautan board atau ringkasan daftar tugas untuk dibagikan ke tim.',
                    style: TextStyle(color: mutedInk, fontSize: 12.5),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: softFill,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    child: Text(
                      link,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                          style: OutlinedButton.styleFrom(
                            foregroundColor: primaryInk,
                            side: BorderSide(color: borderColor),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: summaryBuffer.toString()),
                            );
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop();
                            }
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Ringkasan tugas disalin'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.notes_rounded, size: 16),
                          label: const Text('Salin Ringkasan'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppPalette.ctaBg(isDark),
                            foregroundColor: AppPalette.ctaFg(isDark),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: link));
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop();
                            }
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Tautan board disalin'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.link_rounded, size: 16),
                          label: const Text('Salin Tautan'),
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

/// Layar standalone "My Task" (dipakai bila dibuka via push route).
class SynchroMyTasksScreen extends ConsumerStatefulWidget {
  const SynchroMyTasksScreen({
    super.key,
    this.initialStatusFilter,
  });

  final SynchroTaskStatus? initialStatusFilter;

  @override
  ConsumerState<SynchroMyTasksScreen> createState() =>
      _SynchroMyTasksScreenState();
}

class _SynchroMyTasksScreenState extends ConsumerState<SynchroMyTasksScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.initialStatusFilter != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref
            .read(myTaskStatusFilterProvider.notifier)
            .select(widget.initialStatusFilter);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppPalette.synchroBgDark : AppPalette.synchroBgLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: isDark ? AppPalette.synchroCardDark : Colors.white,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'My Task',
          style: TextStyle(
            color: primaryInk,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SynchroMyTasksTabView(
        showCustomHeader: false,
        onOpenDrawer: () {},
        onOpenWorkspaceSwitcher: () {},
      ),
    );
  }
}

/// Membuka halaman penuh Synchro Inbox (responsif Mobile / Split-View Tablet & Desktop).
Future<void> showSynchroInboxSheet({
  required BuildContext context,
  required WidgetRef ref,
}) {
  return openSynchroInboxScreen(context);
}

class _QuickFilterPill extends StatelessWidget {
  const _QuickFilterPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.isDark,
    required this.cardBg,
    required this.borderColor,
    required this.primaryInk,
    required this.onTap,
    this.accentDanger = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool isDark;
  final Color cardBg;
  final Color borderColor;
  final Color primaryInk;
  final VoidCallback onTap;
  final bool accentDanger;

  @override
  Widget build(BuildContext context) {
    final dangerBg = isDark ? const Color(0xFF3E1C1C) : const Color(0xFFFFEFEF);
    final dangerFg = isDark ? const Color(0xFFFF8A8A) : const Color(0xFFC62828);

    final Color bg;
    final Color fg;
    final Color border;

    if (selected) {
      bg = accentDanger ? dangerFg : AppPalette.ctaBg(isDark);
      fg = Colors.white;
      border = bg;
    } else if (accentDanger) {
      bg = dangerBg;
      fg = dangerFg;
      border = dangerFg.withValues(alpha: 0.35);
    } else {
      bg = isDark ? AppPalette.synchroCardElevatedDark : cardBg;
      fg = primaryInk;
      border = borderColor;
    }

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13.5, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
