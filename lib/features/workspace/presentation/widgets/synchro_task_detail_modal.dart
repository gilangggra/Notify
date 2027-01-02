import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_task_detail_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_detail_shared_widgets.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_project_detail_parts.dart';

/// Kompatibilitas mundur: seluruh tampilan detail Tugas kini terpadu ke `SynchroTaskDetailScreen`
/// agar fitur Subtasks, AI Subtask, Pengulangan, Cover, & Activities konsisten di semua layar.
Future<void> showSynchroTaskDetailModal({
  required BuildContext context,
  required SynchroTaskModel task,
  int initialTabIndex = 0,
}) {
  return openSynchroTaskDetailScreen(
    context,
    task,
    initialTabIndex: initialTabIndex,
  );
}

/// Membuka Detail Proyek mobile-first:
/// - Mobile (`< 600dp`): bottom sheet penuh lebar layar dengan drag handle & adaptif keyboard.
/// - Tablet/Desktop (`>= 600dp`): dialog terpusat modern.
Future<void> showSynchroProjectDetailModal({
  required BuildContext context,
  required SynchroProjectModel project,
  int initialTabIndex = 0,
}) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Tutup detail',
    barrierColor: Colors.black.withValues(alpha: 0.48),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (dialogContext, _, _) {
      final media = MediaQuery.of(dialogContext);
      final isCompact = media.size.width < 600;
      final sheet = _SynchroProjectDetailSheet(
        project: project,
        initialTabIndex: initialTabIndex,
        isCompact: isCompact,
        onClose: () => Navigator.of(dialogContext).pop(),
      );

      if (isCompact) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(
              top: media.padding.top + 28,
              bottom: media.viewInsets.bottom,
            ),
            child: sheet,
          ),
        );
      }

      return SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              media.viewInsets.bottom + AppSpacing.md,
            ),
            child: sheet,
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final isCompact = MediaQuery.of(context).size.width < 600;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      if (isCompact) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.14),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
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
  );
}

enum _ProjectSheetTab { overview, comments }

class _SynchroProjectDetailSheet extends ConsumerStatefulWidget {
  const _SynchroProjectDetailSheet({
    required this.project,
    required this.initialTabIndex,
    required this.isCompact,
    required this.onClose,
  });

  final SynchroProjectModel project;
  final int initialTabIndex;
  final bool isCompact;
  final VoidCallback onClose;

  @override
  ConsumerState<_SynchroProjectDetailSheet> createState() =>
      _SynchroProjectDetailSheetState();
}

class _SynchroProjectDetailSheetState
    extends ConsumerState<_SynchroProjectDetailSheet> {
  final _commentController = MentionHighlightController(
    mentionColor: AppPalette.synchroBlueFg,
  );
  late final TextEditingController _descController;
  final FocusNode _commentFocus = FocusNode();

  late _ProjectSheetTab _tab;
  late String _title;
  late SynchroTaskStatus _status;
  late SynchroPriority _priority;
  late DateTime _dueDate;
  late List<String> _assignees;
  late List<String> _tags;
  bool _descDirty = false;
  String? _pendingAttachmentName;
  String? _pendingAttachmentSize;
  String? _pendingAttachmentPath;
  String? _replyParentId;
  String? _replyParentAuthor;
  String? _mentionQuery;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTabIndex == 1
        ? _ProjectSheetTab.comments
        : _ProjectSheetTab.overview;
    _title = widget.project.title;
    _status = widget.project.status;
    _priority = widget.project.priority;
    _dueDate = widget.project.dueDate;
    _assignees = [...widget.project.assignees];
    _tags = [...widget.project.tags];
    _descController = TextEditingController(text: widget.project.description);
    _commentController.addListener(_detectMentionTrigger);
  }

  @override
  void dispose() {
    _commentController.removeListener(_detectMentionTrigger);
    _commentController.dispose();
    _descController.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  void _detectMentionTrigger() {
    final text = _commentController.text;
    final cursor = _commentController.selection.baseOffset;
    if (cursor < 0 || cursor > text.length) {
      if (_mentionQuery != null) setState(() => _mentionQuery = null);
      return;
    }
    final prefix = text.substring(0, cursor);
    final match = RegExp(r'(?:^|\s)@([A-Za-z0-9_.-]*)$').firstMatch(prefix);
    final nextQuery = match?.group(1);
    if (nextQuery != _mentionQuery) {
      setState(() => _mentionQuery = nextQuery);
    }
  }

  void _insertMention(String handle) {
    final text = _commentController.text;
    final cursor = _commentController.selection.baseOffset.clamp(0, text.length);
    final prefix = text.substring(0, cursor);
    final suffix = text.substring(cursor);
    final updatedPrefix = prefix.replaceFirst(
      RegExp(r'@([A-Za-z0-9_.-]*)$'),
      '@$handle ',
    );
    _commentController.value = TextEditingValue(
      text: '$updatedPrefix$suffix',
      selection: TextSelection.collapsed(offset: updatedPrefix.length),
    );
    setState(() => _mentionQuery = null);
  }

  Future<void> _persistMetadata() async {
    await ref.read(synchroRepositoryProvider).updateProject(
          id: widget.project.id,
          status: _status,
          priority: _priority,
          tags: _tags,
          assignees: _assignees,
          dueDate: _dueDate,
        );
  }

  Future<void> _renameProject() async {
    final next = await showTextPromptDialog(
      context: context,
      title: 'Ubah Nama Proyek',
      labelText: 'Nama proyek',
      initialValue: _title,
      confirmLabel: 'Simpan',
    );
    if (next == null || next.trim().isEmpty || !mounted) return;
    final trimmed = next.trim();
    setState(() => _title = trimmed);
    await ref.read(synchroRepositoryProvider).updateProject(
          id: widget.project.id,
          title: trimmed,
        );
  }

  Future<void> _saveDescription() async {
    await ref.read(synchroRepositoryProvider).updateProject(
          id: widget.project.id,
          description: _descController.text,
        );
    if (!mounted) return;
    setState(() => _descDirty = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Deskripsi proyek disimpan')),
    );
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
      await _persistMetadata();
    }
  }

  Future<void> _pickAttachment() async {
    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      if (result == null || result.files.isEmpty || !mounted) return;
      final file = result.files.first;
      final sizeKb = (file.size / 1024).clamp(1, 999999);
      final sizeText = sizeKb >= 1024
          ? '${(sizeKb / 1024).toStringAsFixed(1)} MB'
          : '${sizeKb.round()} KB';
      final savedPath = await persistPickedAttachmentPath(
        file,
        workspaceId: widget.project.workspaceId,
      );
      if (!mounted) return;
      setState(() {
        _pendingAttachmentName = file.name;
        _pendingAttachmentSize = sizeText;
        _pendingAttachmentPath = savedPath;
      });
    } catch (_) {}
  }

  Future<void> _addTagDialog() async {
    final ctrl = TextEditingController();
    final newTag = await showDialog<String>(
      context: context,
      builder: (ctx) => SynchroDisposableScope(
        onDispose: ctrl.dispose,
        child: AlertDialog(
          backgroundColor: AppTheme.cardBackgroundOf(ctx),
          surfaceTintColor: Colors.transparent,
          shape: AppTheme.dialogShapeOf(ctx),
          title: const Text('Tambah Tag'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Misal: Mobile App'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              child: const Text('Tambah'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (newTag != null && newTag.isNotEmpty && !_tags.contains(newTag)) {
      setState(() => _tags.add(newTag));
      await _persistMetadata();
    }
  }

  Future<void> _addAssigneeDialog(List<String> candidates) async {
    final ctrl = TextEditingController();
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SynchroDisposableScope(
        onDispose: ctrl.dispose,
        child: AlertDialog(
          backgroundColor: AppTheme.cardBackgroundOf(ctx),
          surfaceTintColor: Colors.transparent,
          shape: AppTheme.dialogShapeOf(ctx),
          title: const Text('Tambah Anggota'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (candidates.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: candidates
                      .map(
                        (c) => ActionChip(
                          label: Text(c),
                          onPressed: () => Navigator.of(ctx).pop(c),
                        ),
                      )
                      .toList(),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                  hintText: 'Atau ketik nama...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              child: const Text('Tambah'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (picked != null && picked.isNotEmpty && !_assignees.contains(picked)) {
      setState(() => _assignees.add(picked));
      await _persistMetadata();
    }
  }

  Future<void> _submitComment() async {
    final raw = _commentController.text.trim();
    if ((raw.isEmpty && _pendingAttachmentName == null) || _submitting) return;
    setState(() => _submitting = true);
    try {
      final user = ref.read(currentUserProvider);
      final actorName = ref.read(synchroActorNameProvider);
      await ref.read(synchroRepositoryProvider).addComment(
            workspaceId: widget.project.workspaceId,
            targetType: 'project',
            targetId: widget.project.id,
            targetTitle: _title,
            parentCommentId: _replyParentId,
            authorName: actorName,
            authorEmail: user?.email ?? 'gilang@notify.app',
            content: raw,
            attachmentName: _pendingAttachmentName,
            attachmentSize: _pendingAttachmentSize,
            attachmentPath: _pendingAttachmentPath,
          );
      if (mounted) {
        _commentController.clear();
        setState(() {
          _mentionQuery = null;
          _pendingAttachmentName = null;
          _pendingAttachmentSize = null;
          _pendingAttachmentPath = null;
          _replyParentId = null;
          _replyParentAuthor = null;
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _confirmDeleteProject() async {
    final confirmed = await showSynchroConfirmDialog(
      context: context,
      title: 'Hapus Proyek?',
      message:
          'Proyek "$_title" akan dihapus secara permanen. Tugas di dalamnya tetap tersimpan.',
    );
    if (!confirmed) return;
    await ref.read(synchroRepositoryProvider).deleteProject(widget.project.id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Proyek "$_title" dihapus.')),
      );
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canEdit = ref.watch(activeWorkspaceRoleProvider).canEdit;
    final liveProject = ref
        .watch(synchroProjectsProvider)
        .value
        ?.where((p) => p.id == widget.project.id)
        .firstOrNull;
    final isFav = liveProject?.isFavorite ?? widget.project.isFavorite;
    final projectTasks = (ref.watch(synchroTasksProvider).value ??
            const <SynchroTaskModel>[])
        .where((t) => t.projectId == widget.project.id)
        .toList();
    final members =
        ref.watch(activeWorkspaceMembersProvider).value ?? const [];
    final currentUser = ref.watch(currentUserProvider);

    final commentsAsync =
        ref.watch(synchroTargetCommentsProvider(widget.project.id));
    final commentsCount = commentsAsync.value?.length ?? 0;
    final targetAttachments =
        ref.watch(synchroAttachmentsProvider(widget.project.id)).value ??
            const <SynchroAttachmentModel>[];

    final sheetBg = isDark ? AppPalette.synchroBgDark : Colors.white;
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

    final statusStyle = synchroStatusStyle(_status, isDark);
    final priorityStyle = synchroPriorityStyle(_priority, isDark);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(_dueDate.year, _dueDate.month, _dueDate.day);
    final isOverdue = _status != SynchroTaskStatus.done && dueDay.isBefore(today);

    final memberHandles = <({String name, String handle})>[
      if (currentUser != null)
        (
          name: currentUser.displayName ?? currentUser.email.split('@').first,
          handle: currentUser.email.split('@').first.toLowerCase(),
        ),
      for (final m in members)
        (
          name: m.email.split('@').first,
          handle: m.email.split('@').first.toLowerCase(),
        ),
      if (members.isEmpty && currentUser == null) ...[
        (name: 'Kiara Laras', handle: 'kiaralaras'),
        (name: 'Joe Tesla', handle: 'joetesla'),
      ],
    ];

    final mentionMatches = _mentionQuery == null
        ? const <({String name, String handle})>[]
        : memberHandles
            .where((m) =>
                m.handle.contains(_mentionQuery!.toLowerCase()) ||
                m.name.toLowerCase().contains(_mentionQuery!.toLowerCase()))
            .take(3)
            .toList();

    final effectiveAssignees =
        _assignees.isNotEmpty ? _assignees : [memberHandles.first.name];

    final borderRadius = widget.isCompact
        ? const BorderRadius.vertical(top: Radius.circular(24))
        : BorderRadius.circular(AppRadius.lg);

    return Container(
      width: widget.isCompact ? double.infinity : null,
      constraints: widget.isCompact
          ? BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.92,
            )
          : const BoxConstraints(maxWidth: 520, maxHeight: 680),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: borderRadius,
        border: widget.isCompact
            ? Border(top: BorderSide(color: borderColor, width: 1))
            : Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.modal(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: sheetBg,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle pada tampilan mobile
              if (widget.isCompact)
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: borderColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),

              // Header Bar (target sentuh >= 40dp, ramah jempol)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  widget.isCompact ? 6 : 14,
                  8,
                  10,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppPalette.synchroBlueBgDark
                            : AppPalette.synchroBlueBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.folder_rounded,
                        size: 18,
                        color: isDark
                            ? AppPalette.synchroBlueFgDark
                            : AppPalette.synchroBlueFg,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: canEdit ? _renameProject : null,
                        child: Text(
                          _title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                    if (canEdit)
                      IconButton(
                        tooltip: isFav ? 'Hapus dari favorit' : 'Favoritkan',
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          ref.read(synchroRepositoryProvider).updateProject(
                                id: widget.project.id,
                                isFavorite: !isFav,
                              );
                        },
                        icon: Icon(
                          isFav
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          size: 21,
                          color: isFav ? AppPalette.iosYellow : mutedInk,
                        ),
                      ),
                    PopupMenuButton<String>(
                      tooltip: 'Menu Proyek',
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 20,
                        color: mutedInk,
                      ),
                      onSelected: (value) async {
                        if (value == 'copy') {
                          final messenger = ScaffoldMessenger.of(context);
                          await Clipboard.setData(
                            ClipboardData(
                              text: 'synchro://project/${widget.project.id}',
                            ),
                          );
                          if (!mounted) return;
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Tautan proyek disalin'),
                            ),
                          );
                        } else if (value == 'rename' && canEdit) {
                          await _renameProject();
                        } else if (value == 'fav' && canEdit) {
                          await ref
                              .read(synchroRepositoryProvider)
                              .updateProject(
                                id: widget.project.id,
                                isFavorite: !isFav,
                              );
                        } else if (value == 'delete' && canEdit) {
                          await _confirmDeleteProject();
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'copy',
                          child: Row(
                            children: [
                              Icon(Icons.link_rounded, size: 18),
                              SizedBox(width: 8),
                              Text('Salin Tautan'),
                            ],
                          ),
                        ),
                        if (canEdit) ...[
                          const PopupMenuItem(
                            value: 'rename',
                            child: Row(
                              children: [
                                Icon(Icons.edit_outlined, size: 18),
                                SizedBox(width: 8),
                                Text('Ubah Nama Proyek'),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'fav',
                            child: Row(
                              children: [
                                Icon(
                                  isFav
                                      ? Icons.star_border_rounded
                                      : Icons.star_rounded,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  isFav
                                      ? 'Lepas dari Favorit'
                                      : 'Pin ke Favorit',
                                ),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(),
                          PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: isDark
                                      ? AppPalette.synchroRedFgDark
                                      : AppPalette.synchroRedFg,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Hapus Proyek',
                                  style: TextStyle(
                                    color: isDark
                                        ? AppPalette.synchroRedFgDark
                                        : AppPalette.synchroRedFg,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: widget.onClose,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 21,
                        color: mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, thickness: 1, color: borderColor),

              // Scrollable Main Body
              Flexible(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Baris Quick Pills (Status • Tenggat • Prioritas)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            PopupMenuButton<SynchroTaskStatus>(
                              enabled: canEdit,
                              tooltip: 'Ubah Status',
                              initialValue: _status,
                              onSelected: (next) async {
                                setState(() => _status = next);
                                await _persistMetadata();
                              },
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
                              child: ProjectQuickMetaPill(
                                icon: statusStyle.icon,
                                label: _status.label,
                                bg: statusStyle.bg,
                                fg: statusStyle.fg,
                                borderColor:
                                    statusStyle.fg.withValues(alpha: 0.22),
                                showChevron: canEdit,
                              ),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: canEdit ? _pickDueDate : null,
                              child: ProjectQuickMetaPill(
                                icon: Icons.calendar_today_outlined,
                                label: formatSynchroDueDate(_dueDate),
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
                            PopupMenuButton<SynchroPriority>(
                              enabled: canEdit,
                              tooltip: 'Ubah Prioritas',
                              initialValue: _priority,
                              onSelected: (next) async {
                                setState(() => _priority = next);
                                await _persistMetadata();
                              },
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
                              child: ProjectQuickMetaPill(
                                icon: Icons.outlined_flag_rounded,
                                label: _priority.label,
                                bg: priorityStyle.bg,
                                fg: priorityStyle.fg,
                                borderColor:
                                    priorityStyle.fg.withValues(alpha: 0.24),
                                showChevron: canEdit,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 2. Kartu Grouped Tim & Tag (baris 44dp+ ramah jempol)
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: borderColor),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            // Row Tim / Assignee
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                10,
                                12,
                                10,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.people_outline_rounded,
                                    size: 16,
                                    color: mutedInk,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Tim',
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
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        for (var i = 0;
                                            i < effectiveAssignees.length;
                                            i++)
                                          ProjectDetailAssigneeChip(
                                            name: effectiveAssignees[i],
                                            index: i,
                                            isDark: isDark,
                                            onRemove: canEdit &&
                                                    _assignees.length > 1
                                                ? () async {
                                                    setState(
                                                      () => _assignees
                                                          .removeAt(i),
                                                    );
                                                    await _persistMetadata();
                                                  }
                                                : null,
                                          ),
                                        if (canEdit)
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(7),
                                            onTap: () => _addAssigneeDialog(
                                              memberHandles
                                                  .map((m) => m.name)
                                                  .toList(),
                                            ),
                                            child: Container(
                                              width: 28,
                                              height: 28,
                                              decoration: BoxDecoration(
                                                color: softFill,
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                                border: Border.all(
                                                  color: borderColor,
                                                ),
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
                            Divider(
                              height: 1,
                              thickness: 1,
                              color: borderColor,
                            ),
                            // Row Tags
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                10,
                                12,
                                10,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.label_outline_rounded,
                                    size: 16,
                                    color: mutedInk,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Tags',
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
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        if (_tags.isEmpty)
                                          ProjectDetailTagPill(
                                            label: 'General',
                                            bg: softFill,
                                            fg: mutedInk,
                                            borderColor: borderColor,
                                          )
                                        else
                                          for (var i = 0; i < _tags.length; i++)
                                            ProjectDetailTagPill(
                                              label: _tags[i],
                                              bg: softFill,
                                              fg: primaryInk,
                                              borderColor: borderColor,
                                              onRemove: canEdit
                                                  ? () async {
                                                      setState(
                                                        () => _tags.removeAt(i),
                                                      );
                                                      await _persistMetadata();
                                                    }
                                                  : null,
                                            ),
                                        if (canEdit)
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(7),
                                            onTap: _addTagDialog,
                                            child: Container(
                                              width: 28,
                                              height: 28,
                                              decoration: BoxDecoration(
                                                color: softFill,
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                                border: Border.all(
                                                  color: borderColor,
                                                ),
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
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 3. Segmented Control Full-Width: Ringkasan | Komentar
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: softFill,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          children: [
                            ProjectDetailSegmentButton(
                              label: 'Ringkasan',
                              selected: _tab == _ProjectSheetTab.overview,
                              cardBg: cardBg,
                              primaryInk: primaryInk,
                              mutedInk: mutedInk,
                              onTap: () => setState(
                                () => _tab = _ProjectSheetTab.overview,
                              ),
                            ),
                            ProjectDetailSegmentButton(
                              label: 'Komentar',
                              count: commentsCount,
                              selected: _tab == _ProjectSheetTab.comments,
                              cardBg: cardBg,
                              primaryInk: primaryInk,
                              mutedInk: mutedInk,
                              onTap: () => setState(
                                () => _tab = _ProjectSheetTab.comments,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 4. Tab Content
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: _tab == _ProjectSheetTab.overview
                            ? ProjectOverviewTabBody(
                                key: const ValueKey('project_overview'),
                                controller: _descController,
                                canEdit: canEdit,
                                isDark: isDark,
                                status: _status,
                                projectTasks: projectTasks,
                                cardBg: cardBg,
                                softFill: softFill,
                                borderColor: borderColor,
                                primaryInk: primaryInk,
                                mutedInk: mutedInk,
                                descDirty: _descDirty,
                                onDescriptionChanged: (_) {
                                  if (!_descDirty) {
                                    setState(() => _descDirty = true);
                                  }
                                },
                                onSaveDescription: _saveDescription,
                                onTapTask: (task) {
                                  widget.onClose();
                                  openSynchroTaskDetailScreen(context, task);
                                },
                              )
                            : ProjectCommentsListBody(
                                key: const ValueKey('project_comments'),
                                commentsAsync: commentsAsync,
                                attachments: targetAttachments,
                                canEdit: canEdit,
                                isDark: isDark,
                                cardBg: cardBg,
                                softFill: softFill,
                                borderColor: borderColor,
                                primaryInk: primaryInk,
                                mutedInk: mutedInk,
                                onReply: (parentId, authorName, handle) {
                                  setState(() {
                                    _replyParentId = parentId;
                                    _replyParentAuthor = authorName;
                                  });
                                  if (_commentController.text.trim().isEmpty) {
                                    _commentController.text = '@$handle ';
                                    _commentController.selection =
                                        TextSelection.collapsed(
                                      offset: _commentController.text.length,
                                    );
                                  }
                                  _commentFocus.requestFocus();
                                },
                                onLike: (comment) => ref
                                    .read(synchroRepositoryProvider)
                                    .toggleCommentLike(comment),
                                onDelete: (id) async {
                                  final confirmed =
                                      await showSynchroConfirmDialog(
                                    context: context,
                                    title: 'Hapus Komentar?',
                                    message:
                                        'Komentar ini akan dihapus dari diskusi.',
                                  );
                                  if (!confirmed) return;
                                  await ref
                                      .read(synchroRepositoryProvider)
                                      .deleteComment(id);
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),

              // 5. Sticky Bottom Comment Composer (hanya saat tab Komentar & bisa edit)
              if (_tab == _ProjectSheetTab.comments && canEdit) ...[
                Divider(height: 1, thickness: 1, color: borderColor),
                Container(
                  color: sheetBg,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (mentionMatches.isNotEmpty) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            children: mentionMatches
                                .map(
                                  (m) => ListTile(
                                    dense: true,
                                    visualDensity: VisualDensity.compact,
                                    title: Text(
                                      m.name,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    trailing: Text(
                                      '@${m.handle}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                        color: isDark
                                            ? AppPalette.synchroBlueFgDark
                                            : AppPalette.synchroBlueFg,
                                      ),
                                    ),
                                    onTap: () => _insertMention(m.handle),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ],
                      if (_replyParentAuthor != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: softFill,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.reply_rounded,
                                  size: 14, color: mutedInk),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Membalas $_replyParentAuthor',
                                  style: TextStyle(
                                    color: mutedInk,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => setState(() {
                                  _replyParentId = null;
                                  _replyParentAuthor = null;
                                }),
                                child: Icon(
                                  Icons.close,
                                  size: 15,
                                  color: mutedInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (_pendingAttachmentName != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: softFill,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.insert_drive_file_outlined,
                                size: 15,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '$_pendingAttachmentName ($_pendingAttachmentSize)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: primaryInk,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => setState(() {
                                  _pendingAttachmentName = null;
                                  _pendingAttachmentSize = null;
                                  _pendingAttachmentPath = null;
                                }),
                                child: Icon(
                                  Icons.close,
                                  size: 15,
                                  color: mutedInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Lampirkan file',
                            onPressed: _pickAttachment,
                            icon: Icon(
                              Icons.attach_file_rounded,
                              size: 20,
                              color: mutedInk,
                            ),
                            style: IconButton.styleFrom(
                              minimumSize: const Size(40, 40),
                              padding: EdgeInsets.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: TextField(
                              controller: _commentController,
                              focusNode: _commentFocus,
                              style: theme.textTheme.bodyMedium,
                              decoration: InputDecoration(
                                hintText: 'Add a comment... (ketik @mention)',
                                hintStyle: TextStyle(
                                  color: mutedInk,
                                  fontSize: 13,
                                ),
                                filled: true,
                                fillColor: softFill,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 11,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(11),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                              onSubmitted: (_) => _submitComment(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppPalette.ctaBg(isDark),
                              foregroundColor: AppPalette.ctaFg(isDark),
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: _submitting ? null : _submitComment,
                            child: Text(_submitting ? '...' : 'Kirim'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
