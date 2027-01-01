part of 'synchro_create_sheets.dart';

/// Popup modal untuk menjadwalkan Upcoming Meeting baru.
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
  SynchroRecurrence recurrence = SynchroRecurrence.none;
  int occurrenceCount = 4;
  String? errorText;

  return showSynchroPopupDialog<SynchroMeetingModel>(
    context: context,
    barrierLabel: 'Schedule Meeting',
    maxWidth: 460,
    maxHeight: 500,
    builder: (dialogContext) => SynchroDisposableScope(
      onDispose: () {
        titleCtrl.dispose();
        timeCtrl.dispose();
      },
      child: StatefulBuilder(
      builder: (dialogContext, setState) {
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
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
              title: 'Schedule Meeting',
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SynchroLabeledField(
                      label: 'Topik meeting',
                      child: TextField(
                        controller: titleCtrl,
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: 'Misal: Dev Sync Meeting',
                          errorText: errorText,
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
                            label: 'Tanggal',
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final picked = await showDatePicker(
                                  context: dialogContext,
                                  initialDate: meetingDate,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                );
                                if (picked != null && dialogContext.mounted) {
                                  setState(() => meetingDate = picked);
                                }
                              },
                              icon: const Icon(
                                Icons.calendar_today_outlined,
                                size: 16,
                              ),
                              label: Text(
                                formatShortIndonesianDate(meetingDate),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: SynchroLabeledField(
                            label: 'Jam',
                            child: TextField(
                              controller: timeCtrl,
                              decoration: const InputDecoration(
                                hintText: '10:00 AM',
                                isDense: true,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SynchroLabeledField(
                      label: 'Pengulangan',
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final r in SynchroRecurrence.values)
                            ChoiceChip(
                              label: Text(r.label),
                              selected: recurrence == r,
                              onSelected: (_) =>
                                  setState(() => recurrence = r),
                            ),
                        ],
                      ),
                    ),
                    if (recurrence.isRecurring) ...[
                      const SizedBox(height: AppSpacing.xs),
                      SynchroLabeledField(
                        label: 'Buat otomatis beberapa sesi ke depan',
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final count in const [2, 4, 6])
                              ChoiceChip(
                                label: Text('$count sesi'),
                                selected: occurrenceCount == count,
                                onSelected: (_) =>
                                    setState(() => occurrenceCount = count),
                              ),
                          ],
                        ),
                      ),
                    ],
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
                      backgroundColor: AppPalette.ctaBg(isDark),
                      foregroundColor: AppPalette.ctaFg(isDark),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () async {
                      final clean = titleCtrl.text.trim();
                      if (clean.isEmpty) {
                        setState(() => errorText = 'Topik meeting wajib diisi.');
                        return;
                      }
                      final repo = ref.read(synchroRepositoryProvider);
                      final recurrenceNotifier =
                          ref.read(synchroRecurrenceRulesProvider.notifier);
                      final dates = generateRecurrenceSeries(
                        meetingDate,
                        recurrence,
                        count: recurrence.isRecurring ? occurrenceCount : 1,
                      );
                      SynchroMeetingModel? firstCreated;
                      for (final date in dates) {
                        final created = await repo.createMeeting(
                          workspaceId: workspace.id,
                          title: clean,
                          meetingDate: date,
                          timeRange: timeCtrl.text,
                          participants: [actorName],
                          actorName: actorName,
                        );
                        firstCreated ??= created;
                        if (recurrence.isRecurring) {
                          await recurrenceNotifier.setMeetingRule(
                            created.id,
                            recurrence,
                          );
                        }
                      }
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop(firstCreated);
                      }
                    },
                    child: const Text('Save Meeting'),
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

/// Popup modal untuk melihat, mengedit, atau menghapus jadwal Meeting yang diketuk di Task Calendar.
Future<void> showMeetingDetailPopup({
  required BuildContext context,
  required WidgetRef ref,
  required SynchroMeetingModel meeting,
  bool canEdit = true,
}) async {
  final titleCtrl = TextEditingController(text: meeting.title);
  final timeCtrl = TextEditingController(text: meeting.timeRange);
  DateTime meetingDate = meeting.meetingDate;
  SynchroRecurrence recurrence = ref
      .read(synchroRecurrenceRulesProvider.notifier)
      .ruleForMeeting(meeting.id);
  String? errorText;

  await showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: meeting.title,
    maxWidth: 460,
    maxHeight: 520,
    builder: (dialogContext) => SynchroDisposableScope(
      onDispose: () {
        titleCtrl.dispose();
        timeCtrl.dispose();
      },
      child: StatefulBuilder(
      builder: (dialogContext, setState) {
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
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
              title: 'Detail Meeting',
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SynchroLabeledField(
                      label: 'Topik meeting',
                      child: TextField(
                        controller: titleCtrl,
                        readOnly: !canEdit,
                        decoration: InputDecoration(
                          hintText: 'Masukkan topik meeting...',
                          errorText: errorText,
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
                            label: 'Tanggal',
                            child: OutlinedButton.icon(
                              onPressed: !canEdit
                                  ? null
                                  : () async {
                                      final picked = await showDatePicker(
                                        context: dialogContext,
                                        initialDate: meetingDate,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2035),
                                      );
                                      if (picked != null &&
                                          dialogContext.mounted) {
                                        setState(() => meetingDate = picked);
                                      }
                                    },
                              icon: const Icon(
                                Icons.calendar_today_outlined,
                                size: 16,
                              ),
                              label: Text(
                                formatShortIndonesianDate(meetingDate),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: SynchroLabeledField(
                            label: 'Jam',
                            child: TextField(
                              controller: timeCtrl,
                              readOnly: !canEdit,
                              decoration: const InputDecoration(
                                hintText: '10:00 AM',
                                isDense: true,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SynchroLabeledField(
                      label: 'Pengulangan',
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final r in SynchroRecurrence.values)
                            ChoiceChip(
                              label: Text(r.label),
                              selected: recurrence == r,
                              onSelected: !canEdit
                                  ? null
                                  : (_) => setState(() => recurrence = r),
                            ),
                        ],
                      ),
                    ),
                    if (canEdit && recurrence.isRecurring) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () async {
                            final nextDate = computeNextRecurrenceDate(
                              meetingDate,
                              recurrence,
                            );
                            final actorName =
                                ref.read(synchroActorNameProvider);
                            final created = await ref
                                .read(synchroRepositoryProvider)
                                .createMeeting(
                                  workspaceId: meeting.workspaceId,
                                  title: titleCtrl.text.trim().isEmpty
                                      ? meeting.title
                                      : titleCtrl.text.trim(),
                                  meetingDate: nextDate,
                                  timeRange: timeCtrl.text,
                                  participants: meeting.participants,
                                  actorName: actorName,
                                );
                            await ref
                                .read(synchroRecurrenceRulesProvider.notifier)
                                .setMeetingRule(created.id, recurrence);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Sesi berikutnya dijadwalkan untuk ${formatShortIndonesianDate(nextDate)}.',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.repeat_rounded, size: 16),
                          label: const Text('Jadwalkan Sesi Berikutnya'),
                        ),
                      ),
                    ],
                    if (meeting.participants.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Text(
                            'Peserta:',
                            style: TextStyle(color: mutedInk, fontSize: 12),
                          ),
                          const SizedBox(width: 8),
                          SynchroAvatarStack(
                            names: meeting.participants,
                            size: 24,
                            maxVisible: 4,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (canEdit) ...[
              Divider(height: 1, thickness: 1, color: borderColor),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: isDark
                            ? AppPalette.synchroRedFgDark
                            : AppPalette.synchroRedFg,
                        minimumSize: const Size(0, 34),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () async {
                        final confirmed = await showSynchroConfirmDialog(
                          context: dialogContext,
                          title: 'Hapus Meeting?',
                          message:
                              'Jadwal meeting "${meeting.title}" akan dihapus dari kalender workspace.',
                        );
                        if (!confirmed) return;
                        await ref
                            .read(synchroRepositoryProvider)
                            .deleteMeeting(meeting.id);
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Meeting "${meeting.title}" dihapus.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      label: const Text('Hapus'),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: primaryInk,
                            side: BorderSide(color: borderColor),
                            minimumSize: const Size(0, 34),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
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
                            backgroundColor: AppPalette.ctaBg(isDark),
                            foregroundColor: AppPalette.ctaFg(isDark),
                            minimumSize: const Size(0, 34),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () async {
                            final clean = titleCtrl.text.trim();
                            if (clean.isEmpty) {
                              setState(
                                () => errorText = 'Topik meeting wajib diisi.',
                              );
                              return;
                            }
                            await ref
                                .read(synchroRepositoryProvider)
                                .updateMeeting(
                                  id: meeting.id,
                                  title: clean,
                                  meetingDate: meetingDate,
                                  timeRange: timeCtrl.text,
                                );
                            await ref
                                .read(synchroRecurrenceRulesProvider.notifier)
                                .setMeetingRule(meeting.id, recurrence);
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop();
                            }
                          },
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    ),
    ),
  );
}
