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
  String? errorText;

  return showSynchroPopupDialog<SynchroMeetingModel>(
    context: context,
    barrierLabel: 'Schedule Meeting',
    maxWidth: 460,
    maxHeight: 420,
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
                      final clean = titleCtrl.text.trim();
                      if (clean.isEmpty) {
                        setState(() => errorText = 'Topik meeting wajib diisi.');
                        return;
                      }
                      final created = await ref
                          .read(synchroRepositoryProvider)
                          .createMeeting(
                            workspaceId: workspace.id,
                            title: clean,
                            meetingDate: meetingDate,
                            timeRange: timeCtrl.text,
                            participants: [actorName],
                            actorName: actorName,
                          );
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop(created);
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
  String? errorText;

  await showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: meeting.title,
    maxWidth: 460,
    maxHeight: 440,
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
                        foregroundColor: AppPalette.synchroRedFg,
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
                            backgroundColor: primaryInk,
                            foregroundColor:
                                isDark ? AppPalette.synchroBlack : Colors.white,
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
