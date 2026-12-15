import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Modal bottom sheet Synchro untuk membuat Tugas baru (`+ Create Task`).
Future<SynchroTaskModel?> showCreateSynchroTaskSheet({
  required BuildContext context,
  required WidgetRef ref,
  String? initialProjectId,
}) async {
  final workspace = await ref.read(activeWorkspaceProvider.future);
  final projects =
      ref.read(synchroProjectsProvider).value ?? const <SynchroProjectModel>[];
  final members =
      ref.read(activeWorkspaceMembersProvider).value ?? const [];
  final actorName = ref.read(synchroActorNameProvider);
  if (!context.mounted) return null;

  final titleCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  final tagCtrl = TextEditingController(text: 'Mobile App');
  String? selectedProjectId =
      initialProjectId ?? (projects.isNotEmpty ? projects.first.id : null);
  SynchroTaskStatus status = SynchroTaskStatus.todo;
  SynchroPriority priority = SynchroPriority.medium;
  DateTime dueDate = DateTime.now();
  String? timeSlot = '01:00 PM';
  final selectedAssignees = <String>{actorName};
  String? errorText;

  const timeSlots = [
    null,
    '09:00 AM',
    '10:00 AM',
    '11:00 AM',
    '01:00 PM',
    '02:00 PM',
    '03:00 PM',
  ];

  final candidateNames = <String>{
    actorName,
    for (final m in members) m.email.split('@').first,
  }.toList();

  return showModalBottomSheet<SynchroTaskModel>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setState) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              MediaQuery.of(sheetContext).viewInsets.bottom + AppSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Create Task', style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Judul tugas',
                    hintText: 'Misal: Setup Wireframe',
                    errorText: errorText,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Deskripsi',
                    hintText: 'Detail atau catatan singkat...',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<SynchroPriority>(
                        initialValue: priority,
                        decoration: const InputDecoration(
                          labelText: 'Priority',
                          isDense: true,
                        ),
                        items: SynchroPriority.values
                            .map(
                              (p) => DropdownMenuItem(
                                value: p,
                                child: Text(p.label),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => priority = v);
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: DropdownButtonFormField<SynchroTaskStatus>(
                        initialValue: status,
                        decoration: const InputDecoration(
                          labelText: 'Status',
                          isDense: true,
                        ),
                        items: SynchroTaskStatus.values
                            .map(
                              (s) => DropdownMenuItem(
                                value: s,
                                child: Text(s.label),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => status = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: sheetContext,
                            initialDate: dueDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) setState(() => dueDate = picked);
                        },
                        icon: const Icon(Icons.calendar_today_outlined, size: 16),
                        label: Text(formatShortIndonesianDate(dueDate)),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        initialValue: timeSlot,
                        decoration: const InputDecoration(
                          labelText: 'Activity Slot',
                          isDense: true,
                        ),
                        items: timeSlots
                            .map(
                              (s) => DropdownMenuItem<String?>(
                                value: s,
                                child: Text(s ?? 'Tanpa jam'),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => timeSlot = v),
                      ),
                    ),
                  ],
                ),
                if (projects.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String?>(
                    initialValue: selectedProjectId,
                    decoration: const InputDecoration(
                      labelText: 'Proyek terkait',
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Umum (Tanpa proyek)'),
                      ),
                      ...projects.map(
                        (p) => DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text(p.title),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => selectedProjectId = v),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: tagCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tag (pisahkan koma)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: candidateNames.map((name) {
                    final selected = selectedAssignees.contains(name);
                    return FilterChip(
                      label: Text(name),
                      selected: selected,
                      onSelected: (val) => setState(() {
                        if (val) {
                          selectedAssignees.add(name);
                        } else {
                          selectedAssignees.remove(name);
                        }
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(
                      onPressed: () async {
                        final cleanTitle = titleCtrl.text.trim();
                        if (cleanTitle.isEmpty) {
                          setState(
                            () => errorText = 'Judul tugas wajib diisi.',
                          );
                          return;
                        }
                        final tags = tagCtrl.text
                            .split(',')
                            .map((e) => e.trim())
                            .where((e) => e.isNotEmpty)
                            .toList();
                        final created =
                            await ref.read(synchroRepositoryProvider).createTask(
                                  workspaceId: workspace.id,
                                  projectId: selectedProjectId,
                                  title: cleanTitle,
                                  description: descCtrl.text,
                                  status: status,
                                  priority: priority,
                                  progress:
                                      status == SynchroTaskStatus.done ? 100 : 25,
                                  tags: tags.isEmpty ? const ['Task'] : tags,
                                  assignees: selectedAssignees.toList(),
                                  dueDate: dueDate,
                                  timeSlot: timeSlot,
                                  actorName: actorName,
                                );
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop(created);
                        }
                      },
                      child: const Text('Save Task'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Modal untuk membuat Proyek baru (`+ New Project`) bergaya Synchro.
Future<SynchroProjectModel?> showCreateSynchroProjectSheet({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  final workspace = await ref.read(activeWorkspaceProvider.future);
  final actorName = ref.read(synchroActorNameProvider);
  if (!context.mounted) return null;

  final titleCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  final tagCtrl = TextEditingController(text: 'Mobile App');
  SynchroPriority priority = SynchroPriority.medium;
  DateTime dueDate = DateTime.now().add(const Duration(days: 7));
  String? errorText;

  return showModalBottomSheet<SynchroProjectModel>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setState) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            MediaQuery.of(sheetContext).viewInsets.bottom + AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'New Project',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Nama proyek',
                  hintText: 'Misal: Sosro Mobile App',
                  errorText: errorText,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Ringkasan proyek',
                  hintText: 'Tujuan & lingkup utama...',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<SynchroPriority>(
                      initialValue: priority,
                      decoration: const InputDecoration(
                        labelText: 'Priority',
                        isDense: true,
                      ),
                      items: SynchroPriority.values
                          .map(
                            (p) => DropdownMenuItem(
                              value: p,
                              child: Text(p.label),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => priority = v);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: sheetContext,
                          initialDate: dueDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) setState(() => dueDate = picked);
                      },
                      icon: const Icon(Icons.calendar_today_outlined, size: 16),
                      label: Text(formatShortIndonesianDate(dueDate)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: tagCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tags (pisahkan koma)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed: () async {
                      final cleanTitle = titleCtrl.text.trim();
                      if (cleanTitle.isEmpty) {
                        setState(
                          () => errorText = 'Nama proyek wajib diisi.',
                        );
                        return;
                      }
                      final tags = tagCtrl.text
                          .split(',')
                          .map((e) => e.trim())
                          .where((e) => e.isNotEmpty)
                          .toList();
                      final created =
                          await ref.read(synchroRepositoryProvider).createProject(
                                workspaceId: workspace.id,
                                title: cleanTitle,
                                description: descCtrl.text,
                                priority: priority,
                                tags: tags.isEmpty ? const ['Project'] : tags,
                                assignees: [actorName],
                                dueDate: dueDate,
                                actorName: actorName,
                              );
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop(created);
                      }
                    },
                    child: const Text('Create Project'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Modal untuk menjadwalkan Upcoming Meeting baru.
Future<SynchroMeetingModel?> showScheduleSynchroMeetingSheet({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  final workspace = await ref.read(activeWorkspaceProvider.future);
  final actorName = ref.read(synchroActorNameProvider);
  if (!context.mounted) return null;

  final titleCtrl = TextEditingController();
  final timeCtrl = TextEditingController(text: '01:00 PM - 02:00 PM');
  DateTime meetingDate = DateTime.now();
  String? errorText;

  return showModalBottomSheet<SynchroMeetingModel>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setState) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            MediaQuery.of(sheetContext).viewInsets.bottom + AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Schedule Meeting',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Topik meeting',
                  hintText: 'Misal: Dev Sync Meeting',
                  errorText: errorText,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: sheetContext,
                          initialDate: meetingDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(() => meetingDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today_outlined, size: 16),
                      label: Text(formatShortIndonesianDate(meetingDate)),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TextField(
                      controller: timeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Jam',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed: () async {
                      final clean = titleCtrl.text.trim();
                      if (clean.isEmpty) {
                        setState(() => errorText = 'Topik meeting wajib diisi.');
                        return;
                      }
                      final created =
                          await ref.read(synchroRepositoryProvider).createMeeting(
                                workspaceId: workspace.id,
                                title: clean,
                                meetingDate: meetingDate,
                                timeRange: timeCtrl.text,
                                participants: [actorName],
                                actorName: actorName,
                              );
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop(created);
                      }
                    },
                    child: const Text('Save Meeting'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
