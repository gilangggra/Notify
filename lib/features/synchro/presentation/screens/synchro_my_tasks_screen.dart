import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_task_detail_modal.dart';

/// Layar interaktif "My Task" bergaya Synchro untuk mengelola seluruh tugas workspace
/// dengan filter status, pencarian, toggle selesai langsung, dan detail modal.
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
  final TextEditingController _searchCtrl = TextEditingController();
  SynchroTaskStatus? _statusFilter;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _statusFilter = widget.initialStatusFilter;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tasksAsync = ref.watch(synchroTasksProvider);
    final canEdit = ref.watch(activeWorkspaceRoleProvider).canEdit;
    final actorName = ref.watch(synchroActorNameProvider);

    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Task'),
        actions: [
          if (canEdit)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () =>
                    showCreateSynchroTaskSheet(context: context, ref: ref),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text(
                  'Create Task',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Cari tugas atau tag...',
                    prefixIcon: Icon(Icons.search_rounded, color: mutedInk),
                    fillColor: cardBg,
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _StatusFilterChip(
                        label: 'All',
                        selected: _statusFilter == null,
                        onTap: () => setState(() => _statusFilter = null),
                      ),
                      const SizedBox(width: 6),
                      for (final st in SynchroTaskStatus.values) ...[
                        _StatusFilterChip(
                          label: st.label,
                          selected: _statusFilter == st,
                          onTap: () => setState(() => _statusFilter = st),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: tasksAsync.when(
              data: (tasks) {
                final q = _query.trim().toLowerCase();
                final filtered = tasks.where((t) {
                  if (_statusFilter != null && t.status != _statusFilter) {
                    return false;
                  }
                  if (q.isEmpty) return true;
                  return t.title.toLowerCase().contains(q) ||
                      t.description.toLowerCase().contains(q) ||
                      t.tags.any((tag) => tag.toLowerCase().contains(q));
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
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
                              Icons.task_alt_rounded,
                              size: 40,
                              color: mutedInk,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              tasks.isEmpty
                                  ? 'Belum ada tugas'
                                  : 'Tidak ada tugas yang cocok',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              canEdit
                                  ? 'Buat tugas baru untuk mulai melacak progres & deadline tim.'
                                  : 'Belum ada tugas di filter ini.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: mutedInk,
                              ),
                            ),
                            if (canEdit && tasks.isEmpty) ...[
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                onPressed: () => showCreateSynchroTaskSheet(
                                  context: context,
                                  ref: ref,
                                ),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Create Task'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final task = filtered[index];
                    final isDone = task.status == SynchroTaskStatus.done;
                    return Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: borderColor),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        onTap: () => showSynchroTaskDetailModal(
                          context: context,
                          task: task,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              if (canEdit)
                                IconButton(
                                  tooltip: isDone
                                      ? 'Buka kembali tugas'
                                      : 'Tandai selesai',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    ref
                                        .read(synchroRepositoryProvider)
                                        .updateTask(
                                          id: task.id,
                                          status: isDone
                                              ? SynchroTaskStatus.inProgress
                                              : SynchroTaskStatus.done,
                                          progress: isDone ? 50 : 100,
                                          workspaceId: task.workspaceId,
                                          actorName: actorName,
                                          taskTitleForLog: task.title,
                                        );
                                  },
                                  icon: Icon(
                                    isDone
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color: isDone
                                        ? AppPalette.synchroGreenFg
                                        : primaryInk,
                                  ),
                                ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            task.title,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              decoration: isDone
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: switch (task.priority) {
                                              SynchroPriority.urgent => isDark
                                                  ? AppPalette.synchroRedBgDark
                                                  : AppPalette.synchroRedBg,
                                              SynchroPriority.medium => isDark
                                                  ? AppPalette
                                                      .synchroPeachBgDark
                                                  : AppPalette.synchroPeachBg,
                                              SynchroPriority.normal => isDark
                                                  ? AppPalette
                                                      .synchroSoftFillDark
                                                  : AppPalette
                                                      .synchroSoftFillLight,
                                            },
                                            borderRadius:
                                                BorderRadius.circular(5),
                                          ),
                                          child: Text(
                                            task.priority.label,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: switch (task.priority) {
                                                SynchroPriority.urgent =>
                                                  AppPalette.synchroRedFg,
                                                SynchroPriority.medium =>
                                                  AppPalette.synchroPeachFg,
                                                SynchroPriority.normal =>
                                                  mutedInk,
                                              },
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${task.status.label} • ${formatShortIndonesianDate(task.dueDate)}'
                                      '${task.timeSlot != null ? " (${task.timeSlot})" : ""}',
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color: mutedInk,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: mutedInk,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Gagal memuat tugas: $err')),
            ),
          ),
        ],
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
