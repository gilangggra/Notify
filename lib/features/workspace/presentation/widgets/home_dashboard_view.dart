import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/sync/realtime_sync_service.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/ai/presentation/widgets/ai_assistant_sheet.dart';
import 'package:notify/features/ai/presentation/widgets/workspace_qa_sheet.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_analytics_screen.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_my_tasks_screen.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_task_detail_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/global_search_sheet.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_dashboard_widgets.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_task_detail_modal.dart';
import 'package:notify/features/workspace/presentation/widgets/workspace_members_sheet.dart';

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

  void _openMyTasks(
    WidgetRef ref, {
    SynchroTaskStatus? initialFilter,
  }) {
    ref.read(myTaskStatusFilterProvider.notifier).select(initialFilter);
    ref.read(activeWorkspaceTabProvider.notifier).select(WorkspaceTab.myTask);
  }

  void _showTodayActivitiesSheet(
    BuildContext context,
    WidgetRef ref,
    TodayActivitiesSummary summary,
    List<SynchroTaskModel> tasks,
    List<SynchroMeetingModel> meetings,
    bool canEdit,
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

    showSynchroPopupDialog<void>(
      context: context,
      barrierLabel: 'Kegiatan Hari Ini',
      maxWidth: 480,
      maxHeight: 520,
      builder: (dialogContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SynchroPopupHeader(
            title: 'Kegiatan Hari Ini (${summary.dateLabel})',
            onClose: () => Navigator.of(dialogContext).pop(),
          ),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: summary.items.isEmpty
                  ? Container(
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
                  : ConstrainedBox(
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
                                    ? (isDark
                                        ? AppPalette.synchroGreenFgDark
                                        : AppPalette.synchroGreenFg)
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
                                Navigator.of(dialogContext).pop();
                                if (item.synchroTaskId != null) {
                                  final matched = tasks
                                      .where((t) => t.id == item.synchroTaskId)
                                      .firstOrNull;
                                  if (matched != null) {
                                    openSynchroTaskDetailScreen(
                                      context,
                                      matched,
                                    );
                                  }
                                } else if (item.synchroMeetingId != null) {
                                  final matched = meetings
                                      .where(
                                        (m) => m.id == item.synchroMeetingId,
                                      )
                                      .firstOrNull;
                                  if (matched != null) {
                                    showMeetingDetailPopup(
                                      context: context,
                                      ref: ref,
                                      meeting: matched,
                                      canEdit: canEdit,
                                    );
                                  }
                                }
                              },
                            );
                          },
                        ),
                      ),
                    ),
            ),
          ),
        ],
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
    final projects =
        ref.watch(synchroProjectsProvider).value ?? const <SynchroProjectModel>[];
    final tasks =
        ref.watch(synchroTasksProvider).value ?? const <SynchroTaskModel>[];
    final meetings =
        ref.watch(synchroMeetingsProvider).value ?? const <SynchroMeetingModel>[];
    final activities =
        ref.watch(synchroActivitiesProvider).value ?? const <SynchroActivityModel>[];
    final unreadInboxCount = ref.watch(synchroUnreadInboxCountProvider);
    final commentCounts =
        ref.watch(synchroCommentCountsProvider).value ?? const <String, int>{};
    final attachmentCounts =
        ref.watch(synchroAttachmentCountsProvider).value ??
            const <String, int>{};
    final members =
        ref.watch(activeWorkspaceMembersProvider).value ?? const [];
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

    return RefreshIndicator(
      color: primaryInk,
      onRefresh: () => ref.read(workspaceControllerProvider.notifier).sync(),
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
        // 1. Synchro Header Breadcrumb, Presence/Inbox & Invite CTA
        Row(
          children: [
            SynchroHeaderAvatar(
              initials: initials,
              onTap: onOpenDrawer,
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
                        const SizedBox(width: 2),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 15,
                          color: mutedInk,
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
                child: SynchroHeaderIconButton(
                  tooltip:
                      'Anggota online (${realtimeState.onlineMembers.length})',
                  onPressed: onOpenPresence,
                  icon: Icons.people_outline_rounded,
                  badgeColor: realtimeState.isConnected
                      ? (isDark
                          ? AppPalette.synchroGreenFgDark
                          : AppPalette.synchroGreenFg)
                      : AppPalette.synchroOrange,
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: SynchroHeaderIconButton(
                tooltip: 'Inbox aktivitas',
                onPressed: () =>
                    showSynchroInboxSheet(context: context, ref: ref),
                icon: Icons.notifications_none_rounded,
                badgeColor: unreadInboxCount > 0
                    ? AppPalette.synchroOrange
                    : null,
              ),
            ),
            if (SupabaseConfig.isConfigured)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: SynchroHeaderIconButton(
                  tooltip: 'Sinkronkan',
                  onPressed: () =>
                      ref.read(workspaceControllerProvider.notifier).sync(),
                  icon: Icons.sync_rounded,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: SynchroHeaderIconButton(
                  tooltip: 'Auth',
                  onPressed: () => context.go('/login'),
                  icon: Icons.login_outlined,
                ),
              ),
            if (workspace != null && role.canManageMembers)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: SynchroInviteButton(
                  onPressed: () => showWorkspaceMembersPopup(
                    context: context,
                    workspace: workspace,
                  ),
                ),
              ),
            SynchroHeaderIconButton(
              tooltip: 'Open navigation menu',
              onPressed: onOpenDrawer,
              icon: Icons.menu_rounded,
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
                    color: isDark ? AppPalette.synchroSoftFillDark : cardBg,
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
                  color: isDark
                      ? const Color(0xFF272145)
                      : AppPalette.synchroBlack,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    side: isDark
                        ? const BorderSide(color: Color(0xFF5B4B9E), width: 1)
                        : BorderSide.none,
                  ),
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
                          Icon(
                            Icons.auto_awesome,
                            size: 14,
                            color: isDark
                                ? AppPalette.synchroPurpleFgDark
                                : AppPalette.synchroOrange,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'AI mode',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: isDark
                                  ? AppPalette.synchroWhite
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

        // 3. Quick Actions 2x2 Grid (langsung aksi nyata Synchro & AI)
        SynchroQuickActionsSection(
          canEdit: role.canEdit,
          onCreateTask: () =>
              showCreateSynchroTaskSheet(context: context, ref: ref),
          onCreateProject: () =>
              showCreateSynchroProjectSheet(context: context, ref: ref),
          onScheduleMeeting: () =>
              showScheduleSynchroMeetingSheet(context: context, ref: ref),
          onOpenAiAssistant: () =>
              showAiAssistantSheet(context: context, ref: ref),
        ),
        const SizedBox(height: 12),

        // 4. 4-KPI Stat Grid (tap membuka My Tasks sesuai filter status)
        SynchroKpiGrid(
          projectsCount: projects.length,
          tasks: tasks,
          summary: todaySummary,
          onTapKpiFilter: (filter) =>
              _openMyTasks(ref, initialFilter: filter),
        ),
        const SizedBox(height: 12),

        // 5. Kegiatan Hari Ini & Today Projects Carousel (buka Detail Modal persisted)
        SynchroTodayProjectsSection(
          summary: todaySummary,
          projects: projects,
          tasks: tasks,
          commentCounts: commentCounts,
          attachmentCounts: attachmentCounts,
          canEdit: role.canEdit,
          onOpenAgendaSheet: () => _showTodayActivitiesSheet(
            context,
            ref,
            todaySummary,
            tasks,
            meetings,
            role.canEdit,
          ),
          onCreateProject: () =>
              showCreateSynchroProjectSheet(context: context, ref: ref),
          onTapProject: (project) =>
              showSynchroProjectDetailModal(context: context, project: project),
          onTapTask: (task) => openSynchroTaskDetailScreen(context, task),
        ),
        const SizedBox(height: 12),

        // 6. Time-based Activity Map (terhubung ke Tasks/Projects/Meetings nyata)
        SynchroActivityMapCard(
          tasks: tasks,
          projects: projects,
          meetings: meetings,
          onTapTask: (task) => openSynchroTaskDetailScreen(context, task),
          onTapProject: (project) =>
              showSynchroProjectDetailModal(context: context, project: project),
          onTapMeeting: (meeting) => showMeetingDetailPopup(
            context: context,
            ref: ref,
            meeting: meeting,
            canEdit: role.canEdit,
          ),
        ),
        const SizedBox(height: 12),

        // 7. Milestone Tracker Dual Bar Chart (Target vs Actual live dari tugas)
        SynchroMilestoneTrackerCard(
          tasks: tasks,
          projectsCount: projects.length,
          completedCount: todaySummary.completedCount,
        ),
        const SizedBox(height: 12),

        // 7b. Statistik Produktivitas & Sparkline 7 Hari (ketuk untuk Analitik Lengkap)
        SynchroProductivitySummaryCard(
          tasks: tasks,
          projects: projects,
          meetings: meetings,
          onOpenAnalytics: () => openSynchroAnalyticsScreen(context),
        ),
        const SizedBox(height: 12),

        // 8. Team Members Card
        SynchroTeamCard(
          members: [
            (
              name: greetingName,
              role: role.label,
            ),
            for (final m in members)
              if (!((user != null && m.userId == user.id) ||
                  m.email.toLowerCase() ==
                      (user?.email.toLowerCase() ?? 'local@notify')))
                (
                  name: m.email.split('@').first,
                  role: m.role.label,
                ),
          ],
          canEdit: workspace != null && role.canManageMembers,
          onInvite: () {
            if (workspace == null) return;
            showWorkspaceMembersPopup(
              context: context,
              workspace: workspace,
            );
          },
        ),
        const SizedBox(height: 12),

        // 9. Upcoming Meeting Scheduler Card
        SynchroUpcomingMeetingsCard(
          meetings: meetings,
          canEdit: role.canEdit,
          onScheduleMeeting: () =>
              showScheduleSynchroMeetingSheet(context: context, ref: ref),
          onDeleteMeeting: (id) async {
            final target = meetings.where((m) => m.id == id).firstOrNull;
            final confirmed = await showSynchroConfirmDialog(
              context: context,
              title: 'Hapus Meeting?',
              message:
                  'Jadwal meeting "${target?.title ?? 'ini'}" akan dihapus dari kalender workspace.',
            );
            if (!confirmed) return;
            await ref.read(synchroRepositoryProvider).deleteMeeting(id);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Meeting "${target?.title ?? ''}" dihapus.',
                  ),
                ),
              );
            }
          },
        ),
        const SizedBox(height: 12),

        // 10. Activity Feed & Inbox Card
        SynchroRecentActivityFeedCard(
          activities: activities,
          onOpenInbox: () => showSynchroInboxSheet(context: context, ref: ref),
        ),
      ],
      ),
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
