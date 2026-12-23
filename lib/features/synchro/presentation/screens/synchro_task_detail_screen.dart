import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Navigasi halus bergaya slide+fade menuju halaman Detail Task (`ABC Dashboard`, video `00:11`–`00:12`).
Future<void> openSynchroTaskDetailScreen(
  BuildContext context,
  SynchroTaskModel task,
) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => SynchroTaskDetailScreen(taskId: task.id, initialTask: task),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.06, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

/// Halaman Detail Tugas lengkap (`ABC Dashboard`) mengikuti referensi `00:11`–`00:12`:
/// - Breadcrumb `Synchro > My Task > {Title}`
/// - Judul + Priority pill + edit properti inline (`Status`, `Due date`, `Assignee`, `Tags`, `Priority`, `Description`)
/// - Section `Attachment (N)` dengan `FilePicker` + `Download All`
/// - 3 Tab ber-garis bawah: `Subtasks` (`Our Design Process`, checkbox -> auto-update progress!), `Comments` (`@mention` + `Like`), & `Activities`.
class SynchroTaskDetailScreen extends ConsumerStatefulWidget {
  const SynchroTaskDetailScreen({
    super.key,
    required this.taskId,
    required this.initialTask,
  });

  final String taskId;
  final SynchroTaskModel initialTask;

  @override
  ConsumerState<SynchroTaskDetailScreen> createState() =>
      _SynchroTaskDetailScreenState();
}

class _SynchroTaskDetailScreenState
    extends ConsumerState<SynchroTaskDetailScreen> {
  int _activeTabIndex = 0;
  late TextEditingController _descCtrl;
  final TextEditingController _commentCtrl = TextEditingController();
  final TextEditingController _subtaskCtrl = TextEditingController();
  final TextEditingController _subtaskNoteCtrl = TextEditingController();
  final TextEditingController _sectionCtrl = TextEditingController(
    text: 'Our Design Process',
  );
  bool _showMentionSuggestions = false;
  bool _showSubtaskComposer = false;
  bool _sectionExpanded = true;
  String? _replyParentId;
  String? _replyParentAuthor;
  String? _pendingCommentAttachmentName;
  String? _pendingCommentAttachmentSize;
  String? _pendingCommentAttachmentPath;

  @override
  void initState() {
    super.initState();
    _descCtrl = TextEditingController(text: widget.initialTask.description);
    _commentCtrl.addListener(() {
      final shouldShow = RegExp(r'@\w*$').hasMatch(_commentCtrl.text);
      if (shouldShow != _showMentionSuggestions) {
        setState(() => _showMentionSuggestions = shouldShow);
      }
    });
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _commentCtrl.dispose();
    _subtaskCtrl.dispose();
    _subtaskNoteCtrl.dispose();
    _sectionCtrl.dispose();
    super.dispose();
  }

  Future<void> _downloadAllSummary({
    required SynchroTaskModel task,
    required List<SynchroAttachmentModel> attachments,
  }) async {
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
      if (!mounted) return;
      if (saved != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ringkasan lampiran disimpan.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${attachments.length + (task.attachmentName != null ? 1 : 0)} lampiran siap diakses.',
          ),
        ),
      );
    }
  }

  Future<void> _pickCommentAttachment() async {
    final res = await FilePicker.platform.pickFiles(withData: true);
    if (res == null || res.files.isEmpty || !mounted) return;
    final file = res.files.first;
    final sizeKb = (file.size / 1024).clamp(1, 999999);
    final savedPath = await persistPickedAttachmentPath(file);
    if (!mounted) return;
    setState(() {
      _pendingCommentAttachmentName = file.name;
      _pendingCommentAttachmentSize = sizeKb >= 1024
          ? '${(sizeKb / 1024).toStringAsFixed(1)} MB'
          : '${sizeKb.round()} KB';
      _pendingCommentAttachmentPath = savedPath;
    });
  }

  Future<void> _editTitle(SynchroTaskModel task) async {
    final nextTitle = await showTextPromptDialog(
      context: context,
      title: 'Ubah Judul Tugas',
      labelText: 'Judul tugas',
      initialValue: task.title,
      confirmLabel: 'Simpan',
    );
    if (nextTitle == null || nextTitle.trim().isEmpty) return;
    await ref.read(synchroRepositoryProvider).updateTask(
          id: task.id,
          title: nextTitle.trim(),
        );
  }

  Future<void> _editSubtaskPopup(SynchroSubtaskModel item) async {
    final titleCtrl = TextEditingController(text: item.title);
    final noteCtrl = TextEditingController(text: item.note);
    final secCtrl = TextEditingController(text: item.sectionTitle);
    String? errorText;

    await showSynchroPopupDialog<void>(
      context: context,
      barrierLabel: 'Edit Subtask',
      maxWidth: 440,
      maxHeight: 400,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setModalState) {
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
                title: 'Edit Subtask',
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    children: [
                      TextField(
                        controller: secCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Section',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: titleCtrl,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: 'Judul Subtask',
                          errorText: errorText,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: noteCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Catatan (opsional)',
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
                      ),
                      onPressed: () async {
                        final clean = titleCtrl.text.trim();
                        if (clean.isEmpty) {
                          setModalState(
                            () => errorText = 'Judul subtask wajib diisi.',
                          );
                          return;
                        }
                        await ref.read(synchroRepositoryProvider).updateSubtask(
                              id: item.id,
                              title: clean,
                              note: noteCtrl.text,
                              sectionTitle: secCtrl.text,
                            );
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      },
                      child: const Text('Save'),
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

  Future<void> _pickAndAttachFile(SynchroTaskModel task) async {
    final res = await FilePicker.platform.pickFiles(withData: true);
    if (res == null || res.files.isEmpty) return;
    final picked = res.files.first;
    final bytes = picked.size;
    final sizeLabel = bytes >= 1024 * 1024
        ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(bytes / 1024).clamp(1, 999).round()} KB';
    final savedPath = await persistPickedAttachmentPath(picked);
    await ref.read(synchroRepositoryProvider).addAttachment(
          targetType: 'task',
          targetId: task.id,
          workspaceId: task.workspaceId,
          fileName: picked.name,
          fileSize: sizeLabel,
          filePath: savedPath,
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? AppPalette.synchroBgDark : Colors.white;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroSoftFillLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    final tasks =
        ref.watch(synchroTasksProvider).value ?? const <SynchroTaskModel>[];
    final task = tasks.where((t) => t.id == widget.taskId).firstOrNull ??
        widget.initialTask;

    final subtasks =
        ref.watch(synchroSubtasksProvider(task.id)).value ??
            const <SynchroSubtaskModel>[];
    final attachments =
        ref.watch(synchroAttachmentsProvider(task.id)).value ??
            const <SynchroAttachmentModel>[];
    final comments =
        ref.watch(synchroTargetCommentsProvider(task.id)).value ??
            const <SynchroCommentModel>[];
    final activities =
        (ref.watch(synchroActivitiesProvider).value ??
                const <SynchroActivityModel>[])
            .where((a) => a.targetId == task.id)
            .toList();
    final members =
        ref.watch(activeWorkspaceMembersProvider).value ?? const [];
    final canEdit = ref.watch(activeWorkspaceRoleProvider).canEdit;
    final actorName = ref.read(synchroActorNameProvider);
    final userEmail =
        ref.watch(currentUserProvider)?.email ?? 'gilang@notify.app';

    final mentionCandidates = <String>{
      'kiaralaras',
      'joetesla',
      'tania',
      actorName.toLowerCase().replaceAll(' ', ''),
      for (final m in members) m.email.split('@').first,
    }.toList();

    final assigneeCandidates = <String>{
      actorName,
      'Kiara Laras',
      'Joe Tesla',
      'Tania',
      for (final m in members) m.email.split('@').first,
    }.toList();

    final totalAttachments =
        attachments.length + (task.attachmentName != null ? 1 : 0);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            Text(
              'All Task',
              style: TextStyle(
                color: mutedInk,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 15,
                color: mutedInk,
              ),
            ),
            Expanded(
              child: Text(
                task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: primaryInk,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Menu Tugas',
            onSelected: (value) async {
              if (value == 'copy') {
                await Clipboard.setData(
                  ClipboardData(text: 'synchro://task/${task.id}'),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Tautan tugas disalin')),
                  );
                }
              } else if (value == 'rename' && canEdit) {
                await _editTitle(task);
              } else if (value == 'delete' && canEdit) {
                await ref.read(synchroRepositoryProvider).deleteTask(task.id);
                if (context.mounted) Navigator.of(context).pop();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'copy', child: Text('Salin Tautan')),
              if (canEdit) ...[
                const PopupMenuItem(value: 'rename', child: Text('Ubah Judul')),
                const PopupMenuDivider(),
                const PopupMenuItem(value: 'delete', child: Text('Hapus Tugas')),
              ],
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: borderColor),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          // Cover / Image Icon Box (sesuai screenshot detail)
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: canEdit ? () => _pickAndAttachFile(task) : null,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: softFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 20,
                  color: mutedInk,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Title Row + Priority badge + New Subtask CTA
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
                      onTap: canEdit ? () => _editTitle(task) : null,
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
                            Icon(
                              Icons.edit_outlined,
                              size: 15,
                              color: mutedInk,
                            ),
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
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryInk,
                    foregroundColor:
                        isDark ? AppPalette.synchroBlack : Colors.white,
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () {
                    setState(() {
                      _activeTabIndex = 0;
                      _showSubtaskComposer = true;
                    });
                  },
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text(
                    'New subtask',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Key-Value Properties Table
          _DetailPropertyRow(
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
          _DetailPropertyRow(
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
          _DetailPropertyRow(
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
          _DetailPropertyRow(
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
          _DetailPropertyRow(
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
                    controller: _descCtrl,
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
                    onSubmitted: canEdit
                        ? (val) => ref
                            .read(synchroRepositoryProvider)
                            .updateTask(id: task.id, description: val)
                        : null,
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
                  onTap: () => _downloadAllSummary(
                    task: task,
                    attachments: attachments,
                  ),
                  child: Text(
                    'Download All',
                    style: TextStyle(
                      color: AppPalette.synchroBlueFg,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                      decorationColor: AppPalette.synchroBlueFg,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (totalAttachments == 0)
            InkWell(
              onTap: canEdit ? () => _pickAndAttachFile(task) : null,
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
                    Text(
                      canEdit
                          ? 'Ketuk untuk melampirkan file'
                          : 'Belum ada lampiran file',
                      style: TextStyle(color: mutedInk, fontSize: 12.5),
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
                    _AttachmentFileCard(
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
                  for (final att in attachments) ...[
                    _AttachmentFileCard(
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
                  ],
                  if (canEdit)
                    InkWell(
                      onTap: () => _pickAndAttachFile(task),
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
          const SizedBox(height: 18),
          Divider(height: 1, thickness: 1, color: borderColor),
          const SizedBox(height: 14),

          // Segmented Pill Tabs: Subtasks | Comments | Activities (sesuai screenshot)
          Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: softFill,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor, width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SegmentedDetailTabButton(
                      label: 'Subtasks',
                      count: 0,
                      isActive: _activeTabIndex == 0,
                      cardBg: cardBg,
                      primaryInk: primaryInk,
                      mutedInk: mutedInk,
                      onTap: () => setState(() => _activeTabIndex = 0),
                    ),
                    _SegmentedDetailTabButton(
                      label: 'Comments',
                      count: comments.length,
                      isActive: _activeTabIndex == 1,
                      cardBg: cardBg,
                      primaryInk: primaryInk,
                      mutedInk: mutedInk,
                      onTap: () => setState(() => _activeTabIndex = 1),
                    ),
                    _SegmentedDetailTabButton(
                      label: 'Activities',
                      count: activities.length,
                      isActive: _activeTabIndex == 2,
                      cardBg: cardBg,
                      primaryInk: primaryInk,
                      mutedInk: mutedInk,
                      onTap: () => setState(() => _activeTabIndex = 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: switch (_activeTabIndex) {
              0 => _buildSubtasksTab(
                  task: task,
                  subtasks: subtasks,
                  canEdit: canEdit,
                  cardBg: cardBg,
                  softFill: softFill,
                  borderColor: borderColor,
                  primaryInk: primaryInk,
                  mutedInk: mutedInk,
                ),
              1 => _buildCommentsTab(
                  task: task,
                  comments: comments,
                  canEdit: canEdit,
                  mentionCandidates: mentionCandidates,
                  actorName: actorName,
                  userEmail: userEmail,
                  cardBg: cardBg,
                  softFill: softFill,
                  borderColor: borderColor,
                  primaryInk: primaryInk,
                  mutedInk: mutedInk,
                ),
              _ => _buildActivitiesTab(
                  activities: activities,
                  cardBg: cardBg,
                  borderColor: borderColor,
                  primaryInk: primaryInk,
                  mutedInk: mutedInk,
                ),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSubtasksTab({
    required SynchroTaskModel task,
    required List<SynchroSubtaskModel> subtasks,
    required bool canEdit,
    required Color cardBg,
    required Color softFill,
    required Color borderColor,
    required Color primaryInk,
    required Color mutedInk,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final grouped = <String, List<SynchroSubtaskModel>>{};
    for (final s in subtasks) {
      grouped.putIfAbsent(s.sectionTitle, () => []).add(s);
    }

    return Column(
      key: const ValueKey('subtasks_tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (grouped.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: [
                Text(
                  'Belum ada subtask di tugas ini.',
                  style: TextStyle(color: mutedInk, fontSize: 13),
                ),
                if (canEdit) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () =>
                        setState(() => _showSubtaskComposer = true),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Tambah Subtask Pertama'),
                  ),
                ],
              ],
            ),
          )
        else
          for (final entry in grouped.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () =>
                        setState(() => _sectionExpanded = !_sectionExpanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.key,
                              style: TextStyle(
                                color: primaryInk,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 78,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: (task.progress.clamp(0, 100)) / 100.0,
                                minHeight: 4.5,
                                backgroundColor: isDark
                                    ? AppPalette.synchroBarTrackDark
                                    : AppPalette.synchroBarTrackLight,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  synchroProgressColor(
                                    task.progress,
                                    task.status,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Progress : ${task.progress}%',
                            style: TextStyle(
                              color: mutedInk,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            _sectionExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: mutedInk,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_sectionExpanded) ...[
                    const SizedBox(height: 10),
                    for (final item in entry.value)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 12, right: 6),
                              child: Icon(
                                Icons.drag_indicator_rounded,
                                size: 17,
                                color: mutedInk.withValues(alpha: 0.6),
                              ),
                            ),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(
                                  8,
                                  8,
                                  10,
                                  10,
                                ),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Checkbox(
                                          value: item.isDone,
                                          activeColor: primaryInk,
                                          visualDensity: VisualDensity.compact,
                                          onChanged: canEdit
                                              ? (_) => ref
                                                  .read(
                                                    synchroRepositoryProvider,
                                                  )
                                                  .toggleSubtask(item)
                                              : null,
                                        ),
                                        Expanded(
                                          child: Text(
                                            item.title,
                                            style: TextStyle(
                                              color: primaryInk,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              decoration: item.isDone
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                            ),
                                          ),
                                        ),
                                        if (canEdit) ...[
                                          IconButton(
                                            tooltip: 'Edit subtask',
                                            icon: Icon(
                                              Icons.edit_outlined,
                                              size: 15,
                                              color: mutedInk,
                                            ),
                                            constraints: const BoxConstraints(
                                              minWidth: 28,
                                              minHeight: 28,
                                            ),
                                            padding: EdgeInsets.zero,
                                            onPressed: () =>
                                                _editSubtaskPopup(item),
                                          ),
                                          IconButton(
                                            tooltip: 'Hapus subtask',
                                            icon: Icon(
                                              Icons.close,
                                              size: 16,
                                              color: mutedInk,
                                            ),
                                            constraints: const BoxConstraints(
                                              minWidth: 28,
                                              minHeight: 28,
                                            ),
                                            padding: EdgeInsets.zero,
                                            onPressed: () => ref
                                                .read(synchroRepositoryProvider)
                                                .deleteSubtask(item),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (item.note.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Container(
                                        margin: const EdgeInsets.only(left: 10),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: softFill,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          'Note: ${item.note}',
                                          style: TextStyle(
                                            color: mutedInk,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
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
        if (_showSubtaskComposer && canEdit) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _sectionCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Section',
                    hintText: 'Misal: Our Design Process',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _subtaskCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Judul Subtask',
                    hintText: 'Misal: Meeting & Video Mapping',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _subtaskNoteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
                    hintText: 'Note: ...',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () =>
                          setState(() => _showSubtaskComposer = false),
                      child: const Text('Batal'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: primaryInk),
                      onPressed: () async {
                        final clean = _subtaskCtrl.text.trim();
                        if (clean.isEmpty) return;
                        await ref.read(synchroRepositoryProvider).addSubtask(
                              taskId: task.id,
                              workspaceId: task.workspaceId,
                              title: clean,
                              sectionTitle: _sectionCtrl.text.trim(),
                              note: _subtaskNoteCtrl.text.trim(),
                              sortOrder: subtasks.length,
                            );
                        _subtaskCtrl.clear();
                        _subtaskNoteCtrl.clear();
                        setState(() => _showSubtaskComposer = false);
                      },
                      child: const Text('Simpan Subtask'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ] else if (grouped.isNotEmpty && canEdit)
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () => setState(() {
                  _sectionCtrl.text = grouped.keys.first;
                  _showSubtaskComposer = true;
                }),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add Subtask'),
              ),
              TextButton.icon(
                onPressed: () => setState(() {
                  _sectionCtrl.text = 'Section ${grouped.length + 1}';
                  _showSubtaskComposer = true;
                }),
                icon: const Icon(Icons.playlist_add_rounded, size: 17),
                label: const Text('Add Section'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildCommentsTab({
    required SynchroTaskModel task,
    required List<SynchroCommentModel> comments,
    required bool canEdit,
    required List<String> mentionCandidates,
    required String actorName,
    required String userEmail,
    required Color cardBg,
    required Color softFill,
    required Color borderColor,
    required Color primaryInk,
    required Color mutedInk,
  }) {
    final topLevel = comments.where((c) => c.parentCommentId == null).toList();
    List<SynchroCommentModel> repliesFor(String parentId) =>
        comments.where((c) => c.parentCommentId == parentId).toList();

    Widget buildCommentCard(
      SynchroCommentModel c, {
      bool isReply = false,
    }) {
      return Container(
        margin: EdgeInsets.only(bottom: 10, left: isReply ? 24 : 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isReply ? softFill : cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SynchroAvatarStack(
                  names: [c.authorName],
                  size: 24,
                  maxVisible: 1,
                  showOverflowCount: false,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.authorName,
                    style: TextStyle(
                      color: primaryInk,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (canEdit)
                  InkWell(
                    onTap: () => ref
                        .read(synchroRepositoryProvider)
                        .deleteComment(c.id),
                    child: Text(
                      'Delete',
                      style: TextStyle(color: mutedInk, fontSize: 11.5),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              c.content,
              style: TextStyle(color: primaryInk, fontSize: 13),
            ),
            if (c.attachmentName != null) ...[
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => showSynchroAttachmentPreviewPopup(
                  context: context,
                  fileName: c.attachmentName!,
                  fileSize: c.attachmentSize ?? '',
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isReply ? cardBg : softFill,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.attach_file_rounded, size: 14, color: mutedInk),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '${c.attachmentName!} (${c.attachmentSize ?? ""})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppPalette.synchroBlueFg,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                InkWell(
                  onTap: () => ref
                      .read(synchroRepositoryProvider)
                      .toggleCommentLike(c),
                  child: Row(
                    children: [
                      Icon(
                        c.isLiked
                            ? Icons.thumb_up_alt_rounded
                            : Icons.thumb_up_alt_outlined,
                        size: 14,
                        color: c.isLiked ? AppPalette.synchroOrange : mutedInk,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        c.likesCount > 0 ? 'Liked (${c.likesCount})' : 'Like',
                        style: TextStyle(
                          color: c.isLiked
                              ? AppPalette.synchroOrange
                              : mutedInk,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                InkWell(
                  onTap: () {
                    setState(() {
                      _replyParentId = isReply ? c.parentCommentId : c.id;
                      _replyParentAuthor = c.authorName;
                    });
                    final handle =
                        c.authorName.toLowerCase().replaceAll(' ', '');
                    _commentCtrl.text = '@$handle ';
                  },
                  child: Text(
                    'Reply',
                    style: TextStyle(color: mutedInk, fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Column(
      key: const ValueKey('comments_tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in topLevel) ...[
          buildCommentCard(c),
          for (final reply in repliesFor(c.id))
            buildCommentCard(reply, isReply: true),
        ],
        if (_replyParentAuthor != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Membalas $_replyParentAuthor',
                    style: TextStyle(
                      color: primaryInk,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => setState(() {
                    _replyParentId = null;
                    _replyParentAuthor = null;
                  }),
                  child: Icon(Icons.close, size: 15, color: mutedInk),
                ),
              ],
            ),
          ),
        if (_pendingCommentAttachmentName != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showSynchroAttachmentPreviewPopup(
                context: context,
                fileName: _pendingCommentAttachmentName!,
                fileSize: _pendingCommentAttachmentSize ?? '1 KB',
                filePath: _pendingCommentAttachmentPath,
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 14,
                      color: AppPalette.synchroBlueFg,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '$_pendingCommentAttachmentName ($_pendingCommentAttachmentSize)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: primaryInk,
                          fontSize: 12,
                          decoration: TextDecoration.underline,
                          decorationColor: mutedInk,
                        ),
                      ),
                    ),
                    Text(
                      'Preview',
                      style: TextStyle(
                        color: AppPalette.synchroBlueFg,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => setState(() {
                        _pendingCommentAttachmentName = null;
                        _pendingCommentAttachmentSize = null;
                        _pendingCommentAttachmentPath = null;
                      }),
                      child: Icon(Icons.close, size: 15, color: mutedInk),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_showMentionSuggestions)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Wrap(
              spacing: 6,
              children: [
                for (final handle in mentionCandidates)
                  ActionChip(
                    label: Text('@$handle', style: const TextStyle(fontSize: 12)),
                    onPressed: () {
                      final replaced = _commentCtrl.text.replaceFirst(
                        RegExp(r'@\w*$'),
                        '@$handle ',
                      );
                      _commentCtrl.value = TextEditingValue(
                        text: replaced,
                        selection: TextSelection.collapsed(
                          offset: replaced.length,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        Row(
          children: [
            IconButton(
              tooltip: 'Lampirkan file ke komentar',
              onPressed: _pickCommentAttachment,
              icon: Icon(Icons.attach_file_rounded, size: 19, color: mutedInk),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                minimumSize: const Size(34, 34),
                padding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: TextField(
                controller: _commentCtrl,
                decoration: InputDecoration(
                  hintText: 'Add a comment... (ketik @mention)',
                  isDense: true,
                  filled: true,
                  fillColor: softFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: primaryInk),
              onPressed: () async {
                final text = _commentCtrl.text.trim();
                if (text.isEmpty && _pendingCommentAttachmentName == null) {
                  return;
                }
                await ref.read(synchroRepositoryProvider).addComment(
                      workspaceId: task.workspaceId,
                      targetType: 'task',
                      targetId: task.id,
                      targetTitle: task.title,
                      parentCommentId: _replyParentId,
                      authorName: actorName,
                      authorEmail: userEmail,
                      content: text,
                      attachmentName: _pendingCommentAttachmentName,
                      attachmentSize: _pendingCommentAttachmentSize,
                    );
                _commentCtrl.clear();
                setState(() {
                  _replyParentId = null;
                  _replyParentAuthor = null;
                  _pendingCommentAttachmentName = null;
                  _pendingCommentAttachmentSize = null;
                  _pendingCommentAttachmentPath = null;
                });
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActivitiesTab({
    required List<SynchroActivityModel> activities,
    required Color cardBg,
    required Color borderColor,
    required Color primaryInk,
    required Color mutedInk,
  }) {
    if (activities.isEmpty) {
      return Container(
        key: const ValueKey('activities_tab'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Text(
          'Belum ada aktivitas tercatat untuk tugas ini.',
          style: TextStyle(color: mutedInk, fontSize: 13),
        ),
      );
    }
    return Column(
      key: const ValueKey('activities_tab'),
      children: [
        for (final act in activities)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                SynchroAvatarStack(
                  names: [act.actorName],
                  size: 24,
                  maxVisible: 1,
                  showOverflowCount: false,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: TextStyle(color: primaryInk, fontSize: 12.5),
                      children: [
                        TextSpan(
                          text: act.actorName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: ' ${act.actionText} '),
                        TextSpan(
                          text: act.targetTitle,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DetailPropertyRow extends StatelessWidget {
  const _DetailPropertyRow({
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
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: mutedInk),
          const SizedBox(width: 8),
          SizedBox(
            width: 82,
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

class _AttachmentFileCard extends StatelessWidget {
  const _AttachmentFileCard({
    required this.fileName,
    required this.fileSize,
    required this.cardBg,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
    this.onTap,
    this.onDownload,
    this.onDelete,
  });

  final String fileName;
  final String fileSize;
  final Color cardBg;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;
  final VoidCallback? onTap;
  final VoidCallback? onDownload;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final isPdf = fileName.toLowerCase().endsWith('.pdf');
    return Container(
      width: 244,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap ?? onDownload,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color:
                      isPdf ? AppPalette.synchroRedBg : AppPalette.synchroBlack,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Text(
                  isPdf ? 'PDF' : 'FILE',
                  style: TextStyle(
                    color: isPdf ? AppPalette.synchroRedFg : Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: primaryInk,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          fileSize,
                          style: TextStyle(color: mutedInk, fontSize: 11),
                        ),
                        InkWell(
                          onTap: onDownload,
                          child: Text(
                            'Download file',
                            style: TextStyle(
                              color: AppPalette.synchroBlueFg,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                              decorationColor: AppPalette.synchroBlueFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Hapus lampiran',
                  icon: Icon(Icons.close, size: 15, color: mutedInk),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentedDetailTabButton extends StatelessWidget {
  const _SegmentedDetailTabButton({
    required this.label,
    required this.count,
    required this.isActive,
    required this.cardBg,
    required this.primaryInk,
    required this.mutedInk,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool isActive;
  final Color cardBg;
  final Color primaryInk;
  final Color mutedInk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? cardBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isActive
              ? const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ]
              : const [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isActive ? primaryInk : mutedInk,
                fontSize: 12.5,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: isActive
                      ? mutedInk.withValues(alpha: 0.12)
                      : cardBg.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: primaryInk,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
