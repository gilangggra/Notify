import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_detail_shared_widgets.dart';

/// Tab Subtasks mobile-first: 1 bar aksi tunggal (`New subtask` + `AI Subtask`),
/// tanpa tombol duplikat, section collapse rapi, dan composer inline bersih.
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
    required this.defaultSectionName,
    required this.onTapAiSubtasks,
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
  final String defaultSectionName;
  final VoidCallback onTapAiSubtasks;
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
        // 1 Bar Aksi Tunggal (tanpa 3 tombol duplikat!)
        if (widget.canEdit) ...[
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppPalette.ctaBg(isDark),
                    foregroundColor: AppPalette.ctaFg(isDark),
                    minimumSize: const Size(0, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  onPressed: () => setState(() {
                    if (grouped.isNotEmpty && !_inlineShowSectionField) {
                      _sectionCtrl.text = grouped.keys.first;
                    }
                    _showSubtaskComposer = true;
                  }),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text(
                    'New subtask',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('task_detail_ai_subtasks_button'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: isDark
                      ? AppPalette.synchroPurpleFgDark
                      : AppPalette.synchroPurpleFg,
                  backgroundColor: (isDark
                          ? AppPalette.synchroPurpleBgDark
                          : AppPalette.synchroPurpleBg)
                      .withValues(alpha: 0.55),
                  side: BorderSide(
                    color: (isDark
                            ? AppPalette.synchroPurpleFgDark
                            : AppPalette.synchroPurpleFg)
                        .withValues(alpha: 0.35),
                  ),
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                onPressed: widget.onTapAiSubtasks,
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: const Text(
                  'AI Subtask',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],

        if (_showSubtaskComposer && widget.canEdit)
          _buildInlineComposer(isDark: isDark, sectionCount: grouped.length),

        if (grouped.isEmpty && !_showSubtaskComposer)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            decoration: BoxDecoration(
              color: widget.softFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: widget.borderColor),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.checklist_rounded,
                  size: 26,
                  color: widget.mutedInk.withValues(alpha: 0.7),
                ),
                const SizedBox(height: 6),
                Text(
                  'Belum ada subtask',
                  style: TextStyle(
                    color: widget.primaryInk,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.canEdit
                      ? 'Pecah tugas jadi langkah kecil secara manual atau pakai AI Subtask.'
                      : 'Belum ada daftar langkah di tugas ini.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: widget.mutedInk, fontSize: 12),
                ),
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
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() {
              if (!_collapsedSections.add(sectionTitle)) {
                _collapsedSections.remove(sectionTitle);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      sectionTitle,
                      style: TextStyle(
                        color: widget.primaryInk,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 64,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: sectionPct / 100.0,
                        minHeight: 5,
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
                  const SizedBox(width: 8),
                  Text(
                    'Progress : $sectionPct%',
                    style: TextStyle(
                      color: widget.mutedInk,
                      fontSize: 11.5,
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
            const SizedBox(height: 6),
            for (final item in items) _buildSubtaskRow(item),
          ],
        ],
      ),
    );
  }

  Widget _buildSubtaskRow(SynchroSubtaskModel item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(6, 6, 4, 8),
      decoration: BoxDecoration(
        color: widget.cardBg,
        borderRadius: BorderRadius.circular(12),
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
                    color: item.isDone ? widget.mutedInk : widget.primaryInk,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    decoration:
                        item.isDone ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              if (widget.canEdit)
                PopupMenuButton<String>(
                  tooltip: 'Opsi subtask',
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 18,
                    color: widget.mutedInk,
                  ),
                  onSelected: (action) {
                    if (action == 'edit') {
                      _editSubtaskPopup(item);
                    } else if (action == 'delete') {
                      ref.read(synchroRepositoryProvider).deleteSubtask(item);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit subtask')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Hapus subtask'),
                    ),
                  ],
                ),
            ],
          ),
          if (item.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 8, 2),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: widget.softFill,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Note: ${item.note}',
                style: TextStyle(color: widget.mutedInk, fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInlineComposer({
    required bool isDark,
    required int sectionCount,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.cardBg,
        borderRadius: BorderRadius.circular(12),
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
          TextField(
            controller: _subtaskCtrl,
            autofocus: true,
            style: TextStyle(
              color: widget.primaryInk,
              fontSize: 14,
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
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
            ),
            onSubmitted: (_) => _submitInlineSubtask(
              sortOrder: widget.subtasks.length,
            ),
          ),
          if (_inlineShowDescription) ...[
            const SizedBox(height: 6),
            TextField(
              controller: _subtaskDescCtrl,
              style: TextStyle(color: widget.primaryInk, fontSize: 12.5),
              decoration: InputDecoration(
                hintText: 'Description',
                hintStyle: TextStyle(color: widget.mutedInk, fontSize: 12.5),
                filled: true,
                fillColor: widget.softFill,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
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
                hintText: 'Catatan singkat...',
                hintStyle: TextStyle(color: widget.mutedInk, fontSize: 12),
                filled: true,
                fillColor: widget.softFill,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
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
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              SynchroInlineComposerActionChip(
                icon: Icons.playlist_add_rounded,
                label: 'Section',
                active: _inlineShowSectionField,
                softFill: widget.softFill,
                borderColor: widget.borderColor,
                primaryInk: widget.primaryInk,
                mutedInk: widget.mutedInk,
                onTap: () => setState(() {
                  _inlineShowSectionField = !_inlineShowSectionField;
                  if (_inlineShowSectionField && _sectionCtrl.text.isEmpty) {
                    _sectionCtrl.text = 'Section ${sectionCount + 1}';
                  }
                }),
              ),
              SynchroInlineComposerActionChip(
                icon: Icons.note_add_outlined,
                label: _inlineShowNote ? 'Tutup Catatan' : 'Catatan',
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
                  label: _inlineSubtaskAssignee ?? 'Assignee',
                  active: _inlineSubtaskAssignee != null,
                  softFill: widget.softFill,
                  borderColor: widget.borderColor,
                  primaryInk: widget.primaryInk,
                  mutedInk: widget.mutedInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
                onPressed: () => setState(() {
                  _showSubtaskComposer = false;
                  _inlineShowSectionField = false;
                  _inlineSubtaskAssignee = null;
                }),
                child: const Text('Batal'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppPalette.ctaBg(isDark),
                  foregroundColor: AppPalette.ctaFg(isDark),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                onPressed: () => _submitInlineSubtask(
                  sortOrder: widget.subtasks.length,
                ),
                child: const Text(
                  'Simpan',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
