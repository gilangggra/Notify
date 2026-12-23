import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_task_detail_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_task_calendar_and_board.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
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

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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
    final activities =
        ref.watch(synchroActivitiesProvider).value ??
            const <SynchroActivityModel>[];
    final canEdit = ref.watch(activeWorkspaceRoleProvider).canEdit;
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

    return tasksAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Gagal memuat tugas: $err')),
      data: (tasks) {
        final q = _query.trim().toLowerCase();
        final filtered = tasks.where((t) {
          if (statusFilter != null && t.status != statusFilter) {
            return false;
          }
          if (q.isEmpty) return true;
          return t.title.toLowerCase().contains(q) ||
              t.description.toLowerCase().contains(q) ||
              t.tags.any((tag) => tag.toLowerCase().contains(q));
        }).toList();

        final lastUpdatedLabel = _formatRelativeUpdate(tasks);

        return ListView(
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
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
                    badgeColor: activities.any((a) => a.isMention)
                        ? AppPalette.synchroOrange
                        : null,
                  ),
                  if (workspace != null && canEdit) ...[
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
                      decoration: const BoxDecoration(
                        color: AppPalette.synchroGreenFg,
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
                          backgroundColor: primaryInk,
                          foregroundColor:
                              isDark ? AppPalette.synchroBlack : Colors.white,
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
                          _searchCtrl.clear();
                          setState(() => _query = '');
                          ref
                              .read(myTaskStatusFilterProvider.notifier)
                              .select(null);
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
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  tooltip: 'Filter status',
                  onSelected: (value) {
                    if (value == 'all') {
                      ref
                          .read(myTaskStatusFilterProvider.notifier)
                          .select(null);
                      return;
                    }
                    final st = SynchroTaskStatus.fromValue(value);
                    ref.read(myTaskStatusFilterProvider.notifier).select(st);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'all',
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
                    const PopupMenuDivider(),
                    for (final st in SynchroTaskStatus.values)
                      PopupMenuItem(
                        value: st.value,
                        child: Row(
                          children: [
                            Icon(
                              statusFilter == st
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            SynchroStatusPill(status: st, compact: true),
                          ],
                        ),
                      ),
                  ],
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: statusFilter != null ? primaryInk : cardBg,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                        color: statusFilter != null ? primaryInk : borderColor,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 16,
                          color: statusFilter != null
                              ? (isDark ? AppPalette.synchroBlack : Colors.white)
                              : primaryInk,
                        ),
                        if (statusFilter != null) ...[
                          const SizedBox(width: 5),
                          Text(
                            statusFilter.label,
                            style: TextStyle(
                              color: isDark
                                  ? AppPalette.synchroBlack
                                  : Colors.white,
                              fontSize: 11.5,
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
            if (statusFilter != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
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
                            color: synchroStatusStyle(statusFilter, isDark).fg,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: synchroStatusStyle(statusFilter, isDark).fg,
                        ),
                      ],
                    ),
                  ),
                ),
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
              canEdit: canEdit,
              onTapTask: (task) => openSynchroTaskDetailScreen(context, task),
              onCreateTaskWithStatus: (status) {
                if (!canEdit) return;
                showCreateSynchroTaskSheet(
                  context: context,
                  ref: ref,
                  initialStatus: status,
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
                child: Text(
                  tasks.isEmpty
                      ? 'Belum ada tugas. Ketuk Create Task untuk membuat tugas pertama.'
                      : 'Tidak ada tugas yang cocok dengan filter atau pencarian.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: mutedInk, fontSize: 12.5),
                ),
              ),
            ],
          ],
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
                            backgroundColor: primaryInk,
                            foregroundColor: isDark
                                ? AppPalette.synchroBlack
                                : Colors.white,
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
class SynchroMyTasksScreen extends ConsumerWidget {
  const SynchroMyTasksScreen({
    super.key,
    this.initialStatusFilter,
  });

  final SynchroTaskStatus? initialStatusFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppPalette.synchroBgDark : AppPalette.synchroBgLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

    if (initialStatusFilter != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(myTaskStatusFilterProvider.notifier).select(initialStatusFilter);
      });
    }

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

/// Popup Inbox Synchro yang menampilkan log aktivitas dan filter notifikasi `@mention`.
Future<void> showSynchroInboxSheet({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  var onlyMentions = false;
  await showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: 'Inbox',
    maxWidth: 480,
    maxHeight: 540,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        final theme = Theme.of(dialogContext);
        final isDark = theme.brightness == Brightness.dark;
        final activities =
            ref.watch(synchroActivitiesProvider).value ?? const [];
        final filtered = onlyMentions
            ? activities.where((a) => a.isMention).toList()
            : activities;
        final mutedInk =
            isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
        final borderColor = isDark
            ? AppPalette.synchroBorderDark
            : AppPalette.synchroBorderLight;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SynchroPopupHeader(
              title: 'Inbox',
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                0,
              ),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Semua'),
                    selected: !onlyMentions,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => onlyMentions = false),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('@Mentions'),
                    selected: onlyMentions,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => onlyMentions = true),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: filtered.isEmpty
                    ? Padding(
                        padding:
                            const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                        child: Text(
                          onlyMentions
                              ? 'Belum ada mention.'
                              : 'Belum ada aktivitas masuk di workspace ini.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: mutedInk),
                        ),
                      )
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 380),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              Divider(height: 1, color: borderColor),
                          itemBuilder: (_, idx) {
                            final act = filtered[idx];
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              leading: CircleAvatar(
                                radius: 16,
                                backgroundColor: act.isMention
                                    ? AppPalette.synchroBlueBg
                                    : AppPalette.synchroPeachBg,
                                child: Icon(
                                  act.isMention
                                      ? Icons.alternate_email_rounded
                                      : Icons.bolt_rounded,
                                  size: 16,
                                  color: act.isMention
                                      ? AppPalette.synchroBlueFg
                                      : AppPalette.synchroPeachFg,
                                ),
                              ),
                              title: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '${act.actorName} ',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    TextSpan(text: '${act.actionText} '),
                                    TextSpan(
                                      text: act.targetTitle,
                                      style: const TextStyle(
                                        color: AppPalette.synchroBlueFg,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                style: theme.textTheme.bodySmall,
                              ),
                              subtitle: Text(
                                formatShortIndonesianDate(act.createdAt),
                                style: theme.textTheme.labelSmall
                                    ?.copyWith(color: mutedInk),
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
