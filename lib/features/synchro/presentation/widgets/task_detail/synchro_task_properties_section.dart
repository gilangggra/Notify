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

/// Bagian Header Judul, CTA Subtask/AI, Properti Inline, Deskripsi, & Lampiran Tugas.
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
    required this.onTapAiSubtasks,
    required this.onTapNewSubtask,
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
  final VoidCallback onTapAiSubtasks;
  final VoidCallback onTapNewSubtask;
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final totalAttachments =
        attachments.length + (task.attachmentName != null ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Title Row + Priority badge + AI & New Subtask CTA
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: canEdit ? onEditTitle : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            task.title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 21,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        if (canEdit) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.edit_outlined, size: 15, color: mutedInk),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SynchroPriorityPill(priority: task.priority),
              ],
            ),
            if (canEdit)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('task_detail_ai_subtasks_button'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark
                          ? AppPalette.synchroPurpleFgDark
                          : AppPalette.synchroPurpleFg,
                      side: BorderSide(
                        color: (isDark
                                ? AppPalette.synchroPurpleFgDark
                                : AppPalette.synchroPurpleFg)
                            .withValues(alpha: 0.45),
                      ),
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: onTapAiSubtasks,
                    icon: const Icon(Icons.auto_awesome, size: 15),
                    label: const Text(
                      'AI Subtask',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppPalette.ctaBg(isDark),
                      foregroundColor: AppPalette.ctaFg(isDark),
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: onTapNewSubtask,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text(
                      'New subtask',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 16),

        // Key-Value Properties Table
        SynchroDetailPropertyRow(
          icon: Icons.check_circle_outline_rounded,
          label: 'Status',
          mutedInk: mutedInk,
          child: PopupMenuButton<SynchroTaskStatus>(
            enabled: canEdit,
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  synchroStatusStyle(task.status, isDark).icon,
                  size: 16,
                  color: primaryInk,
                ),
                const SizedBox(width: 6),
                Text(
                  task.status.label,
                  style: TextStyle(
                    color: primaryInk,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        SynchroDetailPropertyRow(
          icon: Icons.calendar_today_outlined,
          label: 'Due date',
          mutedInk: mutedInk,
          child: InkWell(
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
            child: Text(
              formatSynchroDueDate(task.dueDate),
              style: TextStyle(
                color: primaryInk,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
        SynchroDetailPropertyRow(
          icon: Icons.repeat_rounded,
          label: 'Pengulangan',
          mutedInk: mutedInk,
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
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: taskRecurrence.isRecurring
                    ? (isDark
                        ? AppPalette.synchroBlueBgDark
                        : AppPalette.synchroBlueBg)
                    : softFill,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    taskRecurrence.label,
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
                  if (canEdit) ...[
                    const SizedBox(width: 2),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 15,
                      color: mutedInk,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        SynchroDetailPropertyRow(
          icon: Icons.people_outline_rounded,
          label: 'Assignee',
          mutedInk: mutedInk,
          child: Wrap(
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
                    color: synchroAssigneeChipColors(name, isDark).bg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          color: synchroAssigneeChipColors(name, isDark).fg,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (canEdit && task.assignees.length > 1) ...[
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () {
                            final updated = [...task.assignees]..remove(name);
                            ref.read(synchroRepositoryProvider).updateTask(
                                  id: task.id,
                                  assignees: updated,
                                );
                          },
                          child: Icon(
                            Icons.close,
                            size: 13,
                            color: synchroAssigneeChipColors(name, isDark).fg,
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: softFill,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: borderColor),
                    ),
                    child: Icon(Icons.add_rounded, size: 14, color: mutedInk),
                  ),
                ),
            ],
          ),
        ),
        SynchroDetailPropertyRow(
          icon: Icons.label_outline_rounded,
          label: 'Tags',
          mutedInk: mutedInk,
          child: PopupMenuButton<String>(
            enabled: canEdit,
            onSelected: (tag) {
              ref.read(synchroRepositoryProvider).updateTask(
                    id: task.id,
                    tags: [tag],
                  );
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'Dashboard', child: Text('Dashboard')),
              PopupMenuItem(value: 'Mobile App', child: Text('Mobile App')),
              PopupMenuItem(value: 'UI Design', child: Text('UI Design')),
              PopupMenuItem(value: 'Backend', child: Text('Backend')),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: softFill,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    task.tags.isNotEmpty ? task.tags.first : 'Dashboard',
                    style: TextStyle(
                      color: primaryInk,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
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
        SynchroDetailPropertyRow(
          icon: Icons.outlined_flag_rounded,
          label: 'Priority',
          mutedInk: mutedInk,
          child: PopupMenuButton<SynchroPriority>(
            enabled: canEdit,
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
            child: SynchroPriorityPill(priority: task.priority, compact: true),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Icon(Icons.notes_rounded, size: 16, color: mutedInk),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 82,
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
                  controller: descController,
                  focusNode: descFocus,
                  readOnly: !canEdit,
                  maxLines: 3,
                  minLines: 2,
                  style: TextStyle(color: primaryInk, fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: 'Tulis deskripsi tugas...',
                    isDense: true,
                    contentPadding: const EdgeInsets.all(10),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: primaryInk),
                    ),
                  ),
                  onChanged: canEdit ? onDescriptionChanged : null,
                  onTapOutside: canEdit ? (_) => descFocus.unfocus() : null,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Attachment Section
        Row(
          children: [
            Icon(Icons.link_rounded, size: 16, color: mutedInk),
            const SizedBox(width: 6),
            Text(
              'Attachment ($totalAttachments)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (totalAttachments > 0)
              InkWell(
                onTap: () => _downloadAllSummary(context),
                child: Text(
                  'Download All',
                  style: TextStyle(
                    color: isDark
                        ? AppPalette.synchroBlueFgDark
                        : AppPalette.synchroBlueFg,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                    decorationColor: isDark
                        ? AppPalette.synchroBlueFgDark
                        : AppPalette.synchroBlueFg,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (totalAttachments == 0)
          InkWell(
            onTap: canEdit ? () => _pickAndAttachFile(ref) : null,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: softFill,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.upload_file_outlined, size: 17, color: mutedInk),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      canEdit
                          ? 'Ketuk untuk melampirkan file'
                          : 'Belum ada lampiran file',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: mutedInk, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (task.attachmentName != null)
                  SynchroAttachmentFileCard(
                    fileName: task.attachmentName!,
                    fileSize: task.attachmentSize ?? '1.2 MB',
                    cardBg: cardBg,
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
                    cardBg: cardBg,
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
                if (canEdit)
                  InkWell(
                    onTap: () => _pickAndAttachFile(ref),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: softFill,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderColor),
                      ),
                      child: Icon(Icons.add_rounded, size: 18, color: mutedInk),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
