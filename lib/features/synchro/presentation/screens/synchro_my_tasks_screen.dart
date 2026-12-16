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

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            8,
            AppSpacing.md,
            96,
          ),
          children: [
            if (widget.showCustomHeader) ...[
              // Top Bar: Avatar + Breadcrumb (Workspace > My Task) + Search/Inbox/Invite/Drawer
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
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              workspace?.name ?? 'Synchro',
                              style: TextStyle(
                                color: primaryInk,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 16,
                            color: mutedInk,
                          ),
                        ],
                      ),
                    ),
                  ),
                  SynchroHeaderIconButton(
                    tooltip: 'Cari global',
                    onPressed: () =>
                        showGlobalSearchSheet(context: context, ref: ref),
                    icon: Icons.search_rounded,
                  ),
                  const SizedBox(width: 6),
                  SynchroHeaderIconButton(
                    tooltip: 'Inbox aktivitas',
                    onPressed: () =>
                        showSynchroInboxSheet(context: context, ref: ref),
                    icon: Icons.notifications_none_rounded,
                  ),
                  if (workspace != null && canEdit) ...[
                    const SizedBox(width: 6),
                    SynchroInviteButton(
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        showDragHandle: true,
                        backgroundColor: cardBg,
                        builder: (_) =>
                            WorkspaceMembersSheet(workspace: workspace),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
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
                      'Aktif',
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
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () => showCreateSynchroTaskSheet(
                          context: context,
                          ref: ref,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text(
                          'Create Task',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Search task... + Filter Status Chips
            TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v),
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search task...',
                prefixIcon: Icon(Icons.search_rounded, size: 18, color: mutedInk),
                filled: true,
                fillColor: cardBg,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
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
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _StatusFilterChip(
                    label: 'All',
                    selected: statusFilter == null,
                    onTap: () => ref
                        .read(myTaskStatusFilterProvider.notifier)
                        .select(null),
                  ),
                  const SizedBox(width: 6),
                  for (final st in SynchroTaskStatus.values) ...[
                    _StatusFilterChip(
                      label: st.label,
                      selected: statusFilter == st,
                      onTap: () => ref
                          .read(myTaskStatusFilterProvider.notifier)
                          .select(st),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 1. Task Calendar Card
            SynchroTaskCalendarCard(
              tasks: filtered,
              meetings: meetings,
              onTapTask: (task) => openSynchroTaskDetailScreen(context, task),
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

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    return Material(
      color: selected ? primaryInk : cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        side: BorderSide(color: selected ? primaryInk : borderColor),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected
                      ? (isDark ? AppPalette.synchroBlack : Colors.white)
                      : mutedInk,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet Inbox Synchro yang menampilkan log aktivitas dan filter notifikasi `@mention`.
Future<void> showSynchroInboxSheet({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  var onlyMentions = false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppTheme.cardBackgroundOf(context),
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setState) {
        final theme = Theme.of(sheetContext);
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

        return SafeArea(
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
                Row(
                  children: [
                    Text('Inbox', style: theme.textTheme.titleLarge),
                    const Spacer(),
                    ChoiceChip(
                      label: const Text('Semua'),
                      selected: !onlyMentions,
                      onSelected: (_) => setState(() => onlyMentions = false),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('@Mentions'),
                      selected: onlyMentions,
                      onSelected: (_) => setState(() => onlyMentions = true),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                    child: Text(
                      onlyMentions
                          ? 'Belum ada mention.'
                          : 'Belum ada aktivitas masuk di workspace ini.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: mutedInk),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: borderColor),
                      itemBuilder: (_, idx) {
                        final act = filtered[idx];
                        return ListTile(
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
                                      fontWeight: FontWeight.w600),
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
              ],
            ),
          ),
        );
      },
    ),
  );
}
