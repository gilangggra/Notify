part of 'synchro_create_sheets.dart';

/// Modal mobile-first bergaya Apple Reminders / Linear untuk membuat Proyek baru (`+ New Project`):
/// 1 kartu composer (Nama + Ringkasan), 1 track Prioritas, 1 kartu Target & Tags, & tombol aksi 46dp.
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

  return _showMobileFirstFormSheet<SynchroProjectModel>(
    context: context,
    barrierLabel: 'New Project',
    desktopMaxWidth: 480,
    desktopMaxHeight: 580,
    builder: (dialogContext, _) => SynchroDisposableScope(
      onDispose: () {
        titleCtrl.dispose();
        descCtrl.dispose();
        tagCtrl.dispose();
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
                        'New Project',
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
                      // 1. Kartu Composer menyatu: Nama + Ringkasan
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
                              textInputAction: TextInputAction.next,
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
                                hintText: 'Nama proyek (mis. Notify Mobile)',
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
                            TextField(
                              controller: descCtrl,
                              maxLines: 3,
                              minLines: 2,
                              style: TextStyle(
                                fontSize: 14,
                                color: primaryInk,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Tujuan & lingkup utama...',
                                hintStyle: TextStyle(
                                  color: subtleInk,
                                  fontSize: 13.5,
                                ),
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: const EdgeInsets.fromLTRB(
                                  16,
                                  10,
                                  16,
                                  12,
                                ),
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

                      // 2. Segmented Prioritas
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: groupBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          children: [
                            for (final p in SynchroPriority.values)
                              Expanded(
                                child: Builder(
                                  builder: (_) {
                                    final pStyle =
                                        synchroPriorityStyle(p, isDark);
                                    final isSelected = priority == p;
                                    return Material(
                                      color: isSelected
                                          ? pStyle.bg
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(9),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(9),
                                        onTap: () =>
                                            setState(() => priority = p),
                                        child: Container(
                                          height: 36,
                                          alignment: Alignment.center,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 7,
                                                height: 7,
                                                decoration: BoxDecoration(
                                                  color: pStyle.fg,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                p.label,
                                                style: TextStyle(
                                                  color: isSelected
                                                      ? pStyle.fg
                                                      : mutedInk,
                                                  fontSize: 12.5,
                                                  fontWeight: isSelected
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 3. Kartu Target Selesai & Tags
                      _GroupedFormCard(
                        bg: groupBg,
                        borderColor: borderColor,
                        child: Column(
                          children: [
                            InkWell(
                              onTap: () async {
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
                              child: _GroupedSettingRow(
                                icon: Icons.calendar_today_rounded,
                                iconColor: isDark
                                    ? AppPalette.synchroBlueFgDark
                                    : AppPalette.synchroBlueFg,
                                label: 'Target selesai',
                                valueText: formatShortIndonesianDate(dueDate),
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
                                    Icons.label_outline_rounded,
                                    size: 19,
                                    color: mutedInk,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: TextField(
                                      controller: tagCtrl,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: primaryInk,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'Tags (mis. UI Design, App)',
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
                          child: const Text(
                            'Create Project',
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
