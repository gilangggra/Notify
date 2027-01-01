import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/ai/application/synchro_ai_actions.dart';
import 'package:notify/features/ai/presentation/widgets/ai_assistant_sheet.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';

/// Menampilkan popup AI Generate Subtasks untuk memecah tugas menjadi checklist otomatis.
Future<void> showAiSubtaskGeneratorDialog({
  required BuildContext context,
  required WidgetRef ref,
  required SynchroTaskModel task,
  required List<SynchroSubtaskModel> existingSubtasks,
  String defaultSection = 'Our Design Process',
}) {
  return showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: 'AI Buat Subtask',
    maxWidth: 460,
    maxHeight: 560,
    builder: (dialogContext) => _AiSubtaskGeneratorDialogBody(
      task: task,
      existingSubtasks: existingSubtasks,
      defaultSection: defaultSection,
      hostContext: context,
      onClose: () => Navigator.of(dialogContext).pop(),
    ),
  );
}

class _AiSubtaskGeneratorDialogBody extends ConsumerStatefulWidget {
  const _AiSubtaskGeneratorDialogBody({
    required this.task,
    required this.existingSubtasks,
    required this.defaultSection,
    required this.hostContext,
    required this.onClose,
  });

  final SynchroTaskModel task;
  final List<SynchroSubtaskModel> existingSubtasks;
  final String defaultSection;
  final BuildContext hostContext;
  final VoidCallback onClose;

  @override
  ConsumerState<_AiSubtaskGeneratorDialogBody> createState() =>
      _AiSubtaskGeneratorDialogBodyState();
}

class _AiSubtaskGeneratorDialogBodyState
    extends ConsumerState<_AiSubtaskGeneratorDialogBody> {
  late final TextEditingController _sectionCtrl;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  List<String> _proposals = const [];
  final Set<int> _selectedIndices = {};

  @override
  void initState() {
    super.initState();
    _sectionCtrl = TextEditingController(
      text: widget.defaultSection.trim().isNotEmpty
          ? widget.defaultSection.trim()
          : 'AI Checklist',
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _generate();
    });
  }

  @override
  void dispose() {
    _sectionCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final aiActions = ref.read(synchroAiActionServiceProvider);
    if (!aiActions.isConfigured) {
      setState(() {
        _loading = false;
        _error =
            'AI belum dikonfigurasi. Atur Gemini API Key atau login cloud terlebih dahulu.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final items = await aiActions.generateSubtasksForTask(
        task: widget.task,
        existingSubtasks: widget.existingSubtasks,
      );
      if (!mounted) return;
      if (items.isEmpty) {
        setState(() {
          _loading = false;
          _proposals = const [];
          _selectedIndices.clear();
          _error =
              'AI tidak menemukan usulan subtask baru. Coba tambahkan deskripsi tugas lebih detail.';
        });
        return;
      }
      setState(() {
        _loading = false;
        _proposals = items;
        _selectedIndices
          ..clear()
          ..addAll(List<int>.generate(items.length, (i) => i));
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = err is FormatException ? err.message : err.toString();
      });
    }
  }

  Future<void> _saveSelected() async {
    if (_selectedIndices.isEmpty || _saving) return;
    setState(() => _saving = true);

    final repo = ref.read(synchroRepositoryProvider);
    final section = _sectionCtrl.text.trim().isEmpty
        ? 'AI Checklist'
        : _sectionCtrl.text.trim();
    final ordered = _selectedIndices.toList()..sort();

    for (final idx in ordered) {
      if (idx < 0 || idx >= _proposals.length) continue;
      await repo.addSubtask(
        taskId: widget.task.id,
        workspaceId: widget.task.workspaceId,
        title: _proposals[idx],
        sectionTitle: section,
      );
    }

    if (!mounted) return;
    widget.onClose();
    if (widget.hostContext.mounted) {
      ScaffoldMessenger.of(widget.hostContext).showSnackBar(
        SnackBar(
          content: Text('${ordered.length} subtask AI berhasil ditambahkan.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final aiConfigured = ref.watch(synchroAiActionServiceProvider).isConfigured;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SynchroPopupHeader(
          title: 'AI Buat Subtask',
          trailing: IconButton(
            tooltip: 'Buat ulang',
            onPressed: (_loading || _saving) ? null : _generate,
            icon: const Icon(Icons.refresh_rounded, size: 19),
          ),
          onClose: widget.onClose,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.task.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _sectionCtrl,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    labelText: 'Section Subtask',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                if (_loading) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Text(
                    'Gemini sedang memecah tugas menjadi langkah subtask...',
                    style: TextStyle(color: mutedInk, fontSize: 12.5),
                  ),
                ] else if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  if (!aiConfigured) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await showGeminiApiKeyDialog(
                          context: context,
                          ref: ref,
                        );
                        if (mounted) _generate();
                      },
                      icon: const Icon(Icons.key_rounded, size: 16),
                      label: const Text('Atur Gemini API Key'),
                    ),
                  ],
                ] else if (_proposals.isNotEmpty) ...[
                  Text(
                    'Pilih subtask yang ingin ditambahkan (${_selectedIndices.length}/${_proposals.length}):',
                    style: TextStyle(
                      color: mutedInk,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < _proposals.length; i++) ...[
                          if (i > 0) Divider(height: 1, color: borderColor),
                          CheckboxListTile(
                            dense: true,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: _selectedIndices.contains(i),
                            title: Text(
                              _proposals[i],
                              style: const TextStyle(fontSize: 13),
                            ),
                            onChanged: _saving
                                ? null
                                : (checked) {
                                    setState(() {
                                      if (checked == true) {
                                        _selectedIndices.add(i);
                                      } else {
                                        _selectedIndices.remove(i);
                                      }
                                    });
                                  },
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const ValueKey('ai_subtasks_apply_button'),
                    onPressed:
                        (_selectedIndices.isEmpty || _saving) ? null : _saveSelected,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.playlist_add_check_rounded, size: 18),
                    label: Text('Tambahkan (${_selectedIndices.length})'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
