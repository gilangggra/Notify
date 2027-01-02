import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_detail_shared_widgets.dart';

/// Tab Subtasks pada halaman Detail Tugas (section collapse, progress bar, inline composer, & edit popup).
class SynchroTaskSubtasksTab extends ConsumerStatefulWidget {
  const SynchroTaskSubtasksTab({
    super.key,
    required this.task,
    required this.subtasks,
    required this.assigneeCandidates,
    required this.canEdit,
    required this.cardBg,
    required this.softFill,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
    required this.openComposerVersion,
    required this.defaultSectionName,
    this.onDefaultSectionChanged,
  });

  final SynchroTaskModel task;
  final List<SynchroSubtaskModel> subtasks;
  final List<String> assigneeCandidates;
  final bool canEdit;
  final Color cardBg;
  final Color softFill;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;

  /// Counter yang dinaikkan parent ketika tombol `New subtask` di header ditekan.
  final int openComposerVersion;
  final String defaultSectionName;
  final ValueChanged<String>? onDefaultSectionChanged;

  @override
  ConsumerState<SynchroTaskSubtasksTab> createState() =>
      _SynchroTaskSubtasksTabState();
}

class _SynchroTaskSubtasksTabState
    extends ConsumerState<SynchroTaskSubtasksTab> {
  final TextEditingController _subtaskCtrl = TextEditingController();
  final TextEditingController _subtaskDescCtrl = TextEditingController();
  final TextEditingController _subtaskNoteCtrl = TextEditingController();
  late final TextEditingController _sectionCtrl;

  bool _showSubtaskComposer = false;
  bool _inlineShowSectionField = false;
  bool _inlineShowDescription = true;
  bool _inlineShowNote = false;
  String? _inlineSubtaskAssignee;
  final Set<String> _collapsedSections = {};

  @override
  void initState() {
    super.initState();
    _sectionCtrl = TextEditingController(text: widget.defaultSectionName);
    _sectionCtrl.addListener(() {
      widget.onDefaultSectionChanged?.call(_sectionCtrl.text);
    });
    if (widget.openComposerVersion > 0) {
      _showSubtaskComposer = true;
    }
  }

  @override
  void didUpdateWidget(covariant SynchroTaskSubtasksTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.task.id != widget.task.id) {
      _showSubtaskComposer = false;
      _inlineShowSectionField = false;
      _inlineSubtaskAssignee = null;
      _subtaskCtrl.clear();
      _subtaskDescCtrl.clear();
      _subtaskNoteCtrl.clear();
      _sectionCtrl.text = widget.defaultSectionName;
    } else if (widget.openComposerVersion != oldWidget.openComposerVersion) {
      _showSubtaskComposer = true;
    }
  }

  @override
  void dispose() {
    _subtaskCtrl.dispose();
    _subtaskDescCtrl.dispose();
    _subtaskNoteCtrl.dispose();
    _sectionCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitInlineSubtask({required int sortOrder}) async {
    final clean = _subtaskCtrl.text.trim();
    if (clean.isEmpty) return;
    final parts = <String>[
      if (_subtaskDescCtrl.text.trim().isNotEmpty) _subtaskDescCtrl.text.trim(),
      if (_subtaskNoteCtrl.text.trim().isNotEmpty) _subtaskNoteCtrl.text.trim(),
      if (_inlineSubtaskAssignee != null) 'Assignee: $_inlineSubtaskAssignee',
    ];
    await ref.read(synchroRepositoryProvider).addSubtask(
          taskId: widget.task.id,
          workspaceId: widget.task.workspaceId,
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final grouped = <String, List<SynchroSubtaskModel>>{};
    for (final s in widget.subtasks) {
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
              color: widget.cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: widget.borderColor),
            ),
            child: Column(
              children: [
                Text(
                  'Belum ada subtask di tugas ini.',
                  style: TextStyle(color: widget.mutedInk, fontSize: 13),
                ),
                if (widget.canEdit) ...[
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
            _buildSectionBlock(
              sectionTitle: entry.key,
              items: entry.value,
              isDark: isDark,
            ),
        if (_showSubtaskComposer && widget.canEdit)
          _buildInlineComposer(isDark: isDark),
        if (widget.canEdit) _buildBottomActionBar(grouped),
      ],
    );
  }

  Widget _buildSectionBlock({
    required String sectionTitle,
    required List<SynchroSubtaskModel> items,
    required bool isDark,
  }) {
    final isExpanded = !_collapsedSections.contains(sectionTitle);
    final sectionDone = items.where((e) => e.isDone).length;
    final sectionPct = items.isEmpty
        ? 0
        : ((sectionDone / items.length) * 100).round().clamp(0, 100);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() {
              if (!_collapsedSections.add(sectionTitle)) {
                _collapsedSections.remove(sectionTitle);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      sectionTitle,
                      style: TextStyle(
                        color: widget.primaryInk,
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
                            widget.task.status,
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
                      color: widget.mutedInk,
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
                    color: widget.mutedInk,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            const SizedBox(height: 10),
            for (final item in items) _buildSubtaskRow(item),
          ],
        ],
      ),
    );
  }

  Widget _buildSubtaskRow(SynchroSubtaskModel item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, right: 6),
            child: Icon(
              Icons.drag_indicator_rounded,
              size: 17,
              color: widget.mutedInk.withValues(alpha: 0.6),
            ),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 10, 10),
              decoration: BoxDecoration(
                color: widget.cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: widget.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Checkbox(
                        value: item.isDone,
                        activeColor: widget.primaryInk,
                        visualDensity: VisualDensity.compact,
                        onChanged: widget.canEdit
                            ? (_) => ref
                                .read(synchroRepositoryProvider)
                                .toggleSubtask(item)
                            : null,
                      ),
                      Expanded(
                        child: Text(
                          item.title,
                          style: TextStyle(
                            color: widget.primaryInk,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            decoration:
                                item.isDone ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                      if (widget.canEdit) ...[
                        IconButton(
                          tooltip: 'Edit subtask',
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: widget.mutedInk,
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => _editSubtaskPopup(item),
                        ),
                        IconButton(
                          tooltip: 'Hapus subtask',
                          icon: Icon(
                            Icons.close,
                            size: 16,
                            color: widget.mutedInk,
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
                        color: widget.softFill,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Note: ${item.note}',
                        style: TextStyle(
                          color: widget.mutedInk,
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
    );
  }

  Widget _buildInlineComposer({required bool isDark}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 14, right: 6),
            child: Icon(
              Icons.drag_indicator_rounded,
              size: 17,
              color: widget.mutedInk.withValues(alpha: 0.6),
            ),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: widget.cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: widget.primaryInk, width: 1.2),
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
                        color: widget.mutedInk,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _subtaskCtrl,
                          autofocus: true,
                          style: TextStyle(
                            color: widget.primaryInk,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            hintText: 'New subtask',
                            hintStyle: TextStyle(
                              color: widget.mutedInk,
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
                            sortOrder: widget.subtasks.length,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_inlineShowDescription) ...[
                    const SizedBox(height: 6),
                    TextField(
                      controller: _subtaskDescCtrl,
                      style: TextStyle(color: widget.primaryInk, fontSize: 12.5),
                      decoration: InputDecoration(
                        hintText: 'Description',
                        hintStyle: TextStyle(
                          color: widget.mutedInk,
                          fontSize: 12.5,
                        ),
                        filled: true,
                        fillColor: widget.softFill,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: widget.borderColor),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: widget.primaryInk),
                        ),
                      ),
                    ),
                  ],
                  if (_inlineShowNote) ...[
                    const SizedBox(height: 6),
                    TextField(
                      controller: _subtaskNoteCtrl,
                      style: TextStyle(color: widget.primaryInk, fontSize: 12),
                      decoration: InputDecoration(
                        hintText: 'Note: tambahkan catatan singkat...',
                        hintStyle: TextStyle(
                          color: widget.mutedInk,
                          fontSize: 12,
                        ),
                        filled: true,
                        fillColor: widget.softFill,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: widget.borderColor),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: widget.primaryInk),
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
                          SynchroInlineComposerActionChip(
                            icon: Icons.note_add_outlined,
                            label: _inlineShowNote ? 'Hide Note' : 'Add Note',
                            active: _inlineShowNote,
                            softFill: widget.softFill,
                            borderColor: widget.borderColor,
                            primaryInk: widget.primaryInk,
                            mutedInk: widget.mutedInk,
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
                              for (final c in widget.assigneeCandidates)
                                PopupMenuItem(value: c, child: Text(c)),
                            ],
                            child: SynchroInlineComposerActionChip(
                              icon: Icons.person_add_alt_1_outlined,
                              label: _inlineSubtaskAssignee ?? 'Add Assign',
                              active: _inlineSubtaskAssignee != null,
                              softFill: widget.softFill,
                              borderColor: widget.borderColor,
                              primaryInk: widget.primaryInk,
                              mutedInk: widget.mutedInk,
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
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
                              backgroundColor: widget.primaryInk,
                              foregroundColor: isDark
                                  ? AppPalette.synchroBlack
                                  : Colors.white,
                              minimumSize: const Size(0, 32),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: () => _submitInlineSubtask(
                              sortOrder: widget.subtasks.length,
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
    );
  }

  Widget _buildBottomActionBar(Map<String, List<SynchroSubtaskModel>> grouped) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: widget.softFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: widget.borderColor),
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
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 17, color: widget.primaryInk),
                  const SizedBox(width: 6),
                  Text(
                    'New subtask',
                    style: TextStyle(
                      color: widget.primaryInk,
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
              SynchroInlineComposerActionChip(
                icon: Icons.subject_rounded,
                label: 'Add Description',
                active: _showSubtaskComposer && _inlineShowDescription,
                softFill: widget.cardBg,
                borderColor: widget.borderColor,
                primaryInk: widget.primaryInk,
                mutedInk: widget.mutedInk,
                onTap: () => setState(() {
                  if (grouped.isNotEmpty) {
                    _sectionCtrl.text = grouped.keys.first;
                  }
                  _showSubtaskComposer = true;
                  _inlineShowDescription = true;
                }),
              ),
              SynchroInlineComposerActionChip(
                icon: Icons.note_add_outlined,
                label: 'Add Note',
                active: _showSubtaskComposer && _inlineShowNote,
                softFill: widget.cardBg,
                borderColor: widget.borderColor,
                primaryInk: widget.primaryInk,
                mutedInk: widget.mutedInk,
                onTap: () => setState(() {
                  if (grouped.isNotEmpty) {
                    _sectionCtrl.text = grouped.keys.first;
                  }
                  _showSubtaskComposer = true;
                  _inlineShowNote = true;
                }),
              ),
              SynchroInlineComposerActionChip(
                icon: Icons.playlist_add_rounded,
                label: 'Add Section',
                active: _showSubtaskComposer && _inlineShowSectionField,
                softFill: widget.cardBg,
                borderColor: widget.borderColor,
                primaryInk: widget.primaryInk,
                mutedInk: widget.mutedInk,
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
    );
  }
}
