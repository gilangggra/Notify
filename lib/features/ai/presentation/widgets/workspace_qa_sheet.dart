import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/ai/application/workspace_qa_service.dart';
import 'package:notify/features/ai/domain/workspace_qa_models.dart';
import 'package:notify/features/ai/presentation/widgets/ai_assistant_sheet.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';

/// Membuka bottom sheet Tanya Workspace (AI Q&A berbasis RAG / pgvector).
Future<void> showWorkspaceQaSheet({
  required BuildContext context,
  required WidgetRef ref,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _WorkspaceQaSheet(
      hostContext: context,
      hostRef: ref,
    ),
  );
}

class _WorkspaceQaSheet extends ConsumerStatefulWidget {
  const _WorkspaceQaSheet({
    required this.hostContext,
    required this.hostRef,
  });

  final BuildContext hostContext;
  final WidgetRef hostRef;

  @override
  ConsumerState<_WorkspaceQaSheet> createState() => _WorkspaceQaSheetState();
}

class _WorkspaceQaSheetState extends ConsumerState<_WorkspaceQaSheet> {
  final _questionController = TextEditingController();
  bool _loading = false;
  bool _indexing = false;
  String? _error;
  String? _statusMessage;
  WorkspaceQaAnswer? _answer;

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _ask([String? preset]) async {
    final question = (preset ?? _questionController.text).trim();
    if (preset != null) {
      _questionController.text = preset;
    }

    setState(() {
      _loading = true;
      _error = null;
      _statusMessage = null;
    });

    try {
      final workspace = await ref.read(activeWorkspaceProvider.future);
      final pages = ref.read(activePagesProvider).value ?? const <PageNode>[];
      final res = await ref.read(workspaceQaServiceProvider).ask(
            workspaceId: workspace.id,
            question: question,
            localPages: pages,
          );
      if (!mounted) return;
      setState(() {
        _answer = res;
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

  Future<void> _indexWorkspace() async {
    setState(() {
      _indexing = true;
      _error = null;
      _statusMessage = null;
    });
    try {
      final workspace = await ref.read(activeWorkspaceProvider.future);
      final pages = ref.read(activePagesProvider).value ?? const <PageNode>[];
      final chunks = await ref.read(workspaceQaServiceProvider).indexWorkspace(
            workspaceId: workspace.id,
            pages: pages,
          );
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Berhasil mengindeks $chunks bagian catatan ke pgvector.';
        _indexing = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException ? error.message : error.toString();
        _indexing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qaService = ref.watch(workspaceQaServiceProvider);
    final busy = _loading || _indexing;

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
                  Icon(
                    Icons.question_answer_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Tanya Workspace (AI Q&A)',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  if (qaService.isCloudIndexSupported)
                    IconButton(
                      tooltip: 'Indeks Catatan ke Cloud (pgvector)',
                      onPressed: busy ? null : _indexWorkspace,
                      icon: const Icon(Icons.cloud_upload_outlined),
                    ),
                  IconButton(
                    tooltip: 'Pengaturan Gemini API',
                    onPressed: () =>
                        showGeminiApiKeyDialog(context: context, ref: ref),
                    icon: const Icon(Icons.key_outlined),
                  ),
                ],
              ),
              if (!qaService.isConfigured) ...[
                const SizedBox(height: AppSpacing.xs),
                Card(
                  color: theme.colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Atur Gemini API Key atau login Supabase dengan Edge Function workspace-qa.',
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
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  ActionChip(
                    label: const Text('Ringkasan proyek'),
                    onPressed:
                        busy ? null : () => _ask('Apa ringkasan proyek di catatan?'),
                  ),
                  ActionChip(
                    label: const Text('Daftar tugas'),
                    onPressed: busy
                        ? null
                        : () => _ask('Apa saja action items atau tugas yang tercatat?'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _questionController,
                      enabled: !busy,
                      decoration: const InputDecoration(
                        labelText: 'Tanya tentang catatan di workspace...',
                        hintText: 'Contoh: Kapan deadline peluncuran?',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _ask(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  FilledButton(
                    onPressed: busy ? null : () => _ask(),
                    child: const Text('Tanya'),
                  ),
                ],
              ),
              if (busy) ...[
                const SizedBox(height: AppSpacing.md),
                const LinearProgressIndicator(),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _indexing
                      ? 'Mengindeks catatan ke pgvector...'
                      : 'Mencari catatan & merangkum jawaban...',
                ),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _statusMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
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
              if (_answer != null && !busy) ...[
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
                    _answer!.answer,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                if (_answer!.sources.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Sumber Catatan:',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  ..._answer!.sources.map(
                    (src) => Card(
                      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: ListTile(
                        dense: true,
                        leading: const Icon(Icons.description_outlined, size: 18),
                        title: Text(
                          src.pageTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          src.excerpt,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.open_in_new, size: 16),
                        onTap: () {
                          widget.hostRef
                              .read(selectedDatabaseIdProvider.notifier)
                              .select(null);
                          widget.hostRef
                              .read(selectedPageIdProvider.notifier)
                              .select(src.pageId);
                          Navigator.of(context).pop();
                        },
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
