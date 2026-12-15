import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/realtime_sync_service.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/portability_sheet.dart';
import 'package:notify/features/ai/presentation/widgets/workspace_qa_sheet.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_my_tasks_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/global_search_sheet.dart';
import 'package:notify/features/workspace/presentation/widgets/page_template_sheet.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_dashboard_widgets.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_task_detail_modal.dart';
import 'package:notify/features/workspace/presentation/widgets/workspace_drawer.dart';

/// Beranda utama mobile bergaya Synchro SaaS lengkap dengan seluruh fungsionalitasnya:
/// Create Task, New Project, Schedule Meeting, My Tasks, KPI Analytics,
/// Time-based Activity Map, Milestone Tracker, Detail Modal ber-`@mention`/Like/Lampiran,
/// Upcoming Meeting, Team Invite, dan Inbox.
class HomeDashboardView extends ConsumerWidget {
  const HomeDashboardView({
    super.key,
    required this.onOpenDrawer,
    required this.onOpenWorkspaceSwitcher,
    required this.onOpenPresence,
  });

  final VoidCallback onOpenDrawer;
  final VoidCallback onOpenWorkspaceSwitcher;
  final VoidCallback onOpenPresence;

  void _openPage(WidgetRef ref, String pageId) {
    ref.read(selectedDatabaseIdProvider.notifier).select(null);
    ref.read(selectedPageIdProvider.notifier).select(pageId);
    ref.read(pagesShowingListProvider.notifier).showEditor();
    ref.read(activeWorkspaceTabProvider.notifier).select(WorkspaceTab.pages);
  }

  void _openDatabase(WidgetRef ref, String databaseId) {
    ref.read(selectedDatabaseIdProvider.notifier).select(databaseId);
    ref
        .read(activeWorkspaceTabProvider.notifier)
        .select(WorkspaceTab.databases);
  }

  void _openMyTasks(
    BuildContext context, {
    SynchroTaskStatus? initialFilter,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SynchroMyTasksScreen(initialStatusFilter: initialFilter),
      ),
    );
  }

  void _showTodayActivitiesSheet(
    BuildContext context,
    WidgetRef ref,
    TodayActivitiesSummary summary,
    List<SynchroTaskModel> tasks,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor:
          isDark ? AppPalette.synchroBgDark : AppPalette.synchroBgLight,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Kegiatan Hari Ini (${summary.dateLabel})',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (summary.items.isEmpty)
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: borderColor),
                  ),
                  child: const Text(
                    'Belum ada tugas, meeting, checklist, atau jadwal database untuk hari ini.',
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: Material(
                    color: cardBg,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      side: BorderSide(color: borderColor),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: summary.items.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        thickness: 1,
                        color: borderColor,
                      ),
                      itemBuilder: (_, index) {
                        final item = summary.items[index];
                        return ListTile(
                          leading: Icon(
                            item.isDone
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: item.isDone
                                ? AppPalette.synchroGreenFg
                                : primaryInk,
                          ),
                          title: Text(
                            item.title,
                            style: item.isDone
                                ? const TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                  )
                                : null,
                          ),
                          subtitle: Text(
                            item.sourceLabel,
                            style: TextStyle(color: mutedInk),
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: mutedInk,
                          ),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            if (item.synchroTaskId != null) {
                              final matched = tasks
                                  .where((t) => t.id == item.synchroTaskId)
                                  .firstOrNull;
                              if (matched != null) {
                                showSynchroTaskDetailModal(
                                  context: context,
                                  task: matched,
                                );
                              }
                            } else if (item.pageId != null) {
                              _openPage(ref, item.pageId!);
                            } else if (item.databaseId != null) {
                              _openDatabase(ref, item.databaseId!);
                            }
                          },
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final user = ref.watch(currentUserProvider);
    final workspace = ref.watch(activeWorkspaceProvider).value;
    final role = ref.watch(activeWorkspaceRoleProvider);
    final pages = ref.watch(activePagesProvider).value ?? const <PageNode>[];
    final databases =
        ref.watch(workspaceDatabasesProvider).value ?? const <DatabaseModel>[];
    final projects =
        ref.watch(synchroProjectsProvider).value ?? const <SynchroProjectModel>[];
    final tasks =
        ref.watch(synchroTasksProvider).value ?? const <SynchroTaskModel>[];
    final meetings =
        ref.watch(synchroMeetingsProvider).value ?? const <SynchroMeetingModel>[];
    final activities =
        ref.watch(synchroActivitiesProvider).value ?? const <SynchroActivityModel>[];
    final favoriteIds = ref.watch(favoritePageIdsProvider);
    final realtimeState = ref.watch(realtimeSyncCoordinatorProvider);
    final todaySummary = ref.watch(todayActivitiesProvider).value ??
        TodayActivitiesSummary(
          items: const [],
          dateLabel: formatShortIndonesianDate(DateTime.now()),
        );

    final greetingName = _resolveGreetingName(user?.displayName, user?.email);
    final initials =
        greetingName.isEmpty ? 'N' : greetingName.substring(0, 1).toUpperCase();
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    final sortedPages = [...pages]
      ..sort((a, b) {
        final aFav = favoriteIds.contains(a.id) ? 0 : 1;
        final bFav = favoriteIds.contains(b.id) ? 0 : 1;
        if (aFav != bFav) return aFav.compareTo(bFav);
        return b.updatedAt.compareTo(a.updatedAt);
      });

    final isCompletelyEmpty = pages.isEmpty &&
        databases.isEmpty &&
        projects.isEmpty &&
        tasks.isEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        8,
        AppSpacing.md,
        96,
      ),
      children: [
        // 1. Synchro Header Breadcrumb, Presence/Inbox & Invite CTA
        Row(
          children: [
            InkWell(
              onTap: onOpenDrawer,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: CircleAvatar(
                radius: 17,
                backgroundColor: primaryInk,
                child: Text(
                  initials,
                  style: TextStyle(
                    color: isDark ? AppPalette.synchroBlack : Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: onOpenWorkspaceSwitcher,
                    borderRadius: BorderRadius.circular(6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            workspace?.name ?? 'My Workspace',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: mutedInk,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 14,
                          color: mutedInk,
                        ),
                        Text(
                          'Dashboard',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: primaryInk,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'Halo, $greetingName',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (realtimeState.isConnected ||
                realtimeState.onlineMembers.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _SynchroHeaderIconButton(
                  tooltip:
                      'Anggota online (${realtimeState.onlineMembers.length})',
                  onPressed: onOpenPresence,
                  icon: Icons.people_outline_rounded,
                  cardBg: cardBg,
                  borderColor: borderColor,
                  iconColor: primaryInk,
                  badgeColor: realtimeState.isConnected
                      ? AppPalette.synchroGreenFg
                      : AppPalette.synchroOrange,
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _SynchroHeaderIconButton(
                tooltip: 'Inbox aktivitas',
                onPressed: () =>
                    showSynchroInboxSheet(context: context, ref: ref),
                icon: Icons.notifications_none_rounded,
                cardBg: cardBg,
                borderColor: borderColor,
                iconColor: primaryInk,
                badgeColor: activities.any((a) => a.isMention)
                    ? AppPalette.synchroOrange
                    : null,
              ),
            ),
            if (SupabaseConfig.isConfigured)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _SynchroHeaderIconButton(
                  tooltip: 'Sinkronkan',
                  onPressed: () =>
                      ref.read(workspaceControllerProvider.notifier).sync(),
                  icon: Icons.sync_rounded,
                  cardBg: cardBg,
                  borderColor: borderColor,
                  iconColor: primaryInk,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _SynchroHeaderIconButton(
                  tooltip: 'Auth',
                  onPressed: () => context.go('/login'),
                  icon: Icons.login_outlined,
                  cardBg: cardBg,
                  borderColor: borderColor,
                  iconColor: primaryInk,
                ),
              ),
            if (workspace != null && role.canEdit)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: 'Undang anggota',
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryInk,
                      foregroundColor:
                          isDark ? AppPalette.synchroBlack : Colors.white,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                    ),
                    onPressed: () =>
                        showWorkspaceMembersSheet(context, workspace),
                    child: const Text(
                      'Invite',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            _SynchroHeaderIconButton(
              tooltip: 'Open navigation menu',
              onPressed: onOpenDrawer,
              icon: Icons.menu_rounded,
              cardBg: cardBg,
              borderColor: borderColor,
              iconColor: primaryInk,
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 2. Search Bar + Jet Black AI Mode Pill
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => showGlobalSearchSheet(context: context, ref: ref),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: borderColor, width: 1),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, size: 18, color: mutedInk),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Search projects, tasks...',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: mutedInk,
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
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Tanya Workspace',
              child: Tooltip(
                message: 'Tanya Workspace',
                child: Material(
                  color: primaryInk,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    onTap: () =>
                        showWorkspaceQaSheet(context: context, ref: ref),
                    child: Container(
                      height: 38,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome,
                            size: 14,
                            color: AppPalette.synchroOrange,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'AI mode',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: isDark
                                  ? AppPalette.synchroBlack
                                  : Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 3. Quick Actions 2x2 Grid (langsung aksi nyata Synchro + kompatibel empty workspace)
        SynchroQuickActionsSection(
          isEmptyWorkspace: isCompletelyEmpty,
          canEdit: role.canEdit,
          onCreatePage: () =>
              ref.read(workspaceControllerProvider.notifier).createPage(),
          onCreateTask: () =>
              showCreateSynchroTaskSheet(context: context, ref: ref),
          onOpenTemplates: () =>
              showPageTemplatePickerSheet(context: context, ref: ref),
          onScheduleMeeting: () =>
              showScheduleSynchroMeetingSheet(context: context, ref: ref),
          onOpenImport: role.canEdit
              ? () => showWorkspaceImportSheet(context: context, ref: ref)
              : () => showPagePortabilitySheet(
                    context: context,
                    ref: ref,
                    page: pages.isNotEmpty ? pages.first : null,
                    canEdit: false,
                  ),
        ),
        const SizedBox(height: 12),

        // 4. Kegiatan Hari Ini & Today Projects Carousel (buka Detail Modal persisted)
        SynchroTodayProjectsSection(
          summary: todaySummary,
          projects: projects,
          tasks: tasks,
          pages: sortedPages,
          favoriteIds: favoriteIds,
          canEdit: role.canEdit,
          onOpenAgendaSheet: () =>
              _showTodayActivitiesSheet(context, ref, todaySummary, tasks),
          onCreateProject: () =>
              showCreateSynchroProjectSheet(context: context, ref: ref),
          onTapProject: (project) =>
              showSynchroProjectDetailModal(context: context, project: project),
          onTapTask: (task) =>
              showSynchroTaskDetailModal(context: context, task: task),
          onTapPage: (page) => showSynchroPageDetailModal(
            context: context,
            page: page,
            onOpenInEditor: () => _openPage(ref, page.id),
          ),
        ),
        const SizedBox(height: 12),

        // 5. 4-KPI Stat Grid (tap membuka My Tasks sesuai filter status)
        SynchroKpiGrid(
          projectsCount: projects.length,
          tasks: tasks,
          pagesCount: pages.length,
          summary: todaySummary,
          onTapKpiFilter: (filter) =>
              _openMyTasks(context, initialFilter: filter),
        ),
        const SizedBox(height: 12),

        // 6. Time-based Activity Map (terhubung ke Tasks/Projects/Meetings nyata)
        SynchroActivityMapCard(
          tasks: tasks,
          projects: projects,
          meetings: meetings,
          onTapTask: (task) =>
              showSynchroTaskDetailModal(context: context, task: task),
          onTapProject: (project) =>
              showSynchroProjectDetailModal(context: context, project: project),
        ),
        const SizedBox(height: 12),

        // 7. Milestone Tracker Dual Bar Chart (Target vs Actual live dari tugas)
        SynchroMilestoneTrackerCard(
          tasks: tasks,
          projectsCount: projects.length + pages.length,
          completedCount: todaySummary.completedCount,
        ),
        const SizedBox(height: 12),

        // 8. Upcoming Meeting Scheduler Card
        SynchroUpcomingMeetingsCard(
          meetings: meetings,
          canEdit: role.canEdit,
          onScheduleMeeting: () =>
              showScheduleSynchroMeetingSheet(context: context, ref: ref),
          onDeleteMeeting: (id) =>
              ref.read(synchroRepositoryProvider).deleteMeeting(id),
        ),
        const SizedBox(height: 12),

        // 9. Activity Feed & Inbox Card
        SynchroRecentActivityFeedCard(
          activities: activities,
          pages: sortedPages,
          databases: databases,
          onTapPage: (page) => _openPage(ref, page.id),
          onTapDatabase: (db) => _openDatabase(ref, db.id),
          onOpenInbox: () => showSynchroInboxSheet(context: context, ref: ref),
        ),
      ],
    );
  }

  String _resolveGreetingName(String? displayName, String? email) {
    final cleanName = displayName?.trim() ?? '';
    if (cleanName.isNotEmpty) return cleanName;
    final cleanEmail = email?.trim() ?? '';
    if (cleanEmail.isNotEmpty) {
      final at = cleanEmail.indexOf('@');
      return at > 0 ? cleanEmail.substring(0, at) : cleanEmail;
    }
    return 'Teman';
  }
}

class _SynchroHeaderIconButton extends StatelessWidget {
  const _SynchroHeaderIconButton({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    required this.cardBg,
    required this.borderColor,
    required this.iconColor,
    this.badgeColor,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData icon;
  final Color cardBg;
  final Color borderColor;
  final Color iconColor;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: IconButton(
            tooltip: tooltip,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: onPressed,
            icon: Icon(icon, size: 18, color: iconColor),
          ),
        ),
        if (badgeColor != null)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  width: 1.5,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
