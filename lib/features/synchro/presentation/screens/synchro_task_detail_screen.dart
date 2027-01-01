import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/ai/presentation/widgets/ai_subtask_generator_dialog.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/domain/synchro_recurrence.dart';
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
    this.embedded = false,
  });

  final String taskId;
  final SynchroTaskModel initialTask;
  final bool embedded;

  @override
  ConsumerState<SynchroTaskDetailScreen> createState() =>
      _SynchroTaskDetailScreenState();
}

class _SynchroTaskDetailScreenState
    extends ConsumerState<SynchroTaskDetailScreen> {
  int _activeTabIndex = 0;
  late TextEditingController _descCtrl;
  final FocusNode _descFocus = FocusNode();
  Timer? _descDebounce;
  bool _descDirty = false;
  final TextEditingController _commentCtrl = TextEditingController();
  final TextEditingController _subtaskCtrl = TextEditingController();
  final TextEditingController _subtaskDescCtrl = TextEditingController();
  final TextEditingController _subtaskNoteCtrl = TextEditingController();
  final TextEditingController _sectionCtrl = TextEditingController(
    text: 'Our Design Process',
  );
  bool _showMentionSuggestions = false;
  bool _showSubtaskComposer = false;
  bool _inlineShowSectionField = false;
  bool _inlineShowDescription = true;
  bool _inlineShowNote = false;
  String? _inlineSubtaskAssignee;
  final Set<String> _collapsedSections = {};
  String? _replyParentId;
  String? _replyParentAuthor;
  String? _pendingCommentAttachmentName;
  String? _pendingCommentAttachmentSize;
  String? _pendingCommentAttachmentPath;

  @override
  void initState() {
    super.initState();
    _descCtrl = TextEditingController(text: widget.initialTask.description);
    _descFocus.addListener(() {
      if (!_descFocus.hasFocus && _descDirty) {
        unawaited(_flushDescriptionSave());
      }
    });
    _commentCtrl.addListener(() {
      final shouldShow = RegExp(r'@\w*$').hasMatch(_commentCtrl.text);
      if (shouldShow != _showMentionSuggestions) {
        setState(() => _showMentionSuggestions = shouldShow);
      }
    });
  }

  @override
  void didUpdateWidget(covariant SynchroTaskDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.taskId != widget.taskId) {
      if (_descDirty) {
        _descDirty = false;
        _descDebounce?.cancel();
        unawaited(
          ref.read(synchroRepositoryProvider).updateTask(
                id: oldWidget.taskId,
                description: _descCtrl.text,
              ),
        );
      }
      _descCtrl.text = widget.initialTask.description;
      _showSubtaskComposer = false;
      _inlineSubtaskAssignee = null;
      _replyParentId = null;
      _replyParentAuthor = null;
      _pendingCommentAttachmentName = null;
      _pendingCommentAttachmentSize = null;
      _pendingCommentAttachmentPath = null;
    }
  }

  Future<void> _flushDescriptionSave() async {
    _descDebounce?.cancel();
    if (!_descDirty) return;
    _descDirty = false;
    final repo = ref.read(synchroRepositoryProvider);
    await repo.updateTask(id: widget.taskId, description: _descCtrl.text);
  }

  void _onDescriptionChanged(String _) {
    _descDirty = true;
    _descDebounce?.cancel();
    _descDebounce = Timer(const Duration(milliseconds: 600), () {
      if (mounted) unawaited(_flushDescriptionSave());
    });
  }

  @override
  void dispose() {
    _descDebounce?.cancel();
    if (_descDirty) {
      unawaited(
        ref.read(synchroRepositoryProvider).updateTask(
              id: widget.taskId,
              description: _descCtrl.text,
            ),
      );
    }
    _descFocus.dispose();
    _descCtrl.dispose();
    _commentCtrl.dispose();
    _subtaskCtrl.dispose();
    _subtaskDescCtrl.dispose();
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

  Future<void> _pickCommentAttachment(String workspaceId) async {
    final res = await FilePicker.platform.pickFiles(withData: true);
    if (res == null || res.files.isEmpty || !mounted) return;
    final file = res.files.first;
    final sizeKb = (file.size / 1024).clamp(1, 999999);
    final savedPath = await persistPickedAttachmentPath(
      file,
      workspaceId: workspaceId,
    );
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
      builder: (dialogContext) => SynchroDisposableScope(
        onDispose: () {
          titleCtrl.dispose();
          noteCtrl.dispose();
          secCtrl.dispose();
        },
        child: StatefulBuilder(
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SynchroLabeledField(
                          label: 'Section',
                          child: TextField(
                            controller: secCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Misal: Our Design Process',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        SynchroLabeledField(
                          label: 'Judul Subtask',
                          child: TextField(
                            controller: titleCtrl,
                            autofocus: true,
                            decoration: InputDecoration(
                              hintText: 'Tulis judul subtask...',
                              errorText: errorText,
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        SynchroLabeledField(
                          label: 'Catatan (opsional)',
                          child: TextField(
                            controller: noteCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Tambahkan catatan singkat...',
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
                        ),
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppPalette.ctaBg(isDark),
                          foregroundColor: AppPalette.ctaFg(isDark),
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

  Future<void> _pickCoverImage(SynchroTaskModel task) async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final picked = res.files.first;
    final savedPath = await persistPickedAttachmentPath(
      picked,
      workspaceId: task.workspaceId,
    );
    if (savedPath == null || savedPath.isEmpty) return;
    await ref
        .read(taskCoverImagesProvider.notifier)
        .setCover(task.id, savedPath);
  }

  Widget _buildCoverSection({
    required SynchroTaskModel task,
    required String? coverValue,
    required bool canEdit,
    required Color softFill,
    required Color borderColor,
    required Color mutedInk,
    required Color primaryInk,
  }) {
    Widget buildMenuButton({required Widget child}) {
      return PopupMenuButton<String>(
        tooltip: 'Atur Cover',
        onSelected: (value) async {
          if (value == 'upload') {
            await _pickCoverImage(task);
          } else if (value == 'remove') {
            await ref
                .read(taskCoverImagesProvider.notifier)
                .removeCover(task.id);
          } else if (value.startsWith('preset:')) {
            await ref
                .read(taskCoverImagesProvider.notifier)
                .setCover(task.id, value);
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(
            value: 'upload',
            child: Row(
              children: [
                Icon(Icons.upload_outlined, size: 17),
                SizedBox(width: 8),
                Text('Unggah Gambar Cover'),
              ],
            ),
          ),
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'preset:synchro_wave',
            child: Text('Preset: Synchro Dark Wave'),
          ),
          const PopupMenuItem(
            value: 'preset:coral_dusk',
            child: Text('Preset: Coral Dusk'),
          ),
          const PopupMenuItem(
            value: 'preset:slate_grid',
            child: Text('Preset: Slate Minimal'),
          ),
          if (coverValue != null) ...[
            const PopupMenuDivider(),
            const PopupMenuItem(
              value: 'remove',
              child: Text('Hapus Cover'),
            ),
          ],
        ],
        child: child,
      );
    }

    if (coverValue == null || coverValue.isEmpty) {
      if (!canEdit) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.centerLeft,
        child: buildMenuButton(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 18,
                  color: mutedInk,
                ),
                const SizedBox(width: 6),
                Text(
                  'Add cover',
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
      );
    }

    Widget buildCoverBackdrop() {
      if (coverValue.startsWith('preset:')) {
        final colors = switch (coverValue) {
          'preset:coral_dusk' => const [
              Color(0xFF1F1624),
              Color(0xFF7C2D12),
              Color(0xFFFF6B35),
            ],
          'preset:slate_grid' => const [
              Color(0xFF18181B),
              Color(0xFF3F3F46),
              Color(0xFF52525B),
            ],
          _ => const [
              Color(0xFF0A1926),
              Color(0xFF164E63),
              Color(0xFF9A3412),
            ],
        };
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -24,
                top: -28,
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              ),
              Positioned(
                left: 36,
                bottom: -36,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppPalette.synchroOrange.withValues(alpha: 0.16),
                  ),
                ),
              ),
            ],
          ),
        );
      }
      if (coverValue.startsWith('http://') ||
          coverValue.startsWith('https://')) {
        return Image.network(
          coverValue,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(color: softFill),
        );
      }
      if (!kIsWeb && File(coverValue).existsSync()) {
        return Image.file(
          File(coverValue),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(color: softFill),
        );
      }
      return Container(color: softFill);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 132,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            buildCoverBackdrop(),
            if (canEdit)
              Positioned(
                right: 10,
                top: 10,
                child: buildMenuButton(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.photo_camera_outlined,
                          size: 14,
                          color: Colors.white,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Cover',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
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
    if (!_descFocus.hasFocus && !_descDirty && _descCtrl.text != task.description) {
      _descCtrl.text = task.description;
    }

    final subtasks =
        ref.watch(synchroSubtasksProvider(task.id)).value ??
            const <SynchroSubtaskModel>[];
    final taskRecurrence = ref.watch(
      synchroRecurrenceRulesProvider.select(
        (map) =>
            map[SynchroRecurrenceRulesNotifier.taskKey(task.id)] ??
            SynchroRecurrence.none,
      ),
    );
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
    final coverValue = ref.watch(taskCoverImagesProvider)[task.id];

    final contentListView = ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        16,
        widget.embedded ? 14 : 16,
        16,
        40,
      ),
      children: [
        // Cover Banner / Add Cover (sesuai video referensi Inbox & Detail Task)
        _buildCoverSection(
          task: task,
          coverValue: coverValue,
          canEdit: canEdit,
          softFill: softFill,
          borderColor: borderColor,
          mutedInk: mutedInk,
          primaryInk: primaryInk,
        ),
        if (coverValue != null || canEdit) const SizedBox(height: 12),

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
                      onPressed: () {
                        setState(() => _activeTabIndex = 0);
                        showAiSubtaskGeneratorDialog(
                          context: context,
                          ref: ref,
                          task: task,
                          existingSubtasks: subtasks,
                          defaultSection: _sectionCtrl.text,
                        );
                      },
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
                      onPressed: () {
                        setState(() {
                          _activeTabIndex = 0;
                          _showSubtaskComposer = true;
                        });
                      },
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
                    focusNode: _descFocus,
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
                    onChanged: canEdit ? _onDescriptionChanged : null,
                    onTapOutside: canEdit ? (_) => _descFocus.unfocus() : null,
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
                  assigneeCandidates: assigneeCandidates,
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
                  attachments: attachments,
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
      );

    if (widget.embedded) {
      return Container(
        color: bg,
        child: contentListView,
      );
    }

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
                final confirmed = await showSynchroConfirmDialog(
                  context: context,
                  title: 'Hapus Tugas?',
                  message:
                      'Tugas "${task.title}" akan dihapus secara permanen beserta subtask dan komentarnya.',
                );
                if (!confirmed) return;
                await ref.read(synchroRepositoryProvider).deleteTask(task.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Tugas "${task.title}" dihapus.')),
                  );
                  Navigator.of(context).pop();
                }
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
      body: contentListView,
    );
  }

  Future<void> _submitInlineSubtask({
    required SynchroTaskModel task,
    required int sortOrder,
  }) async {
    final clean = _subtaskCtrl.text.trim();
    if (clean.isEmpty) return;
    final parts = <String>[
      if (_subtaskDescCtrl.text.trim().isNotEmpty) _subtaskDescCtrl.text.trim(),
      if (_subtaskNoteCtrl.text.trim().isNotEmpty) _subtaskNoteCtrl.text.trim(),
      if (_inlineSubtaskAssignee != null) 'Assignee: $_inlineSubtaskAssignee',
    ];
    await ref.read(synchroRepositoryProvider).addSubtask(
          taskId: task.id,
          workspaceId: task.workspaceId,
          title: clean,
          sectionTitle: _sectionCtrl.text.trim(),
          note: parts.join(' • '),
          sortOrder: sortOrder,
        );
    if (!mounted) return;
    _subtaskCtrl.clear();
    _subtaskDescCtrl.clear();
    _subtaskNoteCtrl.clear();
    setState(() {
      _inlineSubtaskAssignee = null;
      _inlineShowSectionField = false;
      _showSubtaskComposer = false;
    });
  }

  Widget _buildSubtasksTab({
    required SynchroTaskModel task,
    required List<SynchroSubtaskModel> subtasks,
    required List<String> assigneeCandidates,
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
            Builder(
              builder: (context) {
                final isExpanded = !_collapsedSections.contains(entry.key);
                final sectionDone = entry.value.where((e) => e.isDone).length;
                final sectionPct = entry.value.isEmpty
                    ? 0
                    : ((sectionDone / entry.value.length) * 100)
                        .round()
                        .clamp(0, 100);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: () => setState(() {
                          if (!_collapsedSections.add(entry.key)) {
                            _collapsedSections.remove(entry.key);
                          }
                        }),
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
                                    value: sectionPct / 100.0,
                                    minHeight: 4.5,
                                    backgroundColor: isDark
                                        ? AppPalette.synchroBarTrackDark
                                        : AppPalette.synchroBarTrackLight,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      synchroProgressColor(
                                        sectionPct,
                                        task.status,
                                        isDark: isDark,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Progress : $sectionPct%',
                                style: TextStyle(
                                  color: mutedInk,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                isExpanded
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: mutedInk,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (isExpanded) ...[
                        const SizedBox(height: 10),
                        for (final item in entry.value)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 12,
                                    right: 6,
                                  ),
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
                                              visualDensity:
                                                  VisualDensity.compact,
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
                                                      ? TextDecoration
                                                          .lineThrough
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
                                                constraints:
                                                    const BoxConstraints(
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
                                                constraints:
                                                    const BoxConstraints(
                                                  minWidth: 28,
                                                  minHeight: 28,
                                                ),
                                                padding: EdgeInsets.zero,
                                                onPressed: () => ref
                                                    .read(
                                                      synchroRepositoryProvider,
                                                    )
                                                    .deleteSubtask(item),
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (item.note.isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          Container(
                                            margin:
                                                const EdgeInsets.only(left: 10),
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
                );
              },
            ),
        if (_showSubtaskComposer && canEdit) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 14, right: 6),
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    size: 17,
                    color: mutedInk.withValues(alpha: 0.6),
                  ),
                ),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: primaryInk, width: 1.2),
                      boxShadow: AppShadows.card(isDark),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_inlineShowSectionField) ...[
                          SynchroLabeledField(
                            label: 'Nama Section',
                            child: TextField(
                              controller: _sectionCtrl,
                              style: const TextStyle(fontSize: 12.5),
                              decoration: const InputDecoration(
                                hintText: 'Misal: Our Design Process',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        Row(
                          children: [
                            Icon(
                              Icons.check_box_outline_blank_rounded,
                              size: 19,
                              color: mutedInk,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _subtaskCtrl,
                                autofocus: true,
                                style: TextStyle(
                                  color: primaryInk,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'New subtask',
                                  hintStyle: TextStyle(
                                    color: mutedInk,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  filled: false,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                ),
                                onSubmitted: (_) => _submitInlineSubtask(
                                  task: task,
                                  sortOrder: subtasks.length,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_inlineShowDescription) ...[
                          const SizedBox(height: 6),
                          TextField(
                            controller: _subtaskDescCtrl,
                            style: TextStyle(color: primaryInk, fontSize: 12.5),
                            decoration: InputDecoration(
                              hintText: 'Description',
                              hintStyle: TextStyle(
                                color: mutedInk,
                                fontSize: 12.5,
                              ),
                              filled: true,
                              fillColor: softFill,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: primaryInk),
                              ),
                            ),
                          ),
                        ],
                        if (_inlineShowNote) ...[
                          const SizedBox(height: 6),
                          TextField(
                            controller: _subtaskNoteCtrl,
                            style: TextStyle(color: primaryInk, fontSize: 12),
                            decoration: InputDecoration(
                              hintText: 'Note: tambahkan catatan singkat...',
                              hintStyle: TextStyle(
                                color: mutedInk,
                                fontSize: 12,
                              ),
                              filled: true,
                              fillColor: softFill,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: primaryInk),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _InlineComposerActionChip(
                                  icon: Icons.note_add_outlined,
                                  label: _inlineShowNote
                                      ? 'Hide Note'
                                      : 'Add Note',
                                  active: _inlineShowNote,
                                  softFill: softFill,
                                  borderColor: borderColor,
                                  primaryInk: primaryInk,
                                  mutedInk: mutedInk,
                                  onTap: () => setState(
                                    () => _inlineShowNote = !_inlineShowNote,
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  tooltip: 'Pilih Assignee',
                                  onSelected: (name) => setState(
                                    () => _inlineSubtaskAssignee =
                                        name == '__clear__' ? null : name,
                                  ),
                                  itemBuilder: (_) => [
                                    if (_inlineSubtaskAssignee != null)
                                      const PopupMenuItem(
                                        value: '__clear__',
                                        child: Text('Hapus Assignee'),
                                      ),
                                    for (final c in assigneeCandidates)
                                      PopupMenuItem(value: c, child: Text(c)),
                                  ],
                                  child: _InlineComposerActionChip(
                                    icon: Icons.person_add_alt_1_outlined,
                                    label: _inlineSubtaskAssignee ??
                                        'Add Assign',
                                    active: _inlineSubtaskAssignee != null,
                                    softFill: softFill,
                                    borderColor: borderColor,
                                    primaryInk: primaryInk,
                                    mutedInk: mutedInk,
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(0, 32),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () => setState(() {
                                    _showSubtaskComposer = false;
                                    _inlineShowSectionField = false;
                                    _inlineSubtaskAssignee = null;
                                  }),
                                  child: const Text(
                                    'Batal',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: primaryInk,
                                    foregroundColor: isDark
                                        ? AppPalette.synchroBlack
                                        : Colors.white,
                                    minimumSize: const Size(0, 32),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  onPressed: () => _submitInlineSubtask(
                                    task: task,
                                    sortOrder: subtasks.length,
                                  ),
                                  child: const Text(
                                    'Simpan',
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
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (canEdit)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => setState(() {
                    if (grouped.isNotEmpty && !_inlineShowSectionField) {
                      _sectionCtrl.text = grouped.keys.first;
                    }
                    _showSubtaskComposer = true;
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_rounded, size: 17, color: primaryInk),
                        const SizedBox(width: 6),
                        Text(
                          'New subtask',
                          style: TextStyle(
                            color: primaryInk,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _InlineComposerActionChip(
                      icon: Icons.subject_rounded,
                      label: 'Add Description',
                      active: _showSubtaskComposer && _inlineShowDescription,
                      softFill: cardBg,
                      borderColor: borderColor,
                      primaryInk: primaryInk,
                      mutedInk: mutedInk,
                      onTap: () => setState(() {
                        if (grouped.isNotEmpty) {
                          _sectionCtrl.text = grouped.keys.first;
                        }
                        _showSubtaskComposer = true;
                        _inlineShowDescription = true;
                      }),
                    ),
                    _InlineComposerActionChip(
                      icon: Icons.note_add_outlined,
                      label: 'Add Note',
                      active: _showSubtaskComposer && _inlineShowNote,
                      softFill: cardBg,
                      borderColor: borderColor,
                      primaryInk: primaryInk,
                      mutedInk: mutedInk,
                      onTap: () => setState(() {
                        if (grouped.isNotEmpty) {
                          _sectionCtrl.text = grouped.keys.first;
                        }
                        _showSubtaskComposer = true;
                        _inlineShowNote = true;
                      }),
                    ),
                    _InlineComposerActionChip(
                      icon: Icons.playlist_add_rounded,
                      label: 'Add Section',
                      active: _showSubtaskComposer && _inlineShowSectionField,
                      softFill: cardBg,
                      borderColor: borderColor,
                      primaryInk: primaryInk,
                      mutedInk: mutedInk,
                      onTap: () => setState(() {
                        _sectionCtrl.text = 'Section ${grouped.length + 1}';
                        _inlineShowSectionField = true;
                        _showSubtaskComposer = true;
                      }),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCommentsTab({
    required SynchroTaskModel task,
    required List<SynchroCommentModel> comments,
    required List<SynchroAttachmentModel> attachments,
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
    // Grouping O(C) dengan HashSet + HashMap (menggantikan O(C^2) nested scan).
    final commentIds = {for (final c in comments) c.id};
    final topLevel = <SynchroCommentModel>[];
    final repliesByParent = <String, List<SynchroCommentModel>>{};
    for (final c in comments) {
      final parentId = c.parentCommentId;
      if (parentId == null || !commentIds.contains(parentId)) {
        topLevel.add(c);
      } else {
        repliesByParent.putIfAbsent(parentId, () => []).add(c);
      }
    }
    final attachmentPathByName = <String, String?>{
      for (final a in attachments) a.fileName: a.filePath,
    };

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
                onTap: () {
                  showSynchroAttachmentPreviewPopup(
                    context: context,
                    fileName: c.attachmentName!,
                    fileSize: c.attachmentSize ?? '',
                    filePath: attachmentPathByName[c.attachmentName!],
                  );
                },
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
                            color: Theme.of(context).brightness ==
                                    Brightness.dark
                                ? AppPalette.synchroBlueFgDark
                                : AppPalette.synchroBlueFg,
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
                if (canEdit) ...[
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
          for (final reply in repliesByParent[c.id] ?? const <SynchroCommentModel>[])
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
                      synchroFileIcon(_pendingCommentAttachmentName!),
                      size: 14,
                      color: synchroFileAccentColor(
                        _pendingCommentAttachmentName!,
                        isDark: Theme.of(context).brightness == Brightness.dark,
                      ),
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
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppPalette.synchroBlueFgDark
                            : AppPalette.synchroBlueFg,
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
        if (canEdit)
          Row(
            children: [
              IconButton(
                tooltip: 'Lampirkan file ke komentar',
                onPressed: () => _pickCommentAttachment(task.workspaceId),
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
                        attachmentPath: _pendingCommentAttachmentPath,
                      );
                  if (!mounted) return;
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeFg = synchroFileAccentColor(fileName, isDark: isDark);
    final badgeBg = synchroFileAccentBg(fileName, isDark: isDark);
    final extLabel = synchroFileExtensionLabel(fileName);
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
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Text(
                  extLabel,
                  style: TextStyle(
                    color: badgeFg,
                    fontSize: 9.5,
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
                              color: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? AppPalette.synchroBlueFgDark
                                  : AppPalette.synchroBlueFg,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                              decorationColor: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? AppPalette.synchroBlueFgDark
                                  : AppPalette.synchroBlueFg,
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

class _InlineComposerActionChip extends StatelessWidget {
  const _InlineComposerActionChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.softFill,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color softFill;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: active ? primaryInk.withValues(alpha: 0.09) : softFill,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: active ? primaryInk : borderColor,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13.5,
            color: active ? primaryInk : mutedInk,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: active ? primaryInk : mutedInk,
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: content,
    );
  }
}
