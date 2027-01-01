import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/domain/synchro_recurrence.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

part 'synchro_project_create_sheet.dart';
part 'synchro_meeting_sheets.dart';

/// Pembungkus modal mobile-first: di layar HP (< 600px) tampil penuh dari bawah layar
/// dengan sudut atas membulat, handle bar halus, dan area sentuh lega; di tablet/desktop
/// tampil sebagai dialog terpusat yang proporsional.
Future<T?> _showMobileFirstFormSheet<T>({
  required BuildContext context,
  required String barrierLabel,
  required Widget Function(BuildContext dialogContext, bool isCompactMobile)
      builder,
  double desktopMaxWidth = 500,
  double desktopMaxHeight = 680,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: 0.54),
    transitionDuration: const Duration(milliseconds: 240),
    transitionBuilder: (dialogContext, animation, _, child) {
      final isCompact = MediaQuery.sizeOf(dialogContext).width < 600;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      if (isCompact) {
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.14),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      }
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (dialogContext, _, _) {
      final media = MediaQuery.of(dialogContext);
      final isCompact = media.size.width < 600;
      final theme = Theme.of(dialogContext);
      final isDark = theme.brightness == Brightness.dark;
      // Latar sheet sedikit lebih dalam dari grup kartu agar hierarki kartu terasa jernih
      final sheetBg =
          isDark ? AppPalette.synchroCardDark : AppPalette.synchroBgLight;
      final borderColor = isDark
          ? AppPalette.synchroBorderDark
          : AppPalette.synchroBorderLight;
      final subtleInk = isDark
          ? AppPalette.synchroSubtleDark
          : AppPalette.synchroSubtleLight;

      final borderRadius = isCompact
          ? const BorderRadius.vertical(top: Radius.circular(24))
          : BorderRadius.circular(20);

      final availableHeight =
          (media.size.height - media.padding.vertical - media.viewInsets.bottom - 24)
              .clamp(280.0, 900.0);
      final maxH = isCompact
          ? availableHeight
          : availableHeight.clamp(280.0, desktopMaxHeight);

      final sheetBody = Container(
        width: isCompact ? double.infinity : null,
        constraints: BoxConstraints(
          maxWidth: isCompact ? double.infinity : desktopMaxWidth,
          maxHeight: maxH,
        ),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: borderRadius,
          border: Border.all(color: borderColor, width: 1),
          boxShadow: AppShadows.modal(isDark),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: sheetBg,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isCompact)
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 2),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: subtleInk.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
              Flexible(child: builder(dialogContext, isCompact)),
            ],
          ),
        ),
      );

      if (isCompact) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
            child: sheetBody,
          ),
        );
      }

      return SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              media.viewInsets.bottom + 16,
            ),
            child: sheetBody,
          ),
        ),
      );
    },
  );
}

/// Modal mobile-first bergaya Apple Reminders / Linear untuk membuat Tugas baru (`Create Task`):
/// - 1 kartu composer menyatu (Judul + Deskripsi) tanpa kotak ganda.
/// - Segmented control rapi untuk Tenggat Cepat & Prioritas.
/// - 1 kartu properti terkelompok (Proyek, Status, Pengulangan) dengan target sentuh 46dp.
/// - 1 kartu aksi tambahan (Add Section + Opsi Lanjutan) yang bersih.
Future<SynchroTaskModel?> showCreateSynchroTaskSheet({
  required BuildContext context,
  required WidgetRef ref,
  String? initialProjectId,
  SynchroTaskStatus initialStatus = SynchroTaskStatus.todo,
  DateTime? initialDueDate,
  String? initialTag,
}) async {
  final workspace = await ref.read(activeWorkspaceProvider.future);
  final projects =
      ref.read(synchroProjectsProvider).value ?? const <SynchroProjectModel>[];
  final members =
      ref.read(activeWorkspaceMembersProvider).value ?? const [];
  final actorName = ref.read(synchroActorNameProvider);
  final userEmail = ref.read(currentUserProvider)?.email ?? 'gilang@notify.app';
  if (!context.mounted) return null;

  final titleCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  final commentCtrl = TextEditingController();
  final sectionEntries = <({
    TextEditingController titleCtrl,
    TextEditingController subtaskCtrl,
    List<String> items,
  })>[
    (
      titleCtrl: TextEditingController(text: 'Our Design Process'),
      subtaskCtrl: TextEditingController(),
      items: <String>[],
    ),
  ];
  bool showSectionBuilder = false;
  bool showAdvancedOptions = false;

  String? selectedProjectId =
      initialProjectId ?? (projects.isNotEmpty ? projects.first.id : null);
  SynchroTaskStatus status = initialStatus;
  SynchroPriority priority = SynchroPriority.medium;
  DateTime dueDate = initialDueDate ?? DateTime.now();
  SynchroRecurrence recurrence = SynchroRecurrence.none;
  final selectedTags = <String>{
    if (initialTag != null && initialTag.trim().isNotEmpty)
      initialTag.trim()
    else
      'Dashboard',
  };
  final selectedAssignees = <String>{actorName};
  String? pickedAttachmentName;
  String? pickedAttachmentSize;
  String? pickedAttachmentPath;
  String? mentionQuery;
  String? errorText;

  const availableTags = [
    'Wireframing',
    'Hi-Fi Design',
    'Dashboard',
    'Mobile App',
    'UI Design',
    'Backend',
    'Research',
  ];
  final candidateNames = <String>{
    actorName,
    for (final m in members) m.email.split('@').first,
    'Kiara Laras',
    'Joe Tesla',
    'Tania',
  }.toList();
  final mentionHandles = candidateNames
      .map((n) => n.toLowerCase().replaceAll(' ', ''))
      .toSet()
      .toList();

  bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  return _showMobileFirstFormSheet<SynchroTaskModel>(
    context: context,
    barrierLabel: 'Create Task',
    desktopMaxWidth: 500,
    desktopMaxHeight: 700,
    builder: (dialogContext, _) => SynchroDisposableScope(
      onDispose: () {
        titleCtrl.dispose();
        descCtrl.dispose();
        commentCtrl.dispose();
        for (final sec in sectionEntries) {
          sec.titleCtrl.dispose();
          sec.subtaskCtrl.dispose();
        }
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

          final now = DateTime.now();
          final todayDate = DateTime(now.year, now.month, now.day);
          final tomorrowDate = todayDate.add(const Duration(days: 1));
          final nextWeekDate = todayDate.add(const Duration(days: 7));

          final activeProjectTitle = projects
                  .where((p) => p.id == selectedProjectId)
                  .firstOrNull
                  ?.title ??
              'Tanpa Proyek';
          final statusStyle = synchroStatusStyle(status, isDark);

          final advancedSummary = [
            '${selectedAssignees.length} Assignee',
            '${selectedTags.length} Tag',
            if (pickedAttachmentName != null) '1 File',
            if (commentCtrl.text.trim().isNotEmpty) '1 Komentar',
          ].join(' · ');

          final subtaskCount = sectionEntries.fold<int>(
            0,
            (sum, s) => sum + s.items.length,
          );

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header minimalis & bersih
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Create Task',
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

              // Isi scrollable dengan kartu terkelompok
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Unified Composer Card (Judul + Deskripsi menyatu)
                      _GroupedFormCard(
                        bg: groupBg,
                        borderColor: errorText != null
                            ? (isDark
                                ? AppPalette.synchroRedFgDark
                                : AppPalette.synchroRedFg)
                            : borderColor,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                height: 1.35,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Judul tugas (mis. ABC Dashboard)',
                                hintStyle: TextStyle(
                                  color: subtleInk,
                                  fontWeight: FontWeight.w500,
                                  fontSize: 15.5,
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
                              minLines: 1,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.4,
                                color: primaryInk,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Description',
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

                      // 2. Segmented Strip: Tenggat Cepat (1 wadah rapi tanpa kotak-kotak terpisah)
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: groupBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          children: [
                            _SegmentTabButton(
                              label: 'Hari Ini',
                              selected: isSameDay(dueDate, todayDate),
                              isDark: isDark,
                              primaryInk: primaryInk,
                              mutedInk: mutedInk,
                              onTap: () => setState(() => dueDate = todayDate),
                            ),
                            _SegmentTabButton(
                              label: 'Besok',
                              selected: isSameDay(dueDate, tomorrowDate),
                              isDark: isDark,
                              primaryInk: primaryInk,
                              mutedInk: mutedInk,
                              onTap: () =>
                                  setState(() => dueDate = tomorrowDate),
                            ),
                            _SegmentTabButton(
                              label: '+7 Hari',
                              selected: isSameDay(dueDate, nextWeekDate),
                              isDark: isDark,
                              primaryInk: primaryInk,
                              mutedInk: mutedInk,
                              onTap: () =>
                                  setState(() => dueDate = nextWeekDate),
                            ),
                            Expanded(
                              child: Material(
                                color: !isSameDay(dueDate, todayDate) &&
                                        !isSameDay(dueDate, tomorrowDate) &&
                                        !isSameDay(dueDate, nextWeekDate)
                                    ? AppPalette.ctaBg(isDark)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(9),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(9),
                                  onTap: () async {
                                    final picked = await showDatePicker(
                                      context: dialogContext,
                                      initialDate: dueDate,
                                      firstDate: DateTime(2024),
                                      lastDate: DateTime(2030),
                                    );
                                    if (picked != null &&
                                        dialogContext.mounted) {
                                      setState(() => dueDate = picked);
                                    }
                                  },
                                  child: Container(
                                    height: 36,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    alignment: Alignment.center,
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.calendar_today_rounded,
                                          size: 13,
                                          color: !isSameDay(
                                                    dueDate,
                                                    todayDate,
                                                  ) &&
                                                  !isSameDay(
                                                    dueDate,
                                                    tomorrowDate,
                                                  ) &&
                                                  !isSameDay(
                                                    dueDate,
                                                    nextWeekDate,
                                                  )
                                              ? Colors.white
                                              : mutedInk,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            formatShortIndonesianDate(dueDate),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: !isSameDay(
                                                        dueDate,
                                                        todayDate,
                                                      ) &&
                                                      !isSameDay(
                                                        dueDate,
                                                        tomorrowDate,
                                                      ) &&
                                                      !isSameDay(
                                                        dueDate,
                                                        nextWeekDate,
                                                      )
                                                  ? Colors.white
                                                  : primaryInk,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // 3. Segmented Control Prioritas (1 track mulus dengan indikator warna)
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
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                          ),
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
                                              Flexible(
                                                child: Text(
                                                  p.label,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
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

                      // 4. Grouped Property Card (Proyek · Status · Pengulangan — lebar penuh 44dp/baris)
                      _GroupedFormCard(
                        bg: groupBg,
                        borderColor: borderColor,
                        child: Column(
                          children: [
                            if (projects.isNotEmpty) ...[
                              PopupMenuButton<String>(
                                tooltip: 'Pilih Project',
                                onSelected: (v) => setState(
                                  () => selectedProjectId =
                                      v == '__none__' ? null : v,
                                ),
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: '__none__',
                                    child: Text('Tanpa Proyek'),
                                  ),
                                  const PopupMenuDivider(),
                                  for (final p in projects)
                                    PopupMenuItem(
                                      value: p.id,
                                      child: Text(p.title),
                                    ),
                                ],
                                child: _GroupedSettingRow(
                                  icon: Icons.folder_outlined,
                                  iconColor: isDark
                                      ? AppPalette.synchroBlueFgDark
                                      : AppPalette.synchroBlueFg,
                                  label: 'Proyek',
                                  valueText: activeProjectTitle,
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
                            ],
                            PopupMenuButton<SynchroTaskStatus>(
                              tooltip: 'Pilih status',
                              onSelected: (v) => setState(() => status = v),
                              itemBuilder: (_) => [
                                for (final s in SynchroTaskStatus.values)
                                  PopupMenuItem(
                                    value: s,
                                    child: SynchroStatusPill(
                                      status: s,
                                      compact: true,
                                    ),
                                  ),
                              ],
                              child: _GroupedSettingRow(
                                icon: statusStyle.icon,
                                iconColor: statusStyle.fg,
                                label: 'Status',
                                valueWidget: SynchroStatusPill(
                                  status: status,
                                  compact: true,
                                ),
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
                            PopupMenuButton<SynchroRecurrence>(
                              tooltip: 'Pilih pola pengulangan',
                              onSelected: (v) => setState(() => recurrence = v),
                              itemBuilder: (_) => [
                                for (final r in SynchroRecurrence.values)
                                  PopupMenuItem(
                                    value: r,
                                    child: Text(r.label),
                                  ),
                              ],
                              child: _GroupedSettingRow(
                                icon: Icons.repeat_rounded,
                                iconColor: recurrence.isRecurring
                                    ? (isDark
                                        ? AppPalette.synchroPurpleFgDark
                                        : AppPalette.synchroPurpleFg)
                                    : mutedInk,
                                label: 'Pengulangan',
                                valueText: recurrence.label,
                                valueColor: recurrence.isRecurring
                                    ? (isDark
                                        ? AppPalette.synchroPurpleFgDark
                                        : AppPalette.synchroPurpleFg)
                                    : mutedInk,
                                primaryInk: primaryInk,
                                mutedInk: mutedInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 5. Grouped Extras Card (Add Section + Opsi Lanjutan menyatu dalam 1 kartu!)
                      _GroupedFormCard(
                        bg: groupBg,
                        borderColor: borderColor,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            InkWell(
                              onTap: () => setState(
                                () => showSectionBuilder = !showSectionBuilder,
                              ),
                              child: _GroupedSettingRow(
                                icon: showSectionBuilder
                                    ? Icons.checklist_rounded
                                    : Icons.add_task_rounded,
                                iconColor: isDark
                                    ? AppPalette.synchroGreenFgDark
                                    : AppPalette.synchroGreenFg,
                                label: showSectionBuilder
                                    ? 'Hide Section'
                                    : 'Add Section',
                                valueText: subtaskCount > 0
                                    ? '$subtaskCount subtask'
                                    : 'Subtask',
                                valueColor: mutedInk,
                                trailingIcon: showSectionBuilder
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.add_rounded,
                                primaryInk: primaryInk,
                                mutedInk: mutedInk,
                              ),
                            ),
                            if (showSectionBuilder) ...[
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: borderColor.withValues(alpha: 0.7),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (var sIdx = 0;
                                        sIdx < sectionEntries.length;
                                        sIdx++) ...[
                                      Container(
                                        margin:
                                            const EdgeInsets.only(bottom: 10),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: softFill,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: TextField(
                                                    controller:
                                                        sectionEntries[sIdx]
                                                            .titleCtrl,
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: primaryInk,
                                                    ),
                                                    decoration:
                                                        const InputDecoration(
                                                      hintText:
                                                          'Nama section...',
                                                      isDense: true,
                                                    ),
                                                  ),
                                                ),
                                                if (sectionEntries.length > 1)
                                                  IconButton(
                                                    tooltip: 'Hapus section',
                                                    onPressed: () =>
                                                        setState(() {
                                                      final removed =
                                                          sectionEntries
                                                              .removeAt(sIdx);
                                                      removed.titleCtrl
                                                          .dispose();
                                                      removed.subtaskCtrl
                                                          .dispose();
                                                    }),
                                                    icon: Icon(
                                                      Icons.close_rounded,
                                                      size: 18,
                                                      color: mutedInk,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: TextField(
                                                    controller:
                                                        sectionEntries[sIdx]
                                                            .subtaskCtrl,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      color: primaryInk,
                                                    ),
                                                    decoration:
                                                        const InputDecoration(
                                                      hintText:
                                                          'Tambah subtask...',
                                                      isDense: true,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                IconButton(
                                                  tooltip: 'Tambahkan subtask',
                                                  style: IconButton.styleFrom(
                                                    backgroundColor:
                                                        AppPalette.ctaBg(
                                                      isDark,
                                                    ),
                                                    foregroundColor:
                                                        AppPalette.ctaFg(
                                                      isDark,
                                                    ),
                                                    minimumSize:
                                                        const Size(38, 38),
                                                  ),
                                                  onPressed: () {
                                                    final ctrl =
                                                        sectionEntries[sIdx]
                                                            .subtaskCtrl;
                                                    final clean =
                                                        ctrl.text.trim();
                                                    if (clean.isEmpty) return;
                                                    setState(() {
                                                      sectionEntries[sIdx]
                                                          .items
                                                          .add(clean);
                                                      ctrl.clear();
                                                    });
                                                  },
                                                  icon: const Icon(
                                                    Icons.add_rounded,
                                                    size: 19,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            for (var i = 0;
                                                i <
                                                    sectionEntries[sIdx]
                                                        .items
                                                        .length;
                                                i++)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 6,
                                                ),
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .check_box_outline_blank_rounded,
                                                      size: 17,
                                                      color: mutedInk,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        sectionEntries[sIdx]
                                                            .items[i],
                                                        style: TextStyle(
                                                          fontSize: 13,
                                                          color: primaryInk,
                                                        ),
                                                      ),
                                                    ),
                                                    InkWell(
                                                      onTap: () => setState(
                                                        () =>
                                                            sectionEntries[sIdx]
                                                                .items
                                                                .removeAt(i),
                                                      ),
                                                      child: Icon(
                                                        Icons.close_rounded,
                                                        size: 16,
                                                        color: mutedInk,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton.icon(
                                        onPressed: () => setState(() {
                                          sectionEntries.add((
                                            titleCtrl: TextEditingController(
                                              text:
                                                  'Section ${sectionEntries.length + 1}',
                                            ),
                                            subtaskCtrl:
                                                TextEditingController(),
                                            items: <String>[],
                                          ));
                                        }),
                                        icon: const Icon(
                                          Icons.add_rounded,
                                          size: 16,
                                        ),
                                        label: const Text(
                                          'Add Another Section',
                                          style: TextStyle(fontSize: 12.5),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            Divider(
                              height: 1,
                              thickness: 1,
                              indent: 46,
                              color: borderColor.withValues(alpha: 0.7),
                            ),
                            InkWell(
                              onTap: () => setState(
                                () => showAdvancedOptions =
                                    !showAdvancedOptions,
                              ),
                              child: _GroupedSettingRow(
                                icon: Icons.tune_rounded,
                                iconColor: mutedInk,
                                label: 'Opsi Lanjutan',
                                valueText: advancedSummary,
                                valueColor: mutedInk,
                                trailingIcon: showAdvancedOptions
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                primaryInk: primaryInk,
                                mutedInk: mutedInk,
                              ),
                            ),
                            if (showAdvancedOptions) ...[
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: borderColor.withValues(alpha: 0.7),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // Assignee
                                    _MicroLabel(
                                      text: 'Assignee & Kolaborator',
                                      color: mutedInk,
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        for (final name in selectedAssignees)
                                          _RemovableAssigneeChip(
                                            name: name,
                                            onRemove:
                                                selectedAssignees.length > 1
                                                    ? () => setState(
                                                        () => selectedAssignees
                                                            .remove(name),
                                                      )
                                                    : null,
                                          ),
                                        PopupMenuButton<String>(
                                          tooltip: 'Tambah Assignee',
                                          onSelected: (name) => setState(
                                            () => selectedAssignees.add(name),
                                          ),
                                          itemBuilder: (_) => [
                                            for (final c in candidateNames)
                                              PopupMenuItem(
                                                value: c,
                                                child: Text(c),
                                              ),
                                          ],
                                          child: _SoftActionChip(
                                            icon:
                                                Icons.person_add_alt_1_rounded,
                                            label: 'Tambah',
                                            bg: softFill,
                                            fg: primaryInk,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),

                                    // Tags
                                    _MicroLabel(text: 'Tags', color: mutedInk),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        for (final tag in selectedTags)
                                          Container(
                                            height: 36,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 11,
                                            ),
                                            decoration: BoxDecoration(
                                              color: softFill,
                                              borderRadius:
                                                  BorderRadius.circular(9),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  tag,
                                                  style: TextStyle(
                                                    color: primaryInk,
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                                if (selectedTags.length >
                                                    1) ...[
                                                  const SizedBox(width: 5),
                                                  InkWell(
                                                    onTap: () => setState(
                                                      () => selectedTags
                                                          .remove(tag),
                                                    ),
                                                    child: Icon(
                                                      Icons.close_rounded,
                                                      size: 14,
                                                      color: mutedInk,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        PopupMenuButton<String>(
                                          tooltip: 'Pilih Tag',
                                          onSelected: (v) => setState(
                                            () => selectedTags.add(v),
                                          ),
                                          itemBuilder: (_) => [
                                            for (final t in availableTags)
                                              PopupMenuItem(
                                                value: t,
                                                child: Text(t),
                                              ),
                                          ],
                                          child: _SoftActionChip(
                                            icon: Icons.add_rounded,
                                            label: 'Tag',
                                            bg: softFill,
                                            fg: primaryInk,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),

                                    // Lampiran
                                    _MicroLabel(
                                      text: 'Lampiran',
                                      color: mutedInk,
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        if (pickedAttachmentName != null)
                                          Material(
                                            color: softFill,
                                            borderRadius:
                                                BorderRadius.circular(9),
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(9),
                                              onTap: () =>
                                                  showSynchroAttachmentPreviewPopup(
                                                context: dialogContext,
                                                fileName: pickedAttachmentName!,
                                                fileSize:
                                                    pickedAttachmentSize ??
                                                        '1 KB',
                                                filePath: pickedAttachmentPath,
                                              ),
                                              child: Container(
                                                height: 36,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      synchroFileIcon(
                                                        pickedAttachmentName!,
                                                      ),
                                                      size: 15,
                                                      color:
                                                          synchroFileAccentColor(
                                                        pickedAttachmentName!,
                                                        isDark: isDark,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    ConstrainedBox(
                                                      constraints:
                                                          const BoxConstraints(
                                                        maxWidth: 150,
                                                      ),
                                                      child: Text(
                                                        pickedAttachmentName!,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: primaryInk,
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    InkWell(
                                                      onTap: () => setState(() {
                                                        pickedAttachmentName =
                                                            null;
                                                        pickedAttachmentSize =
                                                            null;
                                                        pickedAttachmentPath =
                                                            null;
                                                      }),
                                                      child: Icon(
                                                        Icons.close_rounded,
                                                        size: 15,
                                                        color: mutedInk,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        _SoftActionChip(
                                          icon: Icons.attach_file_rounded,
                                          label: pickedAttachmentName == null
                                              ? 'Tambah Lampiran'
                                              : 'Ganti File',
                                          bg: softFill,
                                          fg: primaryInk,
                                          onTap: () async {
                                            final res = await FilePicker
                                                .platform
                                                .pickFiles(withData: true);
                                            if (res == null ||
                                                res.files.isEmpty) {
                                              return;
                                            }
                                            final file = res.files.first;
                                            final sizeKb = (file.size / 1024)
                                                .clamp(1, 999999);
                                            final savedPath =
                                                await persistPickedAttachmentPath(
                                              file,
                                              workspaceId: workspace.id,
                                            );
                                            if (!dialogContext.mounted) return;
                                            setState(() {
                                              pickedAttachmentName = file.name;
                                              pickedAttachmentSize =
                                                  sizeKb >= 1024
                                                      ? '${(sizeKb / 1024).toStringAsFixed(1)} MB'
                                                      : '${sizeKb.round()} KB';
                                              pickedAttachmentPath = savedPath;
                                            });
                                          },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),

                                    // Komentar awal
                                    _MicroLabel(
                                      text: 'Komentar Awal',
                                      color: mutedInk,
                                    ),
                                    const SizedBox(height: 8),
                                    if (mentionQuery != null)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 8),
                                        child: Wrap(
                                          spacing: 6,
                                          children: [
                                            for (final handle in mentionHandles
                                                .where((h) =>
                                                    h.contains(mentionQuery!)))
                                              ActionChip(
                                                label: Text(
                                                  '@$handle',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                onPressed: () {
                                                  final nextText = commentCtrl
                                                      .text
                                                      .replaceFirst(
                                                    RegExp(r'@\w*$'),
                                                    '@$handle ',
                                                  );
                                                  commentCtrl.value =
                                                      TextEditingValue(
                                                    text: nextText,
                                                    selection: TextSelection
                                                        .collapsed(
                                                      offset: nextText.length,
                                                    ),
                                                  );
                                                  setState(
                                                    () => mentionQuery = null,
                                                  );
                                                },
                                              ),
                                          ],
                                        ),
                                      ),
                                    TextField(
                                      controller: commentCtrl,
                                      maxLines: 2,
                                      minLines: 1,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        color: primaryInk,
                                      ),
                                      onChanged: (value) {
                                        final m = RegExp(r'@(\w*)$')
                                            .firstMatch(value);
                                        final nextQ =
                                            m?.group(1)?.toLowerCase();
                                        if (nextQ != mentionQuery) {
                                          setState(() => mentionQuery = nextQ);
                                        }
                                      },
                                      decoration: InputDecoration(
                                        hintText:
                                            'Tulis catatan atau @mention...',
                                        filled: true,
                                        fillColor: softFill,
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide: BorderSide.none,
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                  ],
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

              // Footer zona jempol bersih & proporsional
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
                                () => errorText = 'Judul tugas wajib diisi.',
                              );
                              return;
                            }
                            final repo = ref.read(synchroRepositoryProvider);
                            final created = await repo.createTask(
                              workspaceId: workspace.id,
                              projectId: selectedProjectId,
                              title: cleanTitle,
                              description: descCtrl.text.trim(),
                              status: status,
                              priority: priority,
                              progress: status == SynchroTaskStatus.done
                                  ? 100
                                  : 0,
                              tags: selectedTags.toList(),
                              assignees: selectedAssignees.toList(),
                              dueDate: dueDate,
                              actorName: actorName,
                            );
                            if (recurrence.isRecurring) {
                              await ref
                                  .read(synchroRecurrenceRulesProvider.notifier)
                                  .setTaskRule(created.id, recurrence);
                            }
                            if (pickedAttachmentName != null) {
                              await repo.addAttachment(
                                targetType: 'task',
                                targetId: created.id,
                                workspaceId: workspace.id,
                                fileName: pickedAttachmentName!,
                                fileSize: pickedAttachmentSize ?? '1.0 MB',
                                filePath: pickedAttachmentPath,
                              );
                            }
                            var sortIdx = 0;
                            for (final sec in sectionEntries) {
                              final secTitle = sec.titleCtrl.text.trim();
                              for (final subTitle in sec.items) {
                                await repo.addSubtask(
                                  taskId: created.id,
                                  workspaceId: workspace.id,
                                  title: subTitle,
                                  sectionTitle: secTitle,
                                  sortOrder: sortIdx++,
                                );
                              }
                            }
                            final initComment = commentCtrl.text.trim();
                            if (initComment.isNotEmpty) {
                              await repo.addComment(
                                workspaceId: workspace.id,
                                targetType: 'task',
                                targetId: created.id,
                                targetTitle: created.title,
                                authorName: actorName,
                                authorEmail: userEmail,
                                content: initComment,
                              );
                            }
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop(created);
                            }
                          },
                          child: const Text(
                            'Save',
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

class _GroupedFormCard extends StatelessWidget {
  const _GroupedFormCard({
    required this.bg,
    required this.borderColor,
    required this.child,
  });

  final Color bg;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _GroupedSettingRow extends StatelessWidget {
  const _GroupedSettingRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.primaryInk,
    required this.mutedInk,
    this.valueText,
    this.valueColor,
    this.valueWidget,
    this.trailingIcon = Icons.chevron_right_rounded,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final Color primaryInk;
  final Color mutedInk;
  final String? valueText;
  final Color? valueColor;
  final Widget? valueWidget;
  final IconData trailingIcon;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 46),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 19, color: iconColor),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              color: primaryInk,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: valueWidget ??
                  Text(
                    valueText ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: valueColor ?? primaryInk,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
            ),
          ),
          const SizedBox(width: 4),
          Icon(trailingIcon, size: 18, color: mutedInk),
        ],
      ),
    );
  }
}

class _SegmentTabButton extends StatelessWidget {
  const _SegmentTabButton({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.primaryInk,
    required this.mutedInk,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final Color primaryInk;
  final Color mutedInk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected ? AppPalette.ctaBg(isDark) : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            alignment: Alignment.center,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? AppPalette.ctaFg(isDark) : mutedInk,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MicroLabel extends StatelessWidget {
  const _MicroLabel({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _SoftActionChip extends StatelessWidget {
  const _SoftActionChip({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final child = Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return child;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: child,
      ),
    );
  }
}

class _RemovableAssigneeChip extends StatelessWidget {
  const _RemovableAssigneeChip({
    required this.name,
    this.onRemove,
  });

  final String name;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = synchroAssigneeChipColors(name, isDark);
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            style: TextStyle(
              color: colors.fg,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 5),
            InkWell(
              onTap: onRemove,
              child: Icon(Icons.close_rounded, size: 15, color: colors.fg),
            ),
          ],
        ],
      ),
    );
  }
}
