import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_task_detail_screen.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_task_detail_modal.dart';

/// Menampilkan sheet Pencarian Global lintas Proyek, Tugas, dan Meeting Synchro.
Future<void> showGlobalSearchSheet({
  required BuildContext context,
  required WidgetRef ref,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppTheme.cardBackgroundOf(context),
    builder: (_) => _GlobalSearchSheet(hostContext: context),
  );
}

class _GlobalSearchSheet extends ConsumerStatefulWidget {
  const _GlobalSearchSheet({required this.hostContext});

  final BuildContext hostContext;

  @override
  ConsumerState<_GlobalSearchSheet> createState() => _GlobalSearchSheetState();
}

class _GlobalSearchSheetState extends ConsumerState<_GlobalSearchSheet> {
  final _queryController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final projects =
        ref.watch(synchroProjectsProvider).value ?? const <SynchroProjectModel>[];
    final tasks =
        ref.watch(synchroTasksProvider).value ?? const <SynchroTaskModel>[];
    final meetings =
        ref.watch(synchroMeetingsProvider).value ??
            const <SynchroMeetingModel>[];

    final q = _query.trim().toLowerCase();
    final matchingProjects = projects.where((p) {
      if (q.isEmpty) return true;
      return p.title.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q) ||
          p.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();

    final matchingTasks = tasks.where((t) {
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.description.toLowerCase().contains(q) ||
          t.tags.any((tag) => tag.toLowerCase().contains(q));
    }).toList();

    final matchingMeetings = meetings.where((m) {
      if (q.isEmpty) return true;
      return m.title.toLowerCase().contains(q) ||
          m.timeRange.toLowerCase().contains(q);
    }).toList();

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Cari di Workspace', style: theme.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _queryController,
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Cari proyek, tugas, tag, atau jadwal...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Bersihkan',
                          onPressed: () {
                            _queryController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.clear),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: (matchingProjects.isEmpty &&
                        matchingTasks.isEmpty &&
                        matchingMeetings.isEmpty)
                    ? const Center(
                        child: Text(
                          'Tidak ada proyek, tugas, atau meeting yang cocok.',
                        ),
                      )
                    : ListView(
                        children: [
                          if (matchingTasks.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Tugas',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            ...matchingTasks.map(
                              (task) => ListTile(
                                dense: true,
                                leading: const Icon(
                                  Icons.check_box_outlined,
                                  size: 20,
                                ),
                                title: Text(
                                  task.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${task.status.label} • ${task.progress}%',
                                  maxLines: 1,
                                ),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  openSynchroTaskDetailScreen(
                                    widget.hostContext,
                                    task,
                                  );
                                },
                              ),
                            ),
                          ],
                          if (matchingProjects.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Proyek',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            ...matchingProjects.map(
                              (project) => ListTile(
                                dense: true,
                                leading: Icon(
                                  project.isFavorite
                                      ? Icons.star
                                      : Icons.folder_outlined,
                                  color: project.isFavorite ? Colors.amber : null,
                                  size: 20,
                                ),
                                title: Text(
                                  project.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${project.status.label} • ${project.progress}%',
                                  maxLines: 1,
                                ),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  showSynchroProjectDetailModal(
                                    context: widget.hostContext,
                                    project: project,
                                  );
                                },
                              ),
                            ),
                          ],
                          if (matchingMeetings.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Meeting',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            ...matchingMeetings.map(
                              (m) => ListTile(
                                dense: true,
                                leading: const Icon(
                                  Icons.event_outlined,
                                  size: 20,
                                ),
                                title: Text(
                                  m.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(m.timeRange),
                              ),
                            ),
                          ],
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
