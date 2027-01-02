import 'dart:async';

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
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_detail_shared_widgets.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_task_activities_tab.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_task_comments_tab.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_task_cover_header.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_task_properties_section.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_task_subtasks_tab.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Navigasi halus bergaya slide+fade menuju halaman Detail Task terpadu.
Future<void> openSynchroTaskDetailScreen(
  BuildContext context,
  SynchroTaskModel task, {
  int initialTabIndex = 0,
}) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => SynchroTaskDetailScreen(
        taskId: task.id,
        initialTask: task,
        initialTabIndex: initialTabIndex,
      ),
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

/// Halaman Detail Tugas terpadu (sumber kebenaran tunggal untuk seluruh aplikasi):
/// - Cover Banner (`SynchroTaskCoverSection`)
/// - Judul, CTA AI/Subtask, Properti Inline, Deskripsi & Lampiran (`SynchroTaskPropertiesSection`)
/// - 3 Tab tersegmentasi: `Subtasks`, `Comments`, & `Activities`.
class SynchroTaskDetailScreen extends ConsumerStatefulWidget {
  const SynchroTaskDetailScreen({
    super.key,
    required this.taskId,
    required this.initialTask,
    this.embedded = false,
    this.initialTabIndex = 0,
  });

  final String taskId;
  final SynchroTaskModel initialTask;
  final bool embedded;
  final int initialTabIndex;

  @override
  ConsumerState<SynchroTaskDetailScreen> createState() =>
      _SynchroTaskDetailScreenState();
}

class _SynchroTaskDetailScreenState
    extends ConsumerState<SynchroTaskDetailScreen> {
  late int _activeTabIndex;
  late TextEditingController _descCtrl;
  final FocusNode _descFocus = FocusNode();
  Timer? _descDebounce;
  bool _descDirty = false;
  int _openSubtaskComposerVersion = 0;
  String _defaultSubtaskSection = 'Our Design Process';

  @override
  void initState() {
    super.initState();
    _activeTabIndex = widget.initialTabIndex.clamp(0, 2);
    _descCtrl = TextEditingController(text: widget.initialTask.description);
    _descFocus.addListener(() {
      if (!_descFocus.hasFocus && _descDirty) {
        unawaited(_flushDescriptionSave());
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
      _openSubtaskComposerVersion = 0;
      _defaultSubtaskSection = 'Our Design Process';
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
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
    if (!_descFocus.hasFocus &&
        !_descDirty &&
        _descCtrl.text != task.description) {
      _descCtrl.text = task.description;
    }

    final subtasks = ref.watch(synchroSubtasksProvider(task.id)).value ??
        const <SynchroSubtaskModel>[];
    final taskRecurrence = ref.watch(
      synchroRecurrenceRulesProvider.select(
        (map) =>
            map[SynchroRecurrenceRulesNotifier.taskKey(task.id)] ??
            SynchroRecurrence.none,
      ),
    );
    final attachments = ref.watch(synchroAttachmentsProvider(task.id)).value ??
        const <SynchroAttachmentModel>[];
    final comments = ref.watch(synchroTargetCommentsProvider(task.id)).value ??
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
    final coverValue = ref.watch(taskCoverImagesProvider)[task.id];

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

    final contentListView = ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(16, widget.embedded ? 14 : 16, 16, 40),
      children: [
        SynchroTaskCoverSection(
          task: task,
          coverValue: coverValue,
          canEdit: canEdit,
          softFill: softFill,
          borderColor: borderColor,
          mutedInk: mutedInk,
        ),
        if (coverValue != null || canEdit) const SizedBox(height: 12),

        SynchroTaskPropertiesSection(
          task: task,
          taskRecurrence: taskRecurrence,
          attachments: attachments,
          assigneeCandidates: assigneeCandidates,
          canEdit: canEdit,
          actorName: actorName,
          descController: _descCtrl,
          descFocus: _descFocus,
          onDescriptionChanged: _onDescriptionChanged,
          onEditTitle: () => _editTitle(task),
          onTapAiSubtasks: () {
            setState(() => _activeTabIndex = 0);
            showAiSubtaskGeneratorDialog(
              context: context,
              ref: ref,
              task: task,
              existingSubtasks: subtasks,
              defaultSection: _defaultSubtaskSection,
            );
          },
          onTapNewSubtask: () {
            setState(() {
              _activeTabIndex = 0;
              _openSubtaskComposerVersion++;
            });
          },
          cardBg: cardBg,
          softFill: softFill,
          borderColor: borderColor,
          primaryInk: primaryInk,
          mutedInk: mutedInk,
        ),
        const SizedBox(height: 18),
        Divider(height: 1, thickness: 1, color: borderColor),
        const SizedBox(height: 14),

        // Segmented Pill Tabs: Subtasks | Comments | Activities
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
                  SynchroSegmentedDetailTabButton(
                    label: 'Subtasks',
                    count: 0,
                    isActive: _activeTabIndex == 0,
                    cardBg: cardBg,
                    primaryInk: primaryInk,
                    mutedInk: mutedInk,
                    onTap: () => setState(() => _activeTabIndex = 0),
                  ),
                  SynchroSegmentedDetailTabButton(
                    label: 'Comments',
                    count: comments.length,
                    isActive: _activeTabIndex == 1,
                    cardBg: cardBg,
                    primaryInk: primaryInk,
                    mutedInk: mutedInk,
                    onTap: () => setState(() => _activeTabIndex = 1),
                  ),
                  SynchroSegmentedDetailTabButton(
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
            0 => SynchroTaskSubtasksTab(
                task: task,
                subtasks: subtasks,
                assigneeCandidates: assigneeCandidates,
                canEdit: canEdit,
                cardBg: cardBg,
                softFill: softFill,
                borderColor: borderColor,
                primaryInk: primaryInk,
                mutedInk: mutedInk,
                openComposerVersion: _openSubtaskComposerVersion,
                defaultSectionName: _defaultSubtaskSection,
                onDefaultSectionChanged: (value) {
                  _defaultSubtaskSection = value;
                },
              ),
            1 => SynchroTaskCommentsTab(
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
            _ => SynchroTaskActivitiesTab(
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
      return Container(color: bg, child: contentListView);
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
}
