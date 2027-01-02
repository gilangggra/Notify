import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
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

/// Membuka Detail Modal Synchro khusus Proyek (`SynchroProjectModel`) dengan persistensi penuh ke Drift.
Future<void> showSynchroProjectDetailModal({
  required BuildContext context,
  required SynchroProjectModel project,
  int initialTabIndex = 1,
}) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Tutup detail',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) => SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            MediaQuery.of(dialogContext).viewInsets.bottom + AppSpacing.md,
          ),
          child: _SynchroProjectDetailModal(
            project: project,
            initialTabIndex: initialTabIndex,
            onClose: () => Navigator.of(dialogContext).pop(),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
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
  );
}

enum _ProjectDetailTab { description, comment, setting }

class _SynchroProjectDetailModal extends ConsumerStatefulWidget {
  const _SynchroProjectDetailModal({
    required this.project,
    required this.initialTabIndex,
    required this.onClose,
  });

  final SynchroProjectModel project;
  final int initialTabIndex;
  final VoidCallback onClose;

  @override
  ConsumerState<_SynchroProjectDetailModal> createState() =>
      _SynchroProjectDetailModalState();
}

class _SynchroProjectDetailModalState
    extends ConsumerState<_SynchroProjectDetailModal> {
  final _commentController = MentionHighlightController(
    mentionColor: AppPalette.synchroBlueFg,
  );
  late final TextEditingController _descController;
  final FocusNode _commentFocus = FocusNode();

  late _ProjectDetailTab _tab;
  late SynchroTaskStatus _status;
  late SynchroPriority _priority;
  late DateTime _dueDate;
  late int _progress;
  late List<String> _assignees;
  late List<String> _tags;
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
    _tab = switch (widget.initialTabIndex) {
      0 => _ProjectDetailTab.description,
      2 => _ProjectDetailTab.setting,
      _ => _ProjectDetailTab.comment,
    };
    _status = widget.project.status;
    _priority = widget.project.priority;
    _dueDate = widget.project.dueDate;
    _progress = widget.project.progress;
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
          progress: _progress,
          tags: _tags,
          assignees: _assignees,
          dueDate: _dueDate,
        );
  }

  Future<void> _saveDescription() async {
    await ref.read(synchroRepositoryProvider).updateProject(
          id: widget.project.id,
          description: _descController.text,
          progress: _progress,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Perubahan disimpan')),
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
          title: const Text('Tambah Assignee'),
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
            targetTitle: widget.project.title,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canEdit = ref.watch(activeWorkspaceRoleProvider).canEdit;
    final isFav = ref
            .watch(synchroProjectsProvider)
            .value
            ?.where((p) => p.id == widget.project.id)
            .firstOrNull
            ?.isFavorite ??
        widget.project.isFavorite;
    final members =
        ref.watch(activeWorkspaceMembersProvider).value ?? const [];
    final currentUser = ref.watch(currentUserProvider);

    final commentsAsync =
        ref.watch(synchroTargetCommentsProvider(widget.project.id));
    final targetAttachments =
        ref.watch(synchroAttachmentsProvider(widget.project.id)).value ??
            const <SynchroAttachmentModel>[];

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

    return Container(
      constraints: const BoxConstraints(maxWidth: 460, maxHeight: 640),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.modal(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: cardBg,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Modal Title Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.project.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (canEdit) ...[
                    ProjectDetailHeaderIconButton(
                      tooltip: isFav ? 'Hapus dari favorit' : 'Favoritkan',
                      borderColor: borderColor,
                      onPressed: () {
                        ref.read(synchroRepositoryProvider).updateProject(
                              id: widget.project.id,
                              isFavorite: !isFav,
                            );
                      },
                      icon: isFav
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      iconColor: isFav ? AppPalette.iosYellow : mutedInk,
                    ),
                    const SizedBox(width: 6),
                  ],
                  ProjectDetailHeaderIconButton(
                    tooltip: 'Salin tautan',
                    borderColor: borderColor,
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await Clipboard.setData(
                        ClipboardData(
                          text: 'synchro://project/${widget.project.id}',
                        ),
                      );
                      if (!mounted) return;
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Tautan disalin')),
                      );
                    },
                    icon: Icons.link_rounded,
                    iconColor: mutedInk,
                  ),
                  const SizedBox(width: 6),
                  ProjectDetailHeaderIconButton(
                    tooltip: 'Tutup',
                    borderColor: borderColor,
                    onPressed: widget.onClose,
                    icon: Icons.close_rounded,
                    iconColor: mutedInk,
                  ),
                ],
              ),
            ),
            Divider(height: 1, thickness: 1, color: borderColor),

            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ProjectDetailMetadataRow(
                      icon: Icons.person_outline_rounded,
                      label: 'Assignee',
                      mutedInk: mutedInk,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (var i = 0; i < effectiveAssignees.length; i++)
                            ProjectDetailAssigneeChip(
                              name: effectiveAssignees[i],
                              index: i,
                              isDark: isDark,
                              onRemove: canEdit && _assignees.isNotEmpty
                                  ? () async {
                                      setState(() => _assignees.removeAt(i));
                                      await _persistMetadata();
                                    }
                                  : null,
                            ),
                          if (canEdit)
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => _addAssigneeDialog(
                                memberHandles.map((m) => m.name).toList(),
                              ),
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: borderColor),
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
                    const SizedBox(height: 9),
                    ProjectDetailMetadataRow(
                      icon: Icons.sell_outlined,
                      label: 'Tags',
                      mutedInk: mutedInk,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: canEdit ? _addTagDialog : null,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 34),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _tags.length <= 1
                                    ? Text(
                                        _tags.isEmpty ? 'General' : _tags.first,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: primaryInk,
                                          fontWeight: FontWeight.w500,
                                          fontSize: 12.5,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      )
                                    : Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          for (var i = 0; i < _tags.length; i++)
                                            ProjectDetailTagPill(
                                              label: _tags[i],
                                              bg: softFill,
                                              fg: primaryInk,
                                              onRemove: canEdit
                                                  ? () async {
                                                      setState(
                                                        () => _tags.removeAt(i),
                                                      );
                                                      await _persistMetadata();
                                                    }
                                                  : null,
                                            ),
                                        ],
                                      ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 17,
                                color: mutedInk,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    ProjectDetailMetadataRow(
                      icon: Icons.check_circle_outline_rounded,
                      label: 'Status',
                      mutedInk: mutedInk,
                      child: PopupMenuButton<SynchroTaskStatus>(
                        enabled: canEdit,
                        initialValue: _status,
                        onSelected: (next) async {
                          setState(() {
                            _status = next;
                            if (next == SynchroTaskStatus.done) _progress = 100;
                          });
                          await _persistMetadata();
                        },
                        itemBuilder: (_) => [
                          for (final s in SynchroTaskStatus.values)
                            PopupMenuItem<SynchroTaskStatus>(
                              value: s,
                              child: Text(s.label),
                            ),
                        ],
                        child: Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _status == SynchroTaskStatus.done
                                    ? Icons.check_circle_rounded
                                    : Icons.donut_large_rounded,
                                size: 15,
                                color: switch (_status) {
                                  SynchroTaskStatus.done => isDark
                                      ? AppPalette.synchroGreenFgDark
                                      : AppPalette.synchroGreenFg,
                                  SynchroTaskStatus.inProgress => primaryInk,
                                  SynchroTaskStatus.review => isDark
                                      ? AppPalette.synchroBlueFgDark
                                      : AppPalette.synchroBlueFg,
                                  SynchroTaskStatus.todo => mutedInk,
                                },
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  _status.label,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: primaryInk,
                                    fontWeight: FontWeight.w500,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    ProjectDetailMetadataRow(
                      icon: Icons.calendar_today_outlined,
                      label: 'Due date',
                      mutedInk: mutedInk,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: canEdit ? _pickDueDate : null,
                        child: Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: borderColor),
                          ),
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatSynchroDueDate(_dueDate),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: primaryInk,
                              fontWeight: FontWeight.w500,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    ProjectDetailMetadataRow(
                      icon: Icons.local_fire_department_outlined,
                      label: 'Priority',
                      mutedInk: mutedInk,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: canEdit
                              ? () async {
                                  final vals = SynchroPriority.values;
                                  final next = vals[
                                      (vals.indexOf(_priority) + 1) %
                                          vals.length];
                                  setState(() => _priority = next);
                                  await _persistMetadata();
                                }
                              : null,
                          child: SynchroPriorityPill(
                            priority: _priority,
                            compact: true,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Segmented Tabs: Description | Comment | Setting
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: softFill,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          ProjectDetailSegmentButton(
                            label: 'Description',
                            selected: _tab == _ProjectDetailTab.description,
                            cardBg: cardBg,
                            primaryInk: primaryInk,
                            mutedInk: mutedInk,
                            borderColor: borderColor,
                            onTap: () => setState(
                              () => _tab = _ProjectDetailTab.description,
                            ),
                          ),
                          ProjectDetailSegmentButton(
                            label: 'Comment',
                            selected: _tab == _ProjectDetailTab.comment,
                            cardBg: cardBg,
                            primaryInk: primaryInk,
                            mutedInk: mutedInk,
                            borderColor: borderColor,
                            onTap: () => setState(
                              () => _tab = _ProjectDetailTab.comment,
                            ),
                          ),
                          ProjectDetailSegmentButton(
                            label: 'Setting',
                            selected: _tab == _ProjectDetailTab.setting,
                            cardBg: cardBg,
                            primaryInk: primaryInk,
                            mutedInk: mutedInk,
                            borderColor: borderColor,
                            onTap: () => setState(
                              () => _tab = _ProjectDetailTab.setting,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: switch (_tab) {
                        _ProjectDetailTab.description =>
                          ProjectDescriptionEditorBody(
                            key: const ValueKey('desc'),
                            controller: _descController,
                            canEdit: canEdit,
                            progress: _progress,
                            onProgressChanged: (val) =>
                                setState(() => _progress = val),
                            onSaveDescription: _saveDescription,
                          ),
                        _ProjectDetailTab.comment => ProjectCommentsListBody(
                            key: const ValueKey('synchro_comments'),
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
                              final confirmed = await showSynchroConfirmDialog(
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
                        _ProjectDetailTab.setting => ProjectSettingTabBody(
                            key: const ValueKey('setting'),
                            isFav: isFav,
                            canEdit: canEdit,
                            isDark: isDark,
                            borderColor: borderColor,
                            onToggleFav: () {
                              ref.read(synchroRepositoryProvider).updateProject(
                                    id: widget.project.id,
                                    isFavorite: !isFav,
                                  );
                            },
                            onDeleteProject: () async {
                              final confirmed = await showSynchroConfirmDialog(
                                context: context,
                                title: 'Hapus Proyek?',
                                message:
                                    'Proyek "${widget.project.title}" akan dihapus secara permanen. Tugas di dalamnya tetap tersimpan.',
                              );
                              if (!confirmed) return;
                              await ref
                                  .read(synchroRepositoryProvider)
                                  .deleteProject(widget.project.id);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Proyek "${widget.project.title}" dihapus.',
                                    ),
                                  ),
                                );
                              }
                              if (mounted) widget.onClose();
                            },
                          ),
                      },
                    ),

                    if (_tab == _ProjectDetailTab.comment &&
                        mentionMatches.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: borderColor),
                          boxShadow: AppShadows.card(isDark),
                        ),
                        child: Column(
                          children: mentionMatches
                              .map(
                                (m) => ListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  leading: CircleAvatar(
                                    radius: 12,
                                    backgroundColor: primaryInk,
                                    child: Text(
                                      m.name.trim().isEmpty
                                          ? 'U'
                                          : m.name
                                              .trim()
                                              .substring(0, 1)
                                              .toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: isDark
                                            ? AppPalette.synchroBlack
                                            : Colors.white,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    m.name,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  trailing: Text(
                                    '@${m.handle}',
                                    style: theme.textTheme.labelSmall?.copyWith(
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

                    if (_tab == _ProjectDetailTab.comment && canEdit) ...[
                      if (_replyParentAuthor != null) ...[
                        const SizedBox(height: 8),
                        Container(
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
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: mutedInk,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => setState(() {
                                  _replyParentId = null;
                                  _replyParentAuthor = null;
                                }),
                                child: Icon(Icons.close,
                                    size: 14, color: mutedInk),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_pendingAttachmentName != null) ...[
                        const SizedBox(height: 8),
                        Container(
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
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.insert_drive_file_outlined,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '$_pendingAttachmentName ($_pendingAttachmentSize)',
                                  style: theme.textTheme.labelSmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 24,
                                  minHeight: 24,
                                ),
                                onPressed: () => setState(() {
                                  _pendingAttachmentName = null;
                                  _pendingAttachmentSize = null;
                                  _pendingAttachmentPath = null;
                                }),
                                icon: const Icon(Icons.close, size: 14),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: primaryInk,
                            child: Text(
                              (() {
                                final e = (currentUser?.email ?? '').trim();
                                return e.isEmpty
                                    ? 'G'
                                    : e.substring(0, 1).toUpperCase();
                              })(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? AppPalette.synchroBlack
                                    : Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _commentController,
                              focusNode: _commentFocus,
                              style: theme.textTheme.bodyMedium,
                              decoration: InputDecoration(
                                hintText: 'Add a comment... (ketik @mention)',
                                hintStyle: theme.textTheme.bodySmall?.copyWith(
                                  color: mutedInk,
                                ),
                                filled: true,
                                fillColor: cardBg,
                                isDense: true,
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                    color: borderColor,
                                    width: 1.2,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                    color: primaryInk,
                                    width: 1.5,
                                  ),
                                ),
                                suffixIcon: IconButton(
                                  tooltip: 'Lampirkan file',
                                  onPressed: _pickAttachment,
                                  icon: Icon(
                                    Icons.attach_file_rounded,
                                    size: 17,
                                    color: mutedInk,
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                              onSubmitted: (_) => _submitComment(),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            Divider(height: 1, thickness: 1, color: borderColor),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Text(
                          'Collaborators',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: mutedInk,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(width: 8),
                        SynchroAvatarStack(
                          names: effectiveAssignees,
                          size: 24,
                          maxVisible: 3,
                        ),
                        if (canEdit) ...[
                          const SizedBox(width: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _addAssigneeDialog(
                              memberHandles.map((m) => m.name).toList(),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.add_rounded,
                                size: 16,
                                color: mutedInk,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    onPressed: widget.onClose,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () async {
                      if (_tab == _ProjectDetailTab.comment &&
                          canEdit &&
                          (_commentController.text.trim().isNotEmpty ||
                              _pendingAttachmentName != null)) {
                        await _submitComment();
                      } else if (_tab == _ProjectDetailTab.description &&
                          canEdit) {
                        await _saveDescription();
                      } else {
                        widget.onClose();
                      }
                    },
                    child: Text(
                      _tab == _ProjectDetailTab.comment &&
                              canEdit &&
                              (_commentController.text.trim().isNotEmpty ||
                                  _pendingAttachmentName != null)
                          ? (_submitting ? 'Saving...' : 'Save')
                          : 'Save',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
