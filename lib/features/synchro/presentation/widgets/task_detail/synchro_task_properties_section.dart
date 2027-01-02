import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/domain/synchro_recurrence.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_detail_shared_widgets.dart';

/// Bagian Hero (Centang Cepat + Judul + Deskripsi Full-Width),
/// Quick Action Pills (Status • Tenggat • Prioritas), dan Kartu Grouped Detail & Lampiran.
class SynchroTaskPropertiesSection extends ConsumerWidget {
  const SynchroTaskPropertiesSection({
    super.key,
    required this.task,
    required this.taskRecurrence,
    required this.attachments,
    required this.assigneeCandidates,
    required this.canEdit,
    required this.actorName,
    required this.descController,
    required this.descFocus,
    required this.onDescriptionChanged,
    required this.onEditTitle,
    required this.cardBg,
    required this.softFill,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
  });

  final SynchroTaskModel task;
  final SynchroRecurrence taskRecurrence;
  final List<SynchroAttachmentModel> attachments;
  final List<String> assigneeCandidates;
  final bool canEdit;
  final String actorName;
  final TextEditingController descController;
  final FocusNode descFocus;
  final ValueChanged<String> onDescriptionChanged;
  final VoidCallback onEditTitle;
  final Color cardBg;
  final Color softFill;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;

  Future<void> _pickAndAttachFile(WidgetRef ref) async {
    final res = await FilePicker.platform.pickFiles(withData: true);
    if (res == null || res.files.isEmpty) return;
    final picked = res.files.first;
    final bytes = picked.size;
    final sizeLabel = bytes >= 1024 * 1024
        ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(bytes / 1024).clamp(1, 999).round()} KB';
    final savedPath = await persistPickedAttachmentPath(
      picked,
      workspaceId: task.workspaceId,
    );
    await ref.read(synchroRepositoryProvider).addAttachment(
          targetType: 'task',
          targetId: task.id,
          workspaceId: task.workspaceId,
          fileName: picked.name,
          fileSize: sizeLabel,
          filePath: savedPath,
        );
  }

  Future<void> _downloadAllSummary(BuildContext context) async {
    final buffer = StringBuffer()
      ..writeln('# ${task.title}')
      ..writeln('Status: ${task.status.label} • Priority: ${task.priority.label}')
      ..writeln('Due: ${formatSynchroDueDate(task.dueDate)}')
      ..writeln('\n## Attachments');
    if (task.attachmentName != null) {
      buffer.writeln('- ${task.attachmentName} (${task.attachmentSize ?? ""})');
    }
    for (final a in attachments) {
      buffer.writeln('- ${a.fileName} (${a.fileSize})');
    }
    try {
      final safeName = task.title
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_|_$'), '');
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: 'Simpan Ringkasan Lampiran',
        fileName: '${safeName.isEmpty ? "task" : safeName}_attachments.md',
        bytes: Uint8List.fromList(utf8.encode(buffer.toString())),
      );
      if (!context.mounted) return;
      if (saved != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ringkasan lampiran disimpan.')),
        );
      }
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${attachments.length + (task.attachmentName != null ? 1 : 0)} lampiran siap diakses.',
          ),
        ),
      );
    }
  }

  void _toggleQuickComplete(WidgetRef ref) {
    final isDone = task.status == SynchroTaskStatus.done;
    final nextStatus =
        isDone ? SynchroTaskStatus.todo : SynchroTaskStatus.done;
    HapticFeedback.lightImpact();
    ref.read(synchroRepositoryProvider).updateTask(
          id: task.id,
          status: nextStatus,
          progress: nextStatus == SynchroTaskStatus.done ? 100 : task.progress,
          workspaceId: task.workspaceId,
          actorName: actorName,
          taskTitleForLog: task.title,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isDone = task.status == SynchroTaskStatus.done;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final taskDay =
        DateTime(task.dueDate.year, task.dueDate.month, task.dueDate.day);
    final isOverdue = !isDone && taskDay.isBefore(today);

    final statusStyle = synchroStatusStyle(task.status, isDark);
    final priorityStyle = synchroPriorityStyle(task.priority, isDark);
    final totalAttachments =
        attachments.length + (task.attachmentName != null ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Hero Title Row (Quick Complete Circle + Full-Width Title)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tooltip(
              message: isDone ? 'Buka kembali tugas' : 'Tandai selesai',
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: canEdit ? () => _toggleQuickComplete(ref) : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 2, 10, 6),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDone
                          ? (isDark
                              ? AppPalette.synchroGreenFgDark
                              : AppPalette.synchroGreenFg)
                          : Colors.transparent,
                      border: Border.all(
                        color: isDone
                            ? (isDark
                                ? AppPalette.synchroGreenFgDark
                                : AppPalette.synchroGreenFg)
                            : mutedInk.withValues(alpha: 0.65),
                        width: 1.8,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: isDone
                        ? Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: isDark
                                ? AppPalette.synchroBgDark
                                : Colors.white,
                          )
                        : null,
                  ),
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: canEdit ? onEditTitle : null,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    task.title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      letterSpacing: -0.35,
                      color: isDone ? mutedInk : primaryInk,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 2. Full-Width Description (100% lebar layar, nyaman baca & ketik di HP)
        TextField(
          controller: descController,
          focusNode: descFocus,
          readOnly: !canEdit,
          maxLines: 5,
          minLines: 2,
          style: TextStyle(
            color: primaryInk,
            fontSize: 13.5,
            height: 1.45,
          ),
          decoration: InputDecoration(
            hintText: 'Tambahkan catatan atau deskripsi tugas...',
            hintStyle: TextStyle(color: mutedInk, fontSize: 13),
            filled: true,
            fillColor: softFill,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 11,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: primaryInk, width: 1.2),
            ),
          ),
          onChanged: canEdit ? onDescriptionChanged : null,
          onTapOutside: canEdit ? (_) => descFocus.unfocus() : null,
        ),
        const SizedBox(height: 12),

        // 3. Baris Quick Pills (Status • Tenggat • Prioritas — 1x saja, target sentuh >= 38dp)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              // Status Pill
              PopupMenuButton<SynchroTaskStatus>(
                enabled: canEdit,
                tooltip: 'Ubah Status',
                onSelected: (next) {
                  ref.read(synchroRepositoryProvider).updateTask(
                        id: task.id,
                        status: next,
                        progress:
                            next == SynchroTaskStatus.done ? 100 : task.progress,
                        workspaceId: task.workspaceId,
                        actorName: actorName,
                        taskTitleForLog: task.title,
                      );
                },
                itemBuilder: (_) => [
                  for (final s in SynchroTaskStatus.values)
                    PopupMenuItem(
                      value: s,
                      child: SynchroStatusPill(status: s, compact: true),
                    ),
                ],
                child: _QuickMetaPill(
                  icon: statusStyle.icon,
                  label: task.status.label,
                  bg: statusStyle.bg,
                  fg: statusStyle.fg,
                  borderColor: statusStyle.fg.withValues(alpha: 0.22),
                  showChevron: canEdit,
                ),
              ),
              const SizedBox(width: 8),

              // Due Date Pill
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: !canEdit
                    ? null
                    : () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: task.dueDate,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) {
                          await ref.read(synchroRepositoryProvider).updateTask(
                                id: task.id,
                                dueDate: picked,
                              );
                        }
                      },
                child: _QuickMetaPill(
                  icon: Icons.calendar_today_outlined,
                  label: formatSynchroDueDate(task.dueDate),
                  bg: isOverdue
                      ? (isDark
                          ? AppPalette.synchroRedBgDark
                          : AppPalette.synchroRedBg)
                      : softFill,
                  fg: isOverdue
                      ? (isDark
                          ? AppPalette.synchroRedFgDark
                          : AppPalette.synchroRedFg)
                      : primaryInk,
                  borderColor: isOverdue
                      ? (isDark
                              ? AppPalette.synchroRedFgDark
                              : AppPalette.synchroRedFg)
                          .withValues(alpha: 0.28)
                      : borderColor,
                ),
              ),
              const SizedBox(width: 8),

              // Priority Pill (hanya tampil 1x, tidak dobel!)
              Semantics(
                label: 'Priority',
                child: PopupMenuButton<SynchroPriority>(
                  enabled: canEdit,
                  tooltip: 'Priority',
                  onSelected: (p) {
                    ref.read(synchroRepositoryProvider).updateTask(
                          id: task.id,
                          priority: p,
                        );
                  },
                  itemBuilder: (_) => [
                    for (final p in SynchroPriority.values)
                      PopupMenuItem(
                        value: p,
                        child: SynchroPriorityPill(priority: p, compact: true),
                      ),
                  ],
                  child: _QuickMetaPill(
                    icon: Icons.outlined_flag_rounded,
                    label: task.priority.label,
                    bg: priorityStyle.bg,
                    fg: priorityStyle.fg,
                    borderColor: priorityStyle.fg.withValues(alpha: 0.24),
                    showChevron: canEdit,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Kartu Grouped Detail & Lampiran (pola iOS/Linear mobile, 44dp+ touch targets)
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Row 1: Assignee
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(Icons.people_outline_rounded,
                        size: 16, color: mutedInk),
                    const SizedBox(width: 8),
                    Text(
                      'Assignee',
                      style: TextStyle(
                        color: mutedInk,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final name in task.assignees)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: synchroAssigneeChipColors(name, isDark)
                                    .bg,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    name,
                                    style: TextStyle(
                                      color: synchroAssigneeChipColors(
                                        name,
                                        isDark,
                                      ).fg,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (canEdit && task.assignees.length > 1) ...[
                                    const SizedBox(width: 4),
                                    InkWell(
                                      onTap: () {
                                        final updated = [...task.assignees]
                                          ..remove(name);
                                        ref
                                            .read(synchroRepositoryProvider)
                                            .updateTask(
                                              id: task.id,
                                              assignees: updated,
                                            );
                                      },
                                      child: Icon(
                                        Icons.close,
                                        size: 13,
                                        color: synchroAssigneeChipColors(
                                          name,
                                          isDark,
                                        ).fg,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          if (canEdit)
                            PopupMenuButton<String>(
                              tooltip: 'Tambah Assignee',
                              onSelected: (name) {
                                if (task.assignees.contains(name)) return;
                                ref.read(synchroRepositoryProvider).updateTask(
                                      id: task.id,
                                      assignees: [...task.assignees, name],
                                    );
                              },
                              itemBuilder: (_) => [
                                for (final c in assigneeCandidates)
                                  PopupMenuItem(value: c, child: Text(c)),
                              ],
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: softFill,
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(color: borderColor),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.add_rounded,
                                  size: 15,
                                  color: mutedInk,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, thickness: 1, color: borderColor),

              // Row 2: Tag & Pengulangan (2 kolom rapi 44dp, hemat tinggi layar)
              IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      child: PopupMenuButton<String>(
                        enabled: canEdit,
                        tooltip: 'Ubah Tag',
                        onSelected: (tag) {
                          ref.read(synchroRepositoryProvider).updateTask(
                                id: task.id,
                                tags: [tag],
                              );
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'Dashboard',
                            child: Text('Dashboard'),
                          ),
                          PopupMenuItem(
                            value: 'Mobile App',
                            child: Text('Mobile App'),
                          ),
                          PopupMenuItem(
                            value: 'UI Design',
                            child: Text('UI Design'),
                          ),
                          PopupMenuItem(
                            value: 'Backend',
                            child: Text('Backend'),
                          ),
                          PopupMenuItem(value: 'QA', child: Text('QA')),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.label_outline_rounded,
                                  size: 16, color: mutedInk),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  task.tags.isNotEmpty
                                      ? task.tags.first
                                      : 'Dashboard',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: primaryInk,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (canEdit)
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: mutedInk,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    VerticalDivider(width: 1, thickness: 1, color: borderColor),
                    Expanded(
                      child: PopupMenuButton<SynchroRecurrence>(
                        enabled: canEdit,
                        tooltip: 'Ubah pola pengulangan',
                        onSelected: (next) {
                          ref
                              .read(synchroRecurrenceRulesProvider.notifier)
                              .setTaskRule(task.id, next);
                        },
                        itemBuilder: (_) => [
                          for (final r in SynchroRecurrence.values)
                            PopupMenuItem(
                              value: r,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    taskRecurrence == r
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_off,
                                    size: 15,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(r.label),
                                ],
                              ),
                            ),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.repeat_rounded,
                                size: 16,
                                color: taskRecurrence.isRecurring
                                    ? (isDark
                                        ? AppPalette.synchroBlueFgDark
                                        : AppPalette.synchroBlueFg)
                                    : mutedInk,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  taskRecurrence.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: taskRecurrence.isRecurring
                                        ? (isDark
                                            ? AppPalette.synchroBlueFgDark
                                            : AppPalette.synchroBlueFg)
                                        : mutedInk,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (canEdit)
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: mutedInk,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, thickness: 1, color: borderColor),

              // Row 3: Attachment (ringkas bila 0, strip horizontal rapi bila >= 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.attach_file_rounded,
                              size: 16,
                              color: mutedInk,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Attachment ($totalAttachments)',
                              style: TextStyle(
                                color: totalAttachments > 0
                                    ? primaryInk
                                    : mutedInk,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (totalAttachments > 0) ...[
                              InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: () => _downloadAllSummary(context),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    'Unduh',
                                    style: TextStyle(
                                      color: isDark
                                          ? AppPalette.synchroBlueFgDark
                                          : AppPalette.synchroBlueFg,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              if (canEdit) const SizedBox(width: 8),
                            ],
                            if (canEdit)
                              InkWell(
                                borderRadius: BorderRadius.circular(7),
                                onTap: () => _pickAndAttachFile(ref),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: softFill,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.add_rounded,
                                        size: 14,
                                        color: primaryInk,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        'Lampirkan',
                                        style: TextStyle(
                                          color: primaryInk,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    if (totalAttachments > 0) ...[
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            if (task.attachmentName != null)
                              SynchroAttachmentFileCard(
                                fileName: task.attachmentName!,
                                fileSize: task.attachmentSize ?? '1.2 MB',
                                cardBg: softFill,
                                borderColor: borderColor,
                                primaryInk: primaryInk,
                                mutedInk: mutedInk,
                                onTap: () => showSynchroAttachmentPreviewPopup(
                                  context: context,
                                  fileName: task.attachmentName!,
                                  fileSize: task.attachmentSize ?? '1.2 MB',
                                ),
                                onDownload: () => saveSynchroAttachmentCopy(
                                  context: context,
                                  fileName: task.attachmentName!,
                                ),
                              ),
                            for (final att in attachments)
                              SynchroAttachmentFileCard(
                                fileName: att.fileName,
                                fileSize: att.fileSize,
                                cardBg: softFill,
                                borderColor: borderColor,
                                primaryInk: primaryInk,
                                mutedInk: mutedInk,
                                onTap: () => showSynchroAttachmentPreviewPopup(
                                  context: context,
                                  fileName: att.fileName,
                                  fileSize: att.fileSize,
                                  filePath: att.filePath,
                                ),
                                onDownload: () => saveSynchroAttachmentCopy(
                                  context: context,
                                  fileName: att.fileName,
                                  filePath: att.filePath,
                                ),
                                onDelete: canEdit
                                    ? () => ref
                                        .read(synchroRepositoryProvider)
                                        .deleteAttachment(att.id)
                                    : null,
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
      ],
    );
  }
}

class _QuickMetaPill extends StatelessWidget {
  const _QuickMetaPill({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    required this.borderColor,
    this.showChevron = false,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final Color borderColor;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 38),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (showChevron) ...[
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: fg),
          ],
        ],
      ),
    );
  }
}
