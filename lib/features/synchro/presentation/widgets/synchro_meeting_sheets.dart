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

  return _showMobileFirstFormSheet<SynchroMeetingModel>(
    context: context,
    barrierLabel: 'Schedule Meeting',
    desktopMaxWidth: 480,
    desktopMaxHeight: 540,
    builder: (dialogContext, _) => SynchroDisposableScope(
      onDispose: () {
        titleCtrl.dispose();
        timeCtrl.dispose();
      },
      child: StatefulBuilder(
        builder: (dialogContext, setState) {
          final theme = Theme.of(dialogContext);
          final isDark = theme.brightness == Brightness.dark;
          final groupBg = AppPalette.elevatedCard(isDark);
          final softFill = isDark
              ? AppPalette.synchroSoftFillDark
              : AppPalette.synchroSoftFillLight;
          final borderColor = isDark
              ? AppPalette.synchroBorderDark
              : AppPalette.synchroBorderLight;
          final primaryInk =
              isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
          final mutedInk = isDark
              ? AppPalette.synchroMutedDark
              : AppPalette.synchroMutedLight;
          final subtleInk = isDark
              ? AppPalette.synchroSubtleDark
              : AppPalette.synchroSubtleLight;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Schedule Meeting',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 21,
                        color: mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Kartu Topik + Tanggal + Jam terkelompok
                      _GroupedFormCard(
                        bg: groupBg,
                        borderColor: errorText != null
                            ? (isDark
                                ? AppPalette.synchroRedFgDark
                                : AppPalette.synchroRedFg)
                            : borderColor,
                        child: Column(
                          children: [
                            TextField(
                              controller: titleCtrl,
                              autofocus: true,
                              onChanged: (_) {
                                if (errorText != null) {
                                  setState(() => errorText = null);
                                }
                              },
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: primaryInk,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Topik meeting (mis. Dev Sync)',
                                hintStyle: TextStyle(
                                  color: subtleInk,
                                  fontWeight: FontWeight.w500,
                                ),
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: const EdgeInsets.fromLTRB(
                                  16,
                                  14,
                                  16,
                                  12,
                                ),
                              ),
                            ),
                            Divider(
                              height: 1,
                              thickness: 1,
                              indent: 16,
                              endIndent: 16,
                              color: borderColor.withValues(alpha: 0.7),
                            ),
                            InkWell(
                              onTap: () async {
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
                              child: _GroupedSettingRow(
                                icon: Icons.calendar_today_rounded,
                                iconColor: isDark
                                    ? AppPalette.synchroBlueFgDark
                                    : AppPalette.synchroBlueFg,
                                label: 'Tanggal',
                                valueText:
                                    formatShortIndonesianDate(meetingDate),
                                primaryInk: primaryInk,
                                mutedInk: mutedInk,
                              ),
                            ),
                            Divider(
                              height: 1,
                              thickness: 1,
                              indent: 46,
                              color: borderColor.withValues(alpha: 0.7),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 19,
                                    color: mutedInk,
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'Jam',
                                    style: TextStyle(
                                      color: primaryInk,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: timeCtrl,
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: primaryInk,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: '10:00 AM',
                                        hintStyle: TextStyle(
                                          color: subtleInk,
                                          fontSize: 13.5,
                                        ),
                                        filled: false,
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (errorText != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 14, top: 6),
                          child: Text(
                            errorText!,
                            style: TextStyle(
                              color: isDark
                                  ? AppPalette.synchroRedFgDark
                                  : AppPalette.synchroRedFg,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),

                      // 2. Kartu Pengulangan & Jumlah Sesi
                      _GroupedFormCard(
                        bg: groupBg,
                        borderColor: borderColor,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _MicroLabel(
                                text: 'Pengulangan',
                                color: mutedInk,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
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
                              if (recurrence.isRecurring) ...[
                                const SizedBox(height: 12),
                                _MicroLabel(
                                  text: 'Buat otomatis beberapa sesi ke depan',
                                  color: mutedInk,
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final count in const [2, 4, 6])
                                      ChoiceChip(
                                        label: Text('$count sesi'),
                                        selected: occurrenceCount == count,
                                        onSelected: (_) => setState(
                                          () => occurrenceCount = count,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, thickness: 1, color: borderColor),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 1,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: mutedInk,
                            backgroundColor: softFill,
                            minimumSize: const Size(0, 46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppPalette.ctaBg(isDark),
                            foregroundColor: AppPalette.ctaFg(isDark),
                            minimumSize: const Size(0, 46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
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
                            final repo = ref.read(synchroRepositoryProvider);
                            final recurrenceNotifier = ref.read(
                              synchroRecurrenceRulesProvider.notifier,
                            );
                            final dates = generateRecurrenceSeries(
                              meetingDate,
                              recurrence,
                              count: recurrence.isRecurring
                                  ? occurrenceCount
                                  : 1,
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
                          child: const Text(
                            'Save Meeting',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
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
