import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Modal dialog bergaya Synchro (`00:04`–`00:09`) untuk membuat Tugas baru (`Create Task`)
/// dengan animasi scale+fade, properti terstruktur, `+ Add Section` (subtasks), & komentar awal.
Future<SynchroTaskModel?> showCreateSynchroTaskSheet({
  required BuildContext context,
  required WidgetRef ref,
  String? initialProjectId,
  SynchroTaskStatus initialStatus = SynchroTaskStatus.todo,
  DateTime? initialDueDate,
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

  String? selectedProjectId =
      initialProjectId ?? (projects.isNotEmpty ? projects.first.id : null);
  SynchroTaskStatus status = initialStatus;
  SynchroPriority priority = SynchroPriority.urgent;
  DateTime dueDate = initialDueDate ?? DateTime.now();
  final selectedTags = <String>{'Dashboard'};
  final selectedAssignees = <String>{actorName};
  String? pickedAttachmentName;
  String? pickedAttachmentSize;
  String? pickedAttachmentPath;
  String? mentionQuery;
  String? errorText;

  const availableTags = [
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

  return showGeneralDialog<SynchroTaskModel>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Create Task',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    transitionBuilder: (dialogContext, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (dialogContext, _, _) => StatefulBuilder(
      builder: (dialogContext, setState) {
        final theme = Theme.of(dialogContext);
        final isDark = theme.brightness == Brightness.dark;
        final cardBg =
            isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
        final softFill = isDark
            ? AppPalette.synchroSoftFillDark
            : AppPalette.synchroSoftFillLight;
        final borderColor = isDark
            ? AppPalette.synchroBorderDark
            : AppPalette.synchroBorderLight;
        final primaryInk =
            isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
        final mutedInk =
            isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

        return SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                14,
                14,
                MediaQuery.of(dialogContext).viewInsets.bottom + 14,
              ),
              child: Container(
                constraints: const BoxConstraints(
                  maxWidth: 500,
                  maxHeight: 680,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor, width: 1),
                  boxShadow: AppShadows.modal(isDark),
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: cardBg,
                  elevation: 0,
                  surfaceTintColor: Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Modal Header: Create Task + X
                      SynchroPopupHeader(
                        title: 'Create Task',
                        onClose: () => Navigator.of(dialogContext).pop(),
                      ),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: titleCtrl,
                                autofocus: true,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Judul tugas (mis. ABC Dashboard)',
                                  errorText: errorText,
                                  isDense: true,
                                  filled: true,
                                  fillColor: softFill,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide(color: borderColor),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide(color: primaryInk),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              _ModalPropRow(
                                icon: Icons.track_changes_outlined,
                                label: 'Status',
                                mutedInk: mutedInk,
                                child: PopupMenuButton<SynchroTaskStatus>(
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
                                  child: SynchroStatusPill(
                                    status: status,
                                    compact: true,
                                  ),
                                ),
                              ),
                              _ModalPropRow(
                                icon: Icons.calendar_today_outlined,
                                label: 'Due date',
                                mutedInk: mutedInk,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () async {
                                    final picked = await showDatePicker(
                                      context: dialogContext,
                                      initialDate: dueDate,
                                      firstDate: DateTime(2024),
                                      lastDate: DateTime(2030),
                                    );
                                    if (picked != null) {
                                      setState(() => dueDate = picked);
                                    }
                                  },
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 4),
                                    child: Text(
                                      formatSynchroDueDate(dueDate),
                                      style: TextStyle(
                                        color: primaryInk,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              _ModalPropRow(
                                icon: Icons.people_outline_rounded,
                                label: 'Assignee',
                                mutedInk: mutedInk,
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    for (final name in selectedAssignees)
                                      _RemovableAssigneeChip(
                                        name: name,
                                        onRemove: selectedAssignees.length > 1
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
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: softFill,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border:
                                              Border.all(color: borderColor),
                                        ),
                                        child: Icon(
                                          Icons.add_rounded,
                                          size: 14,
                                          color: mutedInk,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _ModalPropRow(
                                icon: Icons.label_outline_rounded,
                                label: 'Tags',
                                mutedInk: mutedInk,
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    for (final tag in selectedTags)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: softFill,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: borderColor),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              tag,
                                              style: TextStyle(
                                                color: primaryInk,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            if (selectedTags.length > 1) ...[
                                              const SizedBox(width: 4),
                                              InkWell(
                                                onTap: () => setState(
                                                  () => selectedTags.remove(tag),
                                                ),
                                                child: Icon(
                                                  Icons.close,
                                                  size: 13,
                                                  color: mutedInk,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    PopupMenuButton<String>(
                                      tooltip: 'Pilih Tag',
                                      onSelected: (v) =>
                                          setState(() => selectedTags.add(v)),
                                      itemBuilder: (_) => [
                                        for (final t in availableTags)
                                          PopupMenuItem(value: t, child: Text(t)),
                                      ],
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: softFill,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: borderColor),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.add_rounded,
                                              size: 14,
                                              color: mutedInk,
                                            ),
                                            const SizedBox(width: 2),
                                            Icon(
                                              Icons.keyboard_arrow_down_rounded,
                                              size: 14,
                                              color: mutedInk,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (projects.isNotEmpty)
                                _ModalPropRow(
                                  icon: Icons.folder_outlined,
                                  label: 'Project',
                                  mutedInk: mutedInk,
                                  child: PopupMenuButton<String>(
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
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: softFill,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: borderColor),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              projects
                                                      .where((p) =>
                                                          p.id ==
                                                          selectedProjectId)
                                                      .firstOrNull
                                                      ?.title ??
                                                  'Tanpa Proyek',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: primaryInk,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 15,
                                            color: mutedInk,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              _ModalPropRow(
                                icon: Icons.outlined_flag_rounded,
                                label: 'Priority',
                                mutedInk: mutedInk,
                                child: PopupMenuButton<SynchroPriority>(
                                  tooltip: 'Pilih Priority',
                                  onSelected: (v) =>
                                      setState(() => priority = v),
                                  itemBuilder: (_) => [
                                    for (final p in SynchroPriority.values)
                                      PopupMenuItem(
                                        value: p,
                                        child: SynchroPriorityPill(
                                          priority: p,
                                          compact: true,
                                        ),
                                      ),
                                  ],
                                  child: SynchroPriorityPill(
                                    priority: priority,
                                    compact: true,
                                  ),
                                ),
                              ),
                              _ModalPropRow(
                                icon: Icons.attach_file_rounded,
                                label: 'Attachment',
                                mutedInk: mutedInk,
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (pickedAttachmentName != null)
                                      Material(
                                        color: softFill,
                                        borderRadius: BorderRadius.circular(6),
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          onTap: () =>
                                              showSynchroAttachmentPreviewPopup(
                                            context: dialogContext,
                                            fileName: pickedAttachmentName!,
                                            fileSize:
                                                pickedAttachmentSize ?? '1 KB',
                                            filePath: pickedAttachmentPath,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                color: borderColor,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.visibility_outlined,
                                                  size: 13,
                                                  color: AppPalette
                                                      .synchroBlueFg,
                                                ),
                                                const SizedBox(width: 4),
                                                ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                    maxWidth: 150,
                                                  ),
                                                  child: Text(
                                                    pickedAttachmentName!,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: primaryInk,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      decoration: TextDecoration
                                                          .underline,
                                                      decorationColor:
                                                          mutedInk,
                                                    ),
                                                  ),
                                                ),
                                                if (pickedAttachmentSize !=
                                                    null) ...[
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    '($pickedAttachmentSize)',
                                                    style: TextStyle(
                                                      color: mutedInk,
                                                      fontSize: 11,
                                                    ),
                                                  ),
                                                ],
                                                const SizedBox(width: 5),
                                                InkWell(
                                                  onTap: () => setState(() {
                                                    pickedAttachmentName = null;
                                                    pickedAttachmentSize = null;
                                                    pickedAttachmentPath = null;
                                                  }),
                                                  child: Icon(
                                                    Icons.close,
                                                    size: 13,
                                                    color: mutedInk,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(6),
                                      onTap: () async {
                                        final res = await FilePicker.platform
                                            .pickFiles(withData: true);
                                        if (res == null || res.files.isEmpty) {
                                          return;
                                        }
                                        final file = res.files.first;
                                        final sizeKb =
                                            (file.size / 1024).clamp(1, 999999);
                                        final savedPath =
                                            await persistPickedAttachmentPath(
                                          file,
                                        );
                                        setState(() {
                                          pickedAttachmentName = file.name;
                                          pickedAttachmentSize = sizeKb >= 1024
                                              ? '${(sizeKb / 1024).toStringAsFixed(1)} MB'
                                              : '${sizeKb.round()} KB';
                                          pickedAttachmentPath = savedPath;
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: softFill,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(color: borderColor),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.add_rounded,
                                              size: 14,
                                              color: mutedInk,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              pickedAttachmentName == null
                                                  ? 'Add file'
                                                  : 'Ganti file',
                                              style: TextStyle(
                                                color: mutedInk,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.notes_rounded,
                                          size: 16,
                                          color: mutedInk,
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 80,
                                          child: Text(
                                            'Description',
                                            style: TextStyle(
                                              color: mutedInk,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: TextField(
                                      controller: descCtrl,
                                      maxLines: 3,
                                      minLines: 2,
                                      style: const TextStyle(fontSize: 12.5),
                                      decoration: InputDecoration(
                                        hintText: 'Description',
                                        isDense: true,
                                        contentPadding:
                                            const EdgeInsets.all(10),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide:
                                              BorderSide(color: borderColor),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide:
                                              BorderSide(color: primaryInk),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: primaryInk,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                  ),
                                  onPressed: () => setState(
                                    () => showSectionBuilder =
                                        !showSectionBuilder,
                                  ),
                                  icon: Icon(
                                    showSectionBuilder
                                        ? Icons.remove_rounded
                                        : Icons.add_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    showSectionBuilder
                                        ? 'Hide Section'
                                        : 'Add Section',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              if (showSectionBuilder) ...[
                                for (var sIdx = 0;
                                    sIdx < sectionEntries.length;
                                    sIdx++) ...[
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: softFill,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: borderColor),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: TextField(
                                                controller: sectionEntries[sIdx]
                                                    .titleCtrl,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                                decoration:
                                                    const InputDecoration(
                                                  labelText: 'Nama Section',
                                                  isDense: true,
                                                ),
                                              ),
                                            ),
                                            if (sectionEntries.length > 1)
                                              IconButton(
                                                tooltip: 'Hapus section',
                                                onPressed: () => setState(
                                                  () => sectionEntries
                                                      .removeAt(sIdx),
                                                ),
                                                icon: Icon(
                                                  Icons.close,
                                                  size: 16,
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
                                                controller: sectionEntries[sIdx]
                                                    .subtaskCtrl,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                                decoration:
                                                    const InputDecoration(
                                                  hintText: 'Tambah subtask...',
                                                  isDense: true,
                                                ),
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'Tambahkan subtask',
                                              onPressed: () {
                                                final ctrl =
                                                    sectionEntries[sIdx]
                                                        .subtaskCtrl;
                                                final clean = ctrl.text.trim();
                                                if (clean.isEmpty) return;
                                                setState(() {
                                                  sectionEntries[sIdx]
                                                      .items
                                                      .add(clean);
                                                  ctrl.clear();
                                                });
                                              },
                                              icon: const Icon(
                                                Icons.add_circle_outline,
                                                size: 20,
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
                                            padding:
                                                const EdgeInsets.only(top: 4),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons.check_box_outline_blank,
                                                  size: 15,
                                                  color: mutedInk,
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    sectionEntries[sIdx]
                                                        .items[i],
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),
                                                InkWell(
                                                  onTap: () => setState(
                                                    () => sectionEntries[sIdx]
                                                        .items
                                                        .removeAt(i),
                                                  ),
                                                  child: Icon(
                                                    Icons.close,
                                                    size: 14,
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
                                        subtaskCtrl: TextEditingController(),
                                        items: <String>[],
                                      ));
                                    }),
                                    icon: const Icon(Icons.add_rounded, size: 15),
                                    label: const Text(
                                      'Add Another Section',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                              ],
                              if (mentionQuery != null)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: softFill,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: Wrap(
                                    spacing: 6,
                                    children: [
                                      for (final handle in mentionHandles.where(
                                        (h) => h.contains(mentionQuery!),
                                      ))
                                        ActionChip(
                                          label: Text(
                                            '@$handle',
                                            style:
                                                const TextStyle(fontSize: 11.5),
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () {
                                            final nextText = commentCtrl.text
                                                .replaceFirst(
                                              RegExp(r'@\w*$'),
                                              '@$handle ',
                                            );
                                            commentCtrl.value =
                                                TextEditingValue(
                                              text: nextText,
                                              selection:
                                                  TextSelection.collapsed(
                                                offset: nextText.length,
                                              ),
                                            );
                                            setState(() => mentionQuery = null);
                                          },
                                        ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 6),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SynchroAvatarStack(
                                    names: [actorName],
                                    size: 28,
                                    maxVisible: 1,
                                    showOverflowCount: false,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: commentCtrl,
                                      maxLines: 2,
                                      minLines: 1,
                                      style: const TextStyle(fontSize: 12.5),
                                      onChanged: (value) {
                                        final m = RegExp(r'@(\w*)$')
                                            .firstMatch(value);
                                        final nextQ = m?.group(1)?.toLowerCase();
                                        if (nextQ != mentionQuery) {
                                          setState(() => mentionQuery = nextQ);
                                        }
                                      },
                                      decoration: InputDecoration(
                                        hintText: 'Add a comment',
                                        isDense: true,
                                        filled: true,
                                        fillColor: softFill,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide: BorderSide.none,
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
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Collaborators',
                                  style: TextStyle(
                                    color: mutedInk,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SynchroAvatarStack(
                                  names: selectedAssignees.toList(),
                                  size: 24,
                                  maxVisible: 2,
                                ),
                                const SizedBox(width: 4),
                                PopupMenuButton<String>(
                                  tooltip: 'Tambah Collaborator',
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
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: softFill,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: borderColor),
                                    ),
                                    child: Icon(
                                      Icons.add_rounded,
                                      size: 13,
                                      color: mutedInk,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: primaryInk,
                                    side: BorderSide(color: borderColor),
                                    minimumSize: const Size(0, 34),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                  ),
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(),
                                  child: const Text(
                                    'Cancel',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: primaryInk,
                                    foregroundColor: isDark
                                        ? AppPalette.synchroBlack
                                        : Colors.white,
                                    minimumSize: const Size(0, 34),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                  ),
                                  onPressed: () async {
                                    final cleanTitle = titleCtrl.text.trim();
                                    if (cleanTitle.isEmpty) {
                                      setState(
                                        () => errorText =
                                            'Judul tugas wajib diisi.',
                                      );
                                      return;
                                    }
                                    final repo =
                                        ref.read(synchroRepositoryProvider);
                                    final created = await repo.createTask(
                                      workspaceId: workspace.id,
                                      projectId: selectedProjectId,
                                      title: cleanTitle,
                                      description: descCtrl.text.trim(),
                                      status: status,
                                      priority: priority,
                                      progress:
                                          status == SynchroTaskStatus.done
                                              ? 100
                                              : 0,
                                      tags: selectedTags.toList(),
                                      assignees: selectedAssignees.toList(),
                                      dueDate: dueDate,
                                      actorName: actorName,
                                    );
                                    if (pickedAttachmentName != null) {
                                      await repo.addAttachment(
                                        targetType: 'task',
                                        targetId: created.id,
                                        workspaceId: workspace.id,
                                        fileName: pickedAttachmentName!,
                                        fileSize:
                                            pickedAttachmentSize ?? '1.0 MB',
                                        filePath: pickedAttachmentPath,
                                      );
                                    }
                                    var sortIdx = 0;
                                    for (final sec in sectionEntries) {
                                      final secTitle =
                                          sec.titleCtrl.text.trim();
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
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _ModalPropRow extends StatelessWidget {
  const _ModalPropRow({
    required this.icon,
    required this.label,
    required this.mutedInk,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Color mutedInk;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: mutedInk),
          const SizedBox(width: 8),
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(
                color: mutedInk,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(child: Align(alignment: Alignment.centerLeft, child: child)),
        ],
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            style: TextStyle(
              color: colors.fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onRemove,
              child: Icon(Icons.close, size: 13, color: colors.fg),
            ),
          ],
        ],
      ),
    );
  }
}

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
    builder: (dialogContext) => StatefulBuilder(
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
                    TextField(
                      controller: titleCtrl,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'Nama proyek',
                        hintText: 'Misal: Sosro Mobile App',
                        errorText: errorText,
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Ringkasan proyek',
                        hintText: 'Tujuan & lingkup utama...',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<SynchroPriority>(
                            initialValue: priority,
                            dropdownColor:
                                AppTheme.cardBackgroundOf(dialogContext),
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
                                context: dialogContext,
                                initialDate: dueDate,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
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
  );
}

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
    builder: (dialogContext) => StatefulBuilder(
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
                    TextField(
                      controller: titleCtrl,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'Topik meeting',
                        hintText: 'Misal: Dev Sync Meeting',
                        errorText: errorText,
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: dialogContext,
                                initialDate: meetingDate,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                setState(() => meetingDate = picked);
                              }
                            },
                            icon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                            ),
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
    builder: (dialogContext) => StatefulBuilder(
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
                    TextField(
                      controller: titleCtrl,
                      readOnly: !canEdit,
                      decoration: InputDecoration(
                        labelText: 'Topik meeting',
                        errorText: errorText,
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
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
                                    if (picked != null) {
                                      setState(() => meetingDate = picked);
                                    }
                                  },
                            icon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                            ),
                            label: Text(formatShortIndonesianDate(meetingDate)),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: timeCtrl,
                            readOnly: !canEdit,
                            decoration: const InputDecoration(
                              labelText: 'Jam',
                              isDense: true,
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
                        await ref
                            .read(synchroRepositoryProvider)
                            .deleteMeeting(meeting.id);
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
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
  );
}
