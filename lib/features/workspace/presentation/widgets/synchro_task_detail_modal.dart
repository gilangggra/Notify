import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/editor/data/editor_repository.dart';
import 'package:notify/features/editor/domain/editor_models.dart';
import 'package:notify/features/editor/presentation/controllers/editor_controller.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/global_search_sheet.dart';

/// Membuka Detail Modal Synchro untuk Tugas (`SynchroTaskModel`) dengan persistensi penuh ke Drift.
Future<void> showSynchroTaskDetailModal({
  required BuildContext context,
  required SynchroTaskModel task,
  int initialTabIndex = 1,
}) async {
  await _openSynchroDetailDialog(
    context: context,
    target: _SynchroModalTarget.task(task),
    initialTabIndex: initialTabIndex,
  );
}

/// Membuka Detail Modal Synchro untuk Proyek (`SynchroProjectModel`) dengan persistensi penuh ke Drift.
Future<void> showSynchroProjectDetailModal({
  required BuildContext context,
  required SynchroProjectModel project,
  int initialTabIndex = 1,
}) async {
  await _openSynchroDetailDialog(
    context: context,
    target: _SynchroModalTarget.project(project),
    initialTabIndex: initialTabIndex,
  );
}

/// Membuka Detail Modal Synchro untuk Halaman catatan (`PageNode`).
Future<void> showSynchroPageDetailModal({
  required BuildContext context,
  required PageNode page,
  required VoidCallback onOpenInEditor,
  int initialTabIndex = 1,
}) async {
  await _openSynchroDetailDialog(
    context: context,
    target: _SynchroModalTarget.page(page, onOpenInEditor),
    initialTabIndex: initialTabIndex,
  );
}

Future<void> _openSynchroDetailDialog({
  required BuildContext context,
  required _SynchroModalTarget target,
  required int initialTabIndex,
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
          child: _SynchroDetailModal(
            target: target,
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

enum _TargetKind { task, project, page }

class _SynchroModalTarget {
  const _SynchroModalTarget._({
    required this.kind,
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.description,
    required this.status,
    required this.priority,
    required this.progress,
    required this.tags,
    required this.assignees,
    required this.dueDate,
    this.timeSlot,
    this.isFavorite = false,
    this.page,
    this.onOpenInEditor,
  });

  factory _SynchroModalTarget.task(SynchroTaskModel t) => _SynchroModalTarget._(
        kind: _TargetKind.task,
        id: t.id,
        workspaceId: t.workspaceId,
        title: t.title,
        description: t.description,
        status: t.status,
        priority: t.priority,
        progress: t.progress,
        tags: t.tags,
        assignees: t.assignees,
        dueDate: t.dueDate,
        timeSlot: t.timeSlot,
      );

  factory _SynchroModalTarget.project(SynchroProjectModel p) =>
      _SynchroModalTarget._(
        kind: _TargetKind.project,
        id: p.id,
        workspaceId: p.workspaceId,
        title: p.title,
        description: p.description,
        status: p.status,
        priority: p.priority,
        progress: p.progress,
        tags: p.tags,
        assignees: p.assignees,
        dueDate: p.dueDate,
        isFavorite: p.isFavorite,
      );

  factory _SynchroModalTarget.page(PageNode p, VoidCallback onOpen) =>
      _SynchroModalTarget._(
        kind: _TargetKind.page,
        id: p.id,
        workspaceId: p.workspaceId,
        title: p.title,
        description: extractPlainTextFromContentJson(p.contentJson).trim(),
        status: SynchroTaskStatus.inProgress,
        priority: SynchroPriority.medium,
        progress: 50,
        tags: const ['Page'],
        assignees: const [],
        dueDate: p.updatedAt,
        page: p,
        onOpenInEditor: onOpen,
      );

  final _TargetKind kind;
  final String id;
  final String workspaceId;
  final String title;
  final String description;
  final SynchroTaskStatus status;
  final SynchroPriority priority;
  final int progress;
  final List<String> tags;
  final List<String> assignees;
  final DateTime dueDate;
  final String? timeSlot;
  final bool isFavorite;
  final PageNode? page;
  final VoidCallback? onOpenInEditor;
}

enum _DetailTab { description, comment, setting }

class _SynchroDetailModal extends ConsumerStatefulWidget {
  const _SynchroDetailModal({
    required this.target,
    required this.initialTabIndex,
    required this.onClose,
  });

  final _SynchroModalTarget target;
  final int initialTabIndex;
  final VoidCallback onClose;

  @override
  ConsumerState<_SynchroDetailModal> createState() =>
      _SynchroDetailModalState();
}

class _SynchroDetailModalState extends ConsumerState<_SynchroDetailModal> {
  final TextEditingController _commentController = TextEditingController();
  late final TextEditingController _descController;
  final FocusNode _commentFocus = FocusNode();

  late _DetailTab _tab;
  late SynchroTaskStatus _status;
  late SynchroPriority _priority;
  late DateTime _dueDate;
  late int _progress;
  late List<String> _assignees;
  late List<String> _tags;
  String? _timeSlot;
  String? _pendingAttachmentName;
  String? _pendingAttachmentSize;
  String? _mentionQuery;
  bool _submitting = false;

  static const _timeSlots = [
    null,
    '09:00 AM',
    '10:00 AM',
    '11:00 AM',
    '01:00 PM',
    '02:00 PM',
    '03:00 PM',
  ];

  @override
  void initState() {
    super.initState();
    _tab = switch (widget.initialTabIndex) {
      0 => _DetailTab.description,
      2 => _DetailTab.setting,
      _ => _DetailTab.comment,
    };
    _status = widget.target.status;
    _priority = widget.target.priority;
    _dueDate = widget.target.dueDate;
    _progress = widget.target.progress;
    _assignees = [...widget.target.assignees];
    _tags = [...widget.target.tags];
    _timeSlot = widget.target.timeSlot;
    _descController = TextEditingController(text: widget.target.description);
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
    final repo = ref.read(synchroRepositoryProvider);
    final actor = ref.read(synchroActorNameProvider);
    if (widget.target.kind == _TargetKind.task) {
      await repo.updateTask(
        id: widget.target.id,
        status: _status,
        priority: _priority,
        progress: _progress,
        tags: _tags,
        assignees: _assignees,
        dueDate: _dueDate,
        timeSlot: _timeSlot,
        clearTimeSlot: _timeSlot == null,
        workspaceId: widget.target.workspaceId,
        actorName: actor,
        taskTitleForLog: widget.target.title,
      );
    } else if (widget.target.kind == _TargetKind.project) {
      await repo.updateProject(
        id: widget.target.id,
        status: _status,
        priority: _priority,
        progress: _progress,
        tags: _tags,
        assignees: _assignees,
        dueDate: _dueDate,
      );
    }
  }

  Future<void> _saveDescription() async {
    final repo = ref.read(synchroRepositoryProvider);
    if (widget.target.kind == _TargetKind.task) {
      await repo.updateTask(
        id: widget.target.id,
        description: _descController.text,
        progress: _progress,
      );
    } else if (widget.target.kind == _TargetKind.project) {
      await repo.updateProject(
        id: widget.target.id,
        description: _descController.text,
        progress: _progress,
      );
    }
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
      final result = await FilePicker.platform.pickFiles(withData: false);
      if (result == null || result.files.isEmpty || !mounted) return;
      final file = result.files.first;
      final sizeKb = (file.size / 1024).clamp(1, 999999);
      final sizeText = sizeKb >= 1024
          ? '${(sizeKb / 1024).toStringAsFixed(1)} MB'
          : '${sizeKb.round()} KB';
      setState(() {
        _pendingAttachmentName = file.name;
        _pendingAttachmentSize = sizeText;
      });
    } catch (_) {}
  }

  Future<void> _addTagDialog() async {
    final ctrl = TextEditingController();
    final newTag = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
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
    );
    if (newTag != null && newTag.isNotEmpty && !_tags.contains(newTag)) {
      setState(() => _tags.add(newTag));
      await _persistMetadata();
    }
  }

  Future<void> _addAssigneeDialog(List<String> candidates) async {
    final ctrl = TextEditingController();
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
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
              decoration: const InputDecoration(hintText: 'Atau ketik nama...'),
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
    );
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
      if (widget.target.kind == _TargetKind.page) {
        await ref.read(editorControllerProvider.notifier).addComment(
              pageId: widget.target.id,
              content: raw,
            );
      } else {
        final user = ref.read(currentUserProvider);
        final actorName = ref.read(synchroActorNameProvider);
        await ref.read(synchroRepositoryProvider).addComment(
              workspaceId: widget.target.workspaceId,
              targetType:
                  widget.target.kind == _TargetKind.project ? 'project' : 'task',
              targetId: widget.target.id,
              targetTitle: widget.target.title,
              authorName: actorName,
              authorEmail: user?.email ?? 'gilang@notify.app',
              content: raw,
              attachmentName: _pendingAttachmentName,
              attachmentSize: _pendingAttachmentSize,
            );
      }
      if (mounted) {
        _commentController.clear();
        setState(() {
          _mentionQuery = null;
          _pendingAttachmentName = null;
          _pendingAttachmentSize = null;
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
    final favoriteIds = ref.watch(favoritePageIdsProvider);
    final isFav = widget.target.kind == _TargetKind.page
        ? favoriteIds.contains(widget.target.id)
        : (ref
                .watch(synchroProjectsProvider)
                .value
                ?.where((p) => p.id == widget.target.id)
                .firstOrNull
                ?.isFavorite ??
            widget.target.isFavorite);
    final members =
        ref.watch(activeWorkspaceMembersProvider).value ?? const [];
    final currentUser = ref.watch(currentUserProvider);

    final synchroCommentsAsync = widget.target.kind != _TargetKind.page
        ? ref.watch(synchroTargetCommentsProvider(widget.target.id))
        : null;
    final pageCommentsAsync = widget.target.kind == _TargetKind.page
        ? ref.watch(pageCommentsProvider(widget.target.id))
        : null;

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

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 640),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: borderColor, width: 1),
          boxShadow: AppShadows.modal(isDark),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Modal Title Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 10),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: softFill,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: borderColor),
                    ),
                    child: Icon(
                      switch (widget.target.kind) {
                        _TargetKind.task => Icons.check_box_outlined,
                        _TargetKind.project => Icons.folder_outlined,
                        _TargetKind.page => Icons.description_outlined,
                      },
                      size: 16,
                      color: primaryInk,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.target.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 15.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (widget.target.kind != _TargetKind.task)
                    IconButton(
                      tooltip: isFav ? 'Hapus dari favorit' : 'Favoritkan',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        if (widget.target.kind == _TargetKind.page) {
                          ref
                              .read(favoritePageIdsProvider.notifier)
                              .toggle(widget.target.id);
                        } else {
                          ref.read(synchroRepositoryProvider).updateProject(
                                id: widget.target.id,
                                isFavorite: !isFav,
                              );
                        }
                      },
                      icon: Icon(
                        isFav ? Icons.star_rounded : Icons.star_border_rounded,
                        size: 20,
                        color: isFav ? AppPalette.iosYellow : mutedInk,
                      ),
                    ),
                  if (widget.target.onOpenInEditor != null)
                    IconButton(
                      tooltip: 'Buka editor penuh',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        widget.onClose();
                        widget.target.onOpenInEditor!();
                      },
                      icon: Icon(
                        Icons.open_in_full_rounded,
                        size: 18,
                        color: mutedInk,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Tutup',
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onClose,
                    icon: Icon(Icons.close_rounded, size: 20, color: mutedInk),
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
                    _MetadataRow(
                      icon: Icons.people_outline_rounded,
                      label: 'Assignee',
                      mutedInk: mutedInk,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (var i = 0; i < effectiveAssignees.length; i++)
                            _AssigneeChip(
                              name: effectiveAssignees[i],
                              index: i,
                              isDark: isDark,
                              onRemove: canEdit && _assignees.isNotEmpty
                                  ? () async {
                                      setState(
                                        () => _assignees.removeAt(i),
                                      );
                                      await _persistMetadata();
                                    }
                                  : null,
                            ),
                          if (canEdit && widget.target.kind != _TargetKind.page)
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => _addAssigneeDialog(
                                memberHandles.map((m) => m.name).toList(),
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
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
                    const SizedBox(height: 8),
                    _MetadataRow(
                      icon: Icons.sell_outlined,
                      label: 'Tags',
                      mutedInk: mutedInk,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (var i = 0; i < _tags.length; i++)
                            _TagPill(
                              label: _tags[i],
                              bg: softFill,
                              fg: primaryInk,
                              onRemove: canEdit && _tags.length > 1
                                  ? () async {
                                      setState(() => _tags.removeAt(i));
                                      await _persistMetadata();
                                    }
                                  : null,
                            ),
                          if (canEdit && widget.target.kind != _TargetKind.page)
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: _addTagDialog,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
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
                    const SizedBox(height: 8),
                    _MetadataRow(
                      icon: Icons.donut_large_rounded,
                      label: 'Status',
                      mutedInk: mutedInk,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: canEdit
                            ? () async {
                                final vals = SynchroTaskStatus.values;
                                final next =
                                    vals[(vals.indexOf(_status) + 1) % vals.length];
                                setState(() {
                                  _status = next;
                                  if (next == SynchroTaskStatus.done) {
                                    _progress = 100;
                                  }
                                });
                                await _persistMetadata();
                              }
                            : null,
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
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: switch (_status) {
                                    SynchroTaskStatus.done =>
                                      AppPalette.synchroGreenFg,
                                    SynchroTaskStatus.inProgress =>
                                      AppPalette.synchroOrange,
                                    SynchroTaskStatus.review =>
                                      AppPalette.synchroBlueFg,
                                    SynchroTaskStatus.todo => mutedInk,
                                  },
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _status.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _MetadataRow(
                      icon: Icons.calendar_today_outlined,
                      label: 'Due date',
                      mutedInk: mutedInk,
                      child: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: canEdit ? _pickDueDate : null,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                formatShortIndonesianDate(_dueDate),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          if (widget.target.kind == _TargetKind.task && canEdit)
                            DropdownButton<String?>(
                              value: _timeSlot,
                              isDense: true,
                              underline: const SizedBox.shrink(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppPalette.synchroBlueFg,
                                fontWeight: FontWeight.w600,
                              ),
                              items: _timeSlots
                                  .map(
                                    (s) => DropdownMenuItem<String?>(
                                      value: s,
                                      child: Text(s ?? '+ Jam'),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) async {
                                setState(() => _timeSlot = v);
                                await _persistMetadata();
                              },
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _MetadataRow(
                      icon: Icons.flag_outlined,
                      label: 'Priority',
                      mutedInk: mutedInk,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: canEdit
                            ? () async {
                                final vals = SynchroPriority.values;
                                final next =
                                    vals[(vals.indexOf(_priority) + 1) %
                                        vals.length];
                                setState(() => _priority = next);
                                await _persistMetadata();
                              }
                            : null,
                        child: _PriorityPill(
                          priority: _priority.label,
                          isDark: isDark,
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
                          _ModalSegmentButton(
                            label: 'Description',
                            selected: _tab == _DetailTab.description,
                            cardBg: cardBg,
                            primaryInk: primaryInk,
                            mutedInk: mutedInk,
                            borderColor: borderColor,
                            onTap: () =>
                                setState(() => _tab = _DetailTab.description),
                          ),
                          _ModalSegmentButton(
                            label: 'Comment',
                            selected: _tab == _DetailTab.comment,
                            cardBg: cardBg,
                            primaryInk: primaryInk,
                            mutedInk: mutedInk,
                            borderColor: borderColor,
                            onTap: () =>
                                setState(() => _tab = _DetailTab.comment),
                          ),
                          _ModalSegmentButton(
                            label: 'Setting',
                            selected: _tab == _DetailTab.setting,
                            cardBg: cardBg,
                            primaryInk: primaryInk,
                            mutedInk: mutedInk,
                            borderColor: borderColor,
                            onTap: () =>
                                setState(() => _tab = _DetailTab.setting),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Tab Body
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: switch (_tab) {
                        _DetailTab.description => _DescriptionEditorBody(
                            key: const ValueKey('desc'),
                            kind: widget.target.kind,
                            controller: _descController,
                            canEdit: canEdit,
                            progress: _progress,
                            softFill: softFill,
                            borderColor: borderColor,
                            mutedInk: mutedInk,
                            onProgressChanged: (val) =>
                                setState(() => _progress = val),
                            onSaveDescription: _saveDescription,
                            onOpenInEditor: widget.target.onOpenInEditor == null
                                ? null
                                : () {
                                    widget.onClose();
                                    widget.target.onOpenInEditor!();
                                  },
                          ),
                        _DetailTab.comment => widget.target.kind ==
                                _TargetKind.page
                            ? _PageCommentsListBody(
                                key: const ValueKey('page_comments'),
                                commentsAsync: pageCommentsAsync!,
                                canEdit: canEdit,
                                isDark: isDark,
                                softFill: softFill,
                                borderColor: borderColor,
                                primaryInk: primaryInk,
                                mutedInk: mutedInk,
                                onReply: (handle) {
                                  _commentController.text = '@$handle ';
                                  _commentController.selection =
                                      TextSelection.collapsed(
                                    offset: _commentController.text.length,
                                  );
                                  _commentFocus.requestFocus();
                                },
                                onDelete: (id) => ref
                                    .read(editorControllerProvider.notifier)
                                    .deleteComment(id),
                              )
                            : _SynchroCommentsListBody(
                                key: const ValueKey('synchro_comments'),
                                commentsAsync: synchroCommentsAsync!,
                                canEdit: canEdit,
                                isDark: isDark,
                                cardBg: cardBg,
                                softFill: softFill,
                                borderColor: borderColor,
                                primaryInk: primaryInk,
                                mutedInk: mutedInk,
                                onReply: (handle) {
                                  _commentController.text = '@$handle ';
                                  _commentController.selection =
                                      TextSelection.collapsed(
                                    offset: _commentController.text.length,
                                  );
                                  _commentFocus.requestFocus();
                                },
                                onLike: (comment) => ref
                                    .read(synchroRepositoryProvider)
                                    .toggleCommentLike(comment),
                                onDelete: (id) => ref
                                    .read(synchroRepositoryProvider)
                                    .deleteComment(id),
                              ),
                        _DetailTab.setting => _SettingTabBody(
                            key: const ValueKey('setting'),
                            kind: widget.target.kind,
                            isFav: isFav,
                            canEdit: canEdit,
                            isDark: isDark,
                            borderColor: borderColor,
                            onToggleFav: () {
                              if (widget.target.kind == _TargetKind.page) {
                                ref
                                    .read(favoritePageIdsProvider.notifier)
                                    .toggle(widget.target.id);
                              } else if (widget.target.kind ==
                                  _TargetKind.project) {
                                ref
                                    .read(synchroRepositoryProvider)
                                    .updateProject(
                                      id: widget.target.id,
                                      isFavorite: !isFav,
                                    );
                              }
                            },
                            onDeleteTarget: () async {
                              if (widget.target.kind == _TargetKind.task) {
                                await ref
                                    .read(synchroRepositoryProvider)
                                    .deleteTask(widget.target.id);
                              } else if (widget.target.kind ==
                                  _TargetKind.project) {
                                await ref
                                    .read(synchroRepositoryProvider)
                                    .deleteProject(widget.target.id);
                              } else {
                                await ref
                                    .read(workspaceControllerProvider.notifier)
                                    .moveToTrash(widget.target.id);
                              }
                              if (mounted) widget.onClose();
                            },
                          ),
                      },
                    ),

                    if (_tab == _DetailTab.comment &&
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
                                      m.name.substring(0, 1).toUpperCase(),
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

                    if (_tab == _DetailTab.comment && canEdit) ...[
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
                              const Icon(Icons.insert_drive_file_outlined,
                                  size: 16),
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
                              (currentUser?.email ?? 'G')
                                  .substring(0, 1)
                                  .toUpperCase(),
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
                                suffixIcon: widget.target.kind !=
                                        _TargetKind.page
                                    ? IconButton(
                                        tooltip: 'Lampirkan file',
                                        onPressed: _pickAttachment,
                                        icon: Icon(
                                          Icons.attach_file_rounded,
                                          size: 17,
                                          color: mutedInk,
                                        ),
                                      )
                                    : null,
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
                        Flexible(
                          child: Text(
                            'Collaborators',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: mutedInk,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        for (var i = 0; i < memberHandles.take(2).length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: CircleAvatar(
                              radius: 10,
                              backgroundColor: i == 0
                                  ? AppPalette.synchroBlueFg
                                  : AppPalette.synchroOrange,
                              child: Text(
                                memberHandles[i]
                                    .name
                                    .substring(0, 1)
                                    .toUpperCase(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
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
                      if (_tab == _DetailTab.comment &&
                          canEdit &&
                          (_commentController.text.trim().isNotEmpty ||
                              _pendingAttachmentName != null)) {
                        await _submitComment();
                      } else if (_tab == _DetailTab.description &&
                          widget.target.kind != _TargetKind.page &&
                          canEdit) {
                        await _saveDescription();
                      } else if (widget.target.onOpenInEditor != null) {
                        widget.onClose();
                        widget.target.onOpenInEditor!();
                      } else {
                        widget.onClose();
                      }
                    },
                    child: Text(
                      _tab == _DetailTab.comment &&
                              canEdit &&
                              (_commentController.text.trim().isNotEmpty ||
                                  _pendingAttachmentName != null)
                          ? (_submitting ? 'Saving...' : 'Save')
                          : (_tab == _DetailTab.description &&
                                  widget.target.kind != _TargetKind.page
                              ? 'Save'
                              : (widget.target.onOpenInEditor != null
                                  ? 'Buka Editor'
                                  : 'Save')),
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

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 100,
          child: Row(
            children: [
              Icon(icon, size: 15, color: mutedInk),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: mutedInk,
                        fontSize: 12.5,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _AssigneeChip extends StatelessWidget {
  const _AssigneeChip({
    required this.name,
    required this.index,
    required this.isDark,
    this.onRemove,
  });

  final String name;
  final int index;
  final bool isDark;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (index % 3) {
      0 => (
          isDark ? AppPalette.synchroBlueBgDark : AppPalette.synchroBlueBg,
          isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg,
        ),
      1 => (
          isDark ? AppPalette.synchroGreenBgDark : AppPalette.synchroGreenBg,
          isDark ? AppPalette.synchroGreenFgDark : AppPalette.synchroGreenFg,
        ),
      _ => (
          isDark ? AppPalette.synchroPeachBgDark : AppPalette.synchroAmberBg,
          isDark ? AppPalette.synchroPeachFgDark : AppPalette.synchroAmberFg,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onRemove,
              child: Icon(Icons.close_rounded, size: 12, color: fg),
            ),
          ],
        ],
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({
    required this.label,
    required this.bg,
    required this.fg,
    this.onRemove,
  });

  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w500,
                  fontSize: 11,
                ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onRemove,
              child: Icon(Icons.close_rounded, size: 12, color: fg),
            ),
          ],
        ],
      ),
    );
  }
}

class _PriorityPill extends StatelessWidget {
  const _PriorityPill({required this.priority, required this.isDark});

  final String priority;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (priority) {
      'Urgent' => (
          isDark ? AppPalette.synchroRedBgDark : AppPalette.synchroRedBg,
          isDark ? AppPalette.synchroRedFgDark : AppPalette.synchroRedFg,
        ),
      'Medium' => (
          isDark ? AppPalette.synchroPeachBgDark : AppPalette.synchroPeachBg,
          isDark ? AppPalette.synchroPeachFgDark : AppPalette.synchroPeachFg,
        ),
      _ => (
          isDark
              ? AppPalette.synchroSoftFillDark
              : AppPalette.synchroSoftFillLight,
          isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        priority,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 11,
            ),
      ),
    );
  }
}

class _ModalSegmentButton extends StatelessWidget {
  const _ModalSegmentButton({
    required this.label,
    required this.selected,
    required this.cardBg,
    required this.primaryInk,
    required this.mutedInk,
    required this.borderColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color cardBg;
  final Color primaryInk;
  final Color mutedInk;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: selected ? cardBg : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: selected ? Border.all(color: borderColor) : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected ? primaryInk : mutedInk,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}

class _DescriptionEditorBody extends StatelessWidget {
  const _DescriptionEditorBody({
    super.key,
    required this.kind,
    required this.controller,
    required this.canEdit,
    required this.progress,
    required this.softFill,
    required this.borderColor,
    required this.mutedInk,
    required this.onProgressChanged,
    required this.onSaveDescription,
    this.onOpenInEditor,
  });

  final _TargetKind kind;
  final TextEditingController controller;
  final bool canEdit;
  final int progress;
  final Color softFill;
  final Color borderColor;
  final Color mutedInk;
  final ValueChanged<int> onProgressChanged;
  final Future<void> Function() onSaveDescription;
  final VoidCallback? onOpenInEditor;

  @override
  Widget build(BuildContext context) {
    if (kind == _TargetKind.page) {
      final plain = controller.text;
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: softFill,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              plain.isEmpty
                  ? 'Halaman ini belum memiliki konten. Ketuk "Buka Editor" untuk menulis.'
                  : plain,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: plain.isEmpty ? mutedInk : null,
                  ),
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
            ),
            if (onOpenInEditor != null) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: onOpenInEditor,
                icon: const Icon(Icons.edit_note_rounded, size: 18),
                label: const Text('Buka Editor Catatan'),
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          enabled: canEdit,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Deskripsi',
            hintText: 'Tulis ringkasan atau instruksi...',
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Text(
              'Progress: $progress%',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            Expanded(
              child: Slider(
                value: progress.toDouble(),
                min: 0,
                max: 100,
                divisions: 20,
                onChanged: canEdit ? (v) => onProgressChanged(v.round()) : null,
              ),
            ),
          ],
        ),
        if (canEdit)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onSaveDescription,
              child: const Text('Simpan Deskripsi'),
            ),
          ),
      ],
    );
  }
}

class _SynchroCommentsListBody extends StatelessWidget {
  const _SynchroCommentsListBody({
    super.key,
    required this.commentsAsync,
    required this.canEdit,
    required this.isDark,
    required this.cardBg,
    required this.softFill,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
    required this.onReply,
    required this.onLike,
    required this.onDelete,
  });

  final AsyncValue<List<SynchroCommentModel>> commentsAsync;
  final bool canEdit;
  final bool isDark;
  final Color cardBg;
  final Color softFill;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;
  final ValueChanged<String> onReply;
  final ValueChanged<SynchroCommentModel> onLike;
  final ValueChanged<String> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mentionColor =
        isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg;

    return commentsAsync.when(
      data: (comments) {
        if (comments.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              'Belum ada komentar. Mulai diskusi, lampirkan file, atau @mention tim.',
              style: theme.textTheme.bodySmall?.copyWith(color: mutedInk),
            ),
          );
        }

        return Column(
          children: comments.map((c) {
            final handle = c.authorName.toLowerCase().replaceAll(' ', '');
            final words = c.content.split(' ');
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppPalette.synchroPurpleBg,
                    child: Text(
                      c.authorName.isEmpty
                          ? 'U'
                          : c.authorName.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: AppPalette.synchroPurpleFg,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                c.authorName,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              formatShortIndonesianDate(c.createdAt),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: mutedInk,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(
                            children: [
                              for (var i = 0; i < words.length; i++) ...[
                                TextSpan(
                                  text: words[i],
                                  style: words[i].startsWith('@')
                                      ? TextStyle(
                                          color: mentionColor,
                                          fontWeight: FontWeight.w600,
                                        )
                                      : null,
                                ),
                                if (i < words.length - 1)
                                  const TextSpan(text: ' '),
                              ],
                            ],
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: primaryInk,
                          ),
                        ),
                        if (c.attachmentName != null) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.insert_drive_file_outlined,
                                  size: 14,
                                  color: AppPalette.synchroBlueFg,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    c.attachmentName!,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (c.attachmentSize != null) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    c.attachmentSize!,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: mutedInk,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (canEdit) ...[
                              InkWell(
                                onTap: () => onReply(handle),
                                child: Text(
                                  'Reply',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: mutedInk,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                child: Text('•',
                                    style: TextStyle(color: mutedInk)),
                              ),
                            ],
                            InkWell(
                              onTap: () => onLike(c),
                              child: Text(
                                c.likesCount > 0
                                    ? (c.isLiked
                                        ? 'Liked (${c.likesCount})'
                                        : 'Like (${c.likesCount})')
                                    : (c.isLiked ? 'Liked' : 'Like'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: c.isLiked
                                      ? AppPalette.synchroOrange
                                      : mutedInk,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (canEdit) ...[
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                child: Text('•',
                                    style: TextStyle(color: mutedInk)),
                              ),
                              InkWell(
                                onTap: () => onDelete(c.id),
                                child: Text(
                                  'Delete',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: mutedInk,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Text('Gagal memuat komentar: $err'),
    );
  }
}

class _PageCommentsListBody extends StatelessWidget {
  const _PageCommentsListBody({
    super.key,
    required this.commentsAsync,
    required this.canEdit,
    required this.isDark,
    required this.softFill,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
    required this.onReply,
    required this.onDelete,
  });

  final AsyncValue<List<PageCommentModel>> commentsAsync;
  final bool canEdit;
  final bool isDark;
  final Color softFill;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;
  final ValueChanged<String> onReply;
  final ValueChanged<String> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mentionColor =
        isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg;

    return commentsAsync.when(
      data: (comments) {
        if (comments.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              'Belum ada komentar. Mulai diskusi atau ketik @mention di bawah.',
              style: theme.textTheme.bodySmall?.copyWith(color: mutedInk),
            ),
          );
        }

        return Column(
          children: comments.map((comment) {
            final handle = comment.authorEmail.split('@').first;
            final words = comment.content.split(' ');
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppPalette.synchroPurpleBg,
                    child: Text(
                      handle.isEmpty ? 'U' : handle.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: AppPalette.synchroPurpleFg,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                handle,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              formatShortIndonesianDate(comment.createdAt),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: mutedInk,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(
                            children: [
                              for (var i = 0; i < words.length; i++) ...[
                                TextSpan(
                                  text: words[i],
                                  style: words[i].startsWith('@')
                                      ? TextStyle(
                                          color: mentionColor,
                                          fontWeight: FontWeight.w600,
                                        )
                                      : null,
                                ),
                                if (i < words.length - 1) const TextSpan(text: ' '),
                              ],
                            ],
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: primaryInk,
                          ),
                        ),
                        if (canEdit) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              InkWell(
                                onTap: () => onReply(handle),
                                child: Text(
                                  'Reply',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: mutedInk,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                child: Text('•',
                                    style: TextStyle(color: mutedInk)),
                              ),
                              InkWell(
                                onTap: () => onDelete(comment.id),
                                child: Text(
                                  'Delete',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: mutedInk,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Text('Gagal memuat komentar: $err'),
    );
  }
}

class _SettingTabBody extends StatelessWidget {
  const _SettingTabBody({
    super.key,
    required this.kind,
    required this.isFav,
    required this.canEdit,
    required this.isDark,
    required this.borderColor,
    required this.onToggleFav,
    required this.onDeleteTarget,
  });

  final _TargetKind kind;
  final bool isFav;
  final bool canEdit;
  final bool isDark;
  final Color borderColor;
  final VoidCallback onToggleFav;
  final VoidCallback onDeleteTarget;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          if (kind != _TargetKind.task)
            SwitchListTile(
              dense: true,
              title: const Text('Pin ke Favorit'),
              value: isFav,
              onChanged: (_) => onToggleFav(),
            ),
          if (canEdit) ...[
            if (kind != _TargetKind.task)
              Divider(height: 1, thickness: 1, color: borderColor),
            ListTile(
              dense: true,
              leading: Icon(
                Icons.delete_outline_rounded,
                color: isDark
                    ? AppPalette.synchroRedFgDark
                    : AppPalette.synchroRedFg,
              ),
              title: Text(
                kind == _TargetKind.page ? 'Pindah ke Trash' : 'Hapus',
                style: TextStyle(
                  color: isDark
                      ? AppPalette.synchroRedFgDark
                      : AppPalette.synchroRedFg,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: onDeleteTarget,
            ),
          ],
        ],
      ),
    );
  }
}
