part of 'synchro_create_sheets.dart';

/// Popup modal untuk membuat Proyek baru (`+ New Project`) bergaya Synchro.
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

  return showSynchroPopupDialog<SynchroProjectModel>(
    context: context,
    barrierLabel: 'New Project',
    maxWidth: 480,
    maxHeight: 560,
    builder: (dialogContext) => SynchroDisposableScope(
      onDispose: () {
        titleCtrl.dispose();
        descCtrl.dispose();
        tagCtrl.dispose();
      },
      child: StatefulBuilder(
      builder: (dialogContext, setState) {
        final theme = Theme.of(dialogContext);
        final isDark = theme.brightness == Brightness.dark;
        final borderColor = isDark
            ? AppPalette.synchroBorderDark
            : AppPalette.synchroBorderLight;
        final primaryInk =
            isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SynchroPopupHeader(
              title: 'New Project',
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SynchroLabeledField(
                      label: 'Nama proyek',
                      child: TextField(
                        controller: titleCtrl,
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: 'Misal: Sosro Mobile App',
                          errorText: errorText,
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SynchroLabeledField(
                      label: 'Ringkasan proyek',
                      child: TextField(
                        controller: descCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          hintText: 'Tujuan & lingkup utama...',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: SynchroLabeledField(
                            label: 'Priority',
                            child: DropdownButtonFormField<SynchroPriority>(
                              initialValue: priority,
                              dropdownColor:
                                  AppTheme.cardBackgroundOf(dialogContext),
                              decoration: const InputDecoration(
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
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: SynchroLabeledField(
                            label: 'Due date',
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final picked = await showDatePicker(
                                  context: dialogContext,
                                  initialDate: dueDate,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                );
                                if (picked != null && dialogContext.mounted) {
                                  setState(() => dueDate = picked);
                                }
                              },
                              icon: const Icon(
                                Icons.calendar_today_outlined,
                                size: 16,
                              ),
                              label: Text(formatShortIndonesianDate(dueDate)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SynchroLabeledField(
                      label: 'Tags (pisahkan koma)',
                      child: TextField(
                        controller: tagCtrl,
                        decoration: const InputDecoration(
                          hintText: 'Misal: UI Design, Mobile',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Divider(height: 1, thickness: 1, color: borderColor),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryInk,
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryInk,
                      foregroundColor:
                          isDark ? AppPalette.synchroBlack : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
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
                      final created = await ref
                          .read(synchroRepositoryProvider)
                          .createProject(
                            workspaceId: workspace.id,
                            title: cleanTitle,
                            description: descCtrl.text,
                            priority: priority,
                            tags: tags.isEmpty ? const ['Project'] : tags,
                            assignees: [actorName],
                            dueDate: dueDate,
                            actorName: actorName,
                          );
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop(created);
                      }
                    },
                    child: const Text('Create Project'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
    ),
  );
}
