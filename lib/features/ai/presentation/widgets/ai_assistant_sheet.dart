import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/ai/application/ai_service.dart';
import 'package:notify/features/ai/domain/ai_models.dart';
import 'package:notify/features/editor/application/markdown_portability_service.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';

/// Menampilkan dialog pengaturan Gemini API Key opsional (BYOK) di perangkat.
Future<void> showGeminiApiKeyDialog({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  final currentKey = ref.read(geminiApiKeyProvider);
  final nextKey = await showTextPromptDialog(
    context: context,
    title: 'Pengaturan Gemini API',
    labelText: 'Gemini API Key (opsional / BYOK)',
    hintText: 'AIza... (kosongkan untuk memakai Edge Function)',
    initialValue: currentKey,
    confirmLabel: 'Simpan',
    obscureText: true,
  );
  if (nextKey == null) return;
  await ref.read(geminiApiKeyProvider.notifier).setApiKey(nextKey);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        nextKey.trim().isEmpty
            ? 'API key lokal dihapus (memakai server Edge Function)'
            : 'Gemini API Key tersimpan di perangkat',
      ),
    ),
  );
}

/// Membuka bottom sheet Notify AI (Gemini) untuk halaman aktif.
Future<void> showAiAssistantSheet({
  required BuildContext context,
  required WidgetRef ref,
  required String pageTitle,
  required EditorState editorState,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AiAssistantSheet(
      hostContext: context,
      hostRef: ref,
      pageTitle: pageTitle,
      editorState: editorState,
    ),
  );
}

class _AiAssistantSheet extends ConsumerStatefulWidget {
  const _AiAssistantSheet({
    required this.hostContext,
    required this.hostRef,
    required this.pageTitle,
    required this.editorState,
  });

  final BuildContext hostContext;
  final WidgetRef hostRef;
  final String pageTitle;
  final EditorState editorState;

  @override
  ConsumerState<_AiAssistantSheet> createState() => _AiAssistantSheetState();
}

class _AiAssistantSheetState extends ConsumerState<_AiAssistantSheet> {
  final _promptController = TextEditingController();
  bool _loading = false;
  String? _error;
  String? _resultText;
  String _targetLanguage = 'Inggris';

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _run(AiAction action) async {
    final contextText = ref
        .read(markdownPortabilityServiceProvider)
        .exportDocument(widget.editorState.document);

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await ref.read(aiServiceProvider).runAction(
            action: action,
            contextText: contextText,
            customPrompt: _promptController.text,
            targetLanguage: _targetLanguage,
          );
      if (!mounted) return;
      setState(() {
        _resultText = res.text;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException ? error.message : error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _insertIntoPage() async {
    final text = _resultText?.trim() ?? '';
    if (text.isEmpty) return;

    final doc = markdownToDocument(text);
    final nodes = doc.root.children.toList();
    if (nodes.isEmpty) return;

    var insertIndex = widget.editorState.document.root.children.length;
    final tx = widget.editorState.transaction;
    for (final node in nodes) {
      tx.insertNode([insertIndex], node);
      insertIndex++;
    }
    await widget.editorState.apply(tx);

    if (!mounted) return;
    Navigator.of(context).pop();
    if (widget.hostContext.mounted) {
      ScaffoldMessenger.of(widget.hostContext).showSnackBar(
        const SnackBar(content: Text('Hasil AI disisipkan ke halaman')),
      );
    }
  }

  Future<void> _createNewPageFromResult() async {
    final text = _resultText?.trim() ?? '';
    if (text.isEmpty) return;

    final parsed = ref.read(markdownPortabilityServiceProvider).parseMarkdown(
          text,
          fallbackTitle: '${widget.pageTitle} (AI)',
        );
    await widget.hostRef.read(workspaceControllerProvider.notifier).createPage(
          title: parsed.title,
          contentJson: parsed.contentJson,
        );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final aiService = ref.watch(aiServiceProvider);
    final quickActions = AiAction.values
        .where((a) => a != AiAction.custom)
        .toList(growable: false);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, color: theme.colorScheme.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Notify AI (Gemini)',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Pengaturan Gemini API',
                    onPressed: () =>
                        showGeminiApiKeyDialog(context: context, ref: ref),
                    icon: const Icon(Icons.key_outlined),
                  ),
                ],
              ),
              if (!aiService.isConfigured) ...[
                const SizedBox(height: AppSpacing.xs),
                Card(
                  color: theme.colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Atur Gemini API Key atau login ke Supabase dengan Edge Function ai-assistant.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              showGeminiApiKeyDialog(context: context, ref: ref),
                          child: const Text('Atur Key'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: quickActions.map((action) {
                  return ActionChip(
                    avatar: Icon(action.icon, size: 16),
                    label: Text(action.label),
                    onPressed: _loading ? null : () => _run(action),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Text(
                    'Bahasa terjemahan:',
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  DropdownButton<String>(
                    value: _targetLanguage,
                    isDense: true,
                    items: const [
                      DropdownMenuItem(value: 'Inggris', child: Text('Inggris')),
                      DropdownMenuItem(
                        value: 'Indonesia',
                        child: Text('Indonesia'),
                      ),
                      DropdownMenuItem(value: 'Jepang', child: Text('Jepang')),
                    ],
                    onChanged: _loading
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _targetLanguage = val);
                            }
                          },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _promptController,
                      enabled: !_loading,
                      decoration: const InputDecoration(
                        labelText: 'Tanya atau beri instruksi AI...',
                        hintText: 'Contoh: Buat outline presentasi dari catatan ini',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _run(AiAction.custom),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  FilledButton(
                    onPressed: _loading ? null : () => _run(AiAction.custom),
                    child: const Text('Kirim'),
                  ),
                ],
              ),
              if (_loading) ...[
                const SizedBox(height: AppSpacing.md),
                const LinearProgressIndicator(),
                const SizedBox(height: AppSpacing.xs),
                const Text('Memproses dengan Gemini...'),
              ],
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              if (_resultText != null && !_loading) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  child: SelectableText(
                    _resultText!,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    FilledButton.icon(
                      onPressed: _insertIntoPage,
                      icon: const Icon(Icons.add_circle_outline, size: 18),
                      label: const Text('Sisipkan ke Halaman'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: _resultText!),
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Hasil AI disalin')),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Salin'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _createNewPageFromResult,
                      icon: const Icon(Icons.note_add_outlined, size: 18),
                      label: const Text('Halaman Baru'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
