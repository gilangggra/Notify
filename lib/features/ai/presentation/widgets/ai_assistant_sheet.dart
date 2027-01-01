import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/ai/application/ai_service.dart';
import 'package:notify/features/ai/domain/ai_models.dart';
import 'package:notify/features/ai/presentation/widgets/ai_formatted_response.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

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

/// Membuka popup Notify AI (Gemini) untuk membantu tugas, ringkasan, & ide.
Future<void> showAiAssistantSheet({
  required BuildContext context,
  required WidgetRef ref,
  String contextTitle = 'Workspace Synchro',
  String contextText = '',
  ValueChanged<String>? onApplyResult,
}) {
  return showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: 'Notify AI',
    maxWidth: 520,
    maxHeight: 680,
    builder: (_) => _AiAssistantSheet(
      hostContext: context,
      hostRef: ref,
      contextTitle: contextTitle,
      contextText: contextText,
      onApplyResult: onApplyResult,
    ),
  );
}

class _AiAssistantSheet extends ConsumerStatefulWidget {
  const _AiAssistantSheet({
    required this.hostContext,
    required this.hostRef,
    required this.contextTitle,
    required this.contextText,
    this.onApplyResult,
  });

  final BuildContext hostContext;
  final WidgetRef hostRef;
  final String contextTitle;
  final String contextText;
  final ValueChanged<String>? onApplyResult;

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
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await ref.read(aiServiceProvider).runAction(
            action: action,
            contextText: widget.contextText.isNotEmpty
                ? widget.contextText
                : widget.contextTitle,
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

  Future<void> _createTaskFromResult() async {
    final text = _resultText?.trim() ?? '';
    if (text.isEmpty) return;
    final ws = await widget.hostRef.read(activeWorkspaceProvider.future);
    final actorName = widget.hostRef.read(synchroActorNameProvider);
    await widget.hostRef.read(synchroRepositoryProvider).createTask(
          workspaceId: ws.id,
          title: '${widget.contextTitle} (AI)',
          description: text,
          actorName: actorName,
        );
    if (!mounted) return;
    Navigator.of(context).pop();
    if (widget.hostContext.mounted) {
      ScaffoldMessenger.of(widget.hostContext).showSnackBar(
        const SnackBar(content: Text('Tugas baru dibuat dari hasil AI')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final aiService = ref.watch(aiServiceProvider);
    final canEdit = ref.watch(activeWorkspaceRoleProvider).canEdit;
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
                      'Notify AI',
                      style: theme.textTheme.titleLarge,
                    ),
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
                            'Masuk ke akun Notify untuk menggunakan fitur AI.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            if (widget.hostContext.mounted) {
                              widget.hostContext.go('/login');
                            }
                          },
                          child: const Text('Masuk'),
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
                    dropdownColor: AppTheme.cardBackgroundOf(context),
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
                        hintText: 'Tanya atau beri instruksi AI...',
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
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 14,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Hasil Notify AI',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AiFormattedResponse(text: _resultText!),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (widget.onApplyResult != null)
                      FilledButton.icon(
                        onPressed: () {
                          widget.onApplyResult!(_resultText!.trim());
                          Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Terapkan'),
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
                    if (canEdit)
                      OutlinedButton.icon(
                        onPressed: _createTaskFromResult,
                        icon: const Icon(Icons.add_task_outlined, size: 18),
                        label: const Text('Buat Task'),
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
