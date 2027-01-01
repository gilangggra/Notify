import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/ai/application/synchro_ai_actions.dart';
import 'package:notify/features/ai/application/workspace_qa_service.dart';
import 'package:notify/features/ai/data/workspace_qa_repository.dart';
import 'package:notify/features/ai/domain/workspace_qa_models.dart';
import 'package:notify/features/ai/presentation/widgets/ai_formatted_response.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_task_detail_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_task_detail_modal.dart';

/// Membuka popup Tanya Workspace (AI Q&A berbasis RAG / pgvector).
Future<void> showWorkspaceQaSheet({
  required BuildContext context,
  required WidgetRef ref,
}) {
  return showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: 'Tanya Workspace',
    maxWidth: 520,
    maxHeight: 680,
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
  final _scrollController = ScrollController();
  bool _loading = false;
  bool _indexing = false;
  String? _error;
  String? _statusMessage;
  final List<WorkspaceChatMessage> _messages = [];

  @override
  void dispose() {
    _questionController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  List<PageNode> _buildSynchroVirtualPages({
    required String workspaceId,
    required List<SynchroProjectModel> projects,
    required List<SynchroTaskModel> tasks,
    required List<SynchroMeetingModel> meetings,
  }) {
    String wrapText(String text) => jsonEncode({'insert': text});
    return [
      for (final p in projects)
        PageNode(
          id: 'project:${p.id}',
          workspaceId: workspaceId,
          title: 'Proyek: ${p.title}',
          contentJson: wrapText(
            'Status: ${p.status.label}. Prioritas: ${p.priority.label}. '
            'Progress: ${p.progress}%. Deadline: ${formatSynchroDueDate(p.dueDate)}. '
            'Tags: ${p.tags.join(", ")}. ${p.description}',
          ),
          createdAt: p.createdAt,
          updatedAt: p.updatedAt,
        ),
      for (final t in tasks)
        PageNode(
          id: 'task:${t.id}',
          workspaceId: workspaceId,
          title: 'Task: ${t.title}',
          contentJson: wrapText(
            'Status: ${t.status.label}. Prioritas: ${t.priority.label}. '
            'Progress: ${t.progress}%. Deadline: ${formatSynchroDueDate(t.dueDate)}. '
            'Tags: ${t.tags.join(", ")}. Assignee: ${t.assignees.join(", ")}. ${t.description}',
          ),
          createdAt: t.createdAt,
          updatedAt: t.updatedAt,
        ),
      for (final m in meetings)
        PageNode(
          id: 'meeting:${m.id}',
          workspaceId: workspaceId,
          title: 'Meeting: ${m.title}',
          contentJson: wrapText(
            'Tanggal: ${formatSynchroDueDate(m.meetingDate)} (${m.timeRange}). '
            'Peserta: ${m.participants.join(", ")}.',
          ),
          createdAt: m.createdAt,
          updatedAt: m.createdAt,
        ),
    ];
  }

  Future<void> _openSource(WorkspaceQaSource src) async {
    final hostContext = widget.hostContext;
    final hostRef = widget.hostRef;
    final canEdit = ref.read(activeWorkspaceRoleProvider).canEdit;
    final tasks =
        ref.read(synchroTasksProvider).value ?? const <SynchroTaskModel>[];
    final projects =
        ref.read(synchroProjectsProvider).value ??
            const <SynchroProjectModel>[];
    final meetings =
        ref.read(synchroMeetingsProvider).value ??
            const <SynchroMeetingModel>[];
    final pages = ref.read(activePagesProvider).value ?? const <PageNode>[];

    Navigator.of(context).pop();
    if (!hostContext.mounted) return;

    if (src.pageId.startsWith('task:')) {
      final id = src.pageId.substring(5);
      final task = tasks.where((t) => t.id == id).firstOrNull;
      if (task != null) {
        await openSynchroTaskDetailScreen(hostContext, task);
      }
      return;
    }
    if (src.pageId.startsWith('project:')) {
      final id = src.pageId.substring(8);
      final project = projects.where((p) => p.id == id).firstOrNull;
      if (project != null) {
        await showSynchroProjectDetailModal(
          context: hostContext,
          project: project,
        );
      }
      return;
    }
    if (src.pageId.startsWith('meeting:')) {
      final id = src.pageId.substring(8);
      final meeting = meetings.where((m) => m.id == id).firstOrNull;
      if (meeting != null) {
        await showMeetingDetailPopup(
          context: hostContext,
          ref: hostRef,
          meeting: meeting,
          canEdit: canEdit,
        );
      }
      return;
    }

    final page = pages.where((p) => p.id == src.pageId).firstOrNull;
    if (page != null) {
      hostRef.read(selectedPageIdProvider.notifier).select(page.id);
      final plain = extractPlainTextFromContentJson(page.contentJson);
      await showSynchroPopupDialog<void>(
        context: hostContext,
        barrierLabel: page.title,
        maxWidth: 480,
        maxHeight: 540,
        builder: (dialogContext) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SynchroPopupHeader(
              title: page.title,
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: SelectableText(
                  plain.isEmpty ? '(Catatan kosong)' : plain,
                  style: Theme.of(dialogContext).textTheme.bodyMedium,
                ),
              ),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _ask([String? preset]) async {
    final question = (preset ?? _questionController.text).trim();
    if (question.isEmpty) {
      setState(() => _error = 'Pertanyaan tidak boleh kosong.');
      return;
    }

    final priorHistory = List<WorkspaceChatMessage>.from(_messages);
    _questionController.clear();

    setState(() {
      _messages.add(WorkspaceChatMessage(isUser: true, text: question));
      _loading = true;
      _error = null;
      _statusMessage = null;
    });
    _scrollToBottom();

    try {
      final workspace = await ref.read(activeWorkspaceProvider.future);
      final pages = await ref.read(activePagesProvider.future);
      final projects =
          ref.read(synchroProjectsProvider).value ??
              const <SynchroProjectModel>[];
      final tasks =
          ref.read(synchroTasksProvider).value ?? const <SynchroTaskModel>[];
      final meetings =
          ref.read(synchroMeetingsProvider).value ??
              const <SynchroMeetingModel>[];
      final combinedContext = [
        ...pages,
        ..._buildSynchroVirtualPages(
          workspaceId: workspace.id,
          projects: projects,
          tasks: tasks,
          meetings: meetings,
        ),
      ];
      final contextualQuestion = buildMultiTurnQuestionPrompt(
        question: question,
        history: priorHistory,
      );
      final res = await ref.read(workspaceQaServiceProvider).ask(
            workspaceId: workspace.id,
            question: contextualQuestion,
            localPages: combinedContext,
          );
      if (!mounted) return;
      setState(() {
        _messages.add(
          WorkspaceChatMessage(
            isUser: false,
            text: res.answer,
            sources: res.sources,
          ),
        );
        _loading = false;
      });
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException ? error.message : error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _generateWeeklyDigest() async {
    setState(() {
      _messages.add(
        const WorkspaceChatMessage(
          isUser: true,
          text: 'Buat ringkasan progress mingguan workspace ini.',
        ),
      );
      _loading = true;
      _error = null;
      _statusMessage = null;
    });
    _scrollToBottom();

    try {
      final projects =
          ref.read(synchroProjectsProvider).value ??
              const <SynchroProjectModel>[];
      final tasks =
          ref.read(synchroTasksProvider).value ?? const <SynchroTaskModel>[];
      final meetings =
          ref.read(synchroMeetingsProvider).value ??
              const <SynchroMeetingModel>[];
      final summary =
          await ref.read(synchroAiActionServiceProvider).generateWeeklySummary(
                projects: projects,
                tasks: tasks,
                meetings: meetings,
              );
      if (!mounted) return;
      setState(() {
        _messages.add(WorkspaceChatMessage(isUser: false, text: summary));
        _loading = false;
      });
      _scrollToBottom();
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
      final pages = await ref.read(activePagesProvider.future);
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
    ref.watch(activePagesProvider);
    final busy = _loading || _indexing;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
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
                if (_messages.isNotEmpty)
                  IconButton(
                    tooltip: 'Reset Percakapan',
                    onPressed: busy
                        ? null
                        : () => setState(() {
                              _messages.clear();
                              _error = null;
                            }),
                    icon: const Icon(Icons.delete_sweep_outlined),
                  ),
                if (qaService.isCloudIndexSupported)
                  IconButton(
                    tooltip: 'Indeks Catatan ke Cloud (pgvector)',
                    onPressed: busy ? null : _indexWorkspace,
                    icon: const Icon(Icons.cloud_upload_outlined),
                  ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                controller: _scrollController,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
                                  'Masuk ke akun Notify untuk menggunakan Tanya Workspace AI.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color:
                                        theme.colorScheme.onSecondaryContainer,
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
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.insights_rounded, size: 16),
                          label: const Text('Ringkasan Mingguan'),
                          onPressed: busy ? null : _generateWeeklyDigest,
                        ),
                        ActionChip(
                          label: const Text('Ringkasan proyek'),
                          onPressed: busy
                              ? null
                              : () => _ask('Apa ringkasan proyek di catatan?'),
                        ),
                        ActionChip(
                          label: const Text('Daftar tugas'),
                          onPressed: busy
                              ? null
                              : () => _ask(
                                    'Apa saja action items atau tugas yang tercatat?',
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (_messages.isNotEmpty) ...[
                      for (final msg in _messages) ...[
                        Align(
                          alignment: msg.isUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            constraints: BoxConstraints(
                              maxWidth: msg.isUser ? 340 : 480,
                            ),
                            decoration: BoxDecoration(
                              color: msg.isUser
                                  ? theme.colorScheme.primaryContainer
                                  : theme.colorScheme.surfaceContainerHighest
                                      .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              border: Border.all(
                                color: msg.isUser
                                    ? theme.colorScheme.primary
                                        .withValues(alpha: 0.25)
                                    : theme.colorScheme.outlineVariant,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!msg.isUser) ...[
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.auto_awesome,
                                        size: 14,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Notify AI',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: theme.colorScheme.primary,
                                        ),
                                      ),
                                      const Spacer(),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(6),
                                        onTap: () async {
                                          await Clipboard.setData(
                                            ClipboardData(text: msg.text),
                                          );
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content:
                                                  Text('Jawaban AI disalin'),
                                            ),
                                          );
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.copy_rounded,
                                                size: 13,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                'Salin',
                                                style: theme
                                                    .textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  AiFormattedResponse(text: msg.text),
                                ] else
                                  SelectableText(
                                    msg.text,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color:
                                          theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                if (!msg.isUser && msg.sources.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    'Sumber Catatan:',
                                    style:
                                        theme.textTheme.labelMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  ...msg.sources.map(
                                    (src) => Card(
                                      margin: const EdgeInsets.only(
                                        bottom: AppSpacing.xs,
                                      ),
                                      child: ListTile(
                                        dense: true,
                                        leading: const Icon(
                                          Icons.description_outlined,
                                          size: 18,
                                        ),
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
                                        trailing: const Icon(
                                          Icons.open_in_new,
                                          size: 16,
                                        ),
                                        onTap: () => _openSource(src),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                    if (busy) ...[
                      const SizedBox(height: AppSpacing.xs),
                      const LinearProgressIndicator(),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _indexing
                            ? 'Mengindeks catatan ke pgvector...'
                            : 'Mencari catatan & merangkum jawaban...',
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (_statusMessage != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _statusMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _questionController,
                    enabled: !busy,
                    decoration: InputDecoration(
                      hintText: _messages.isEmpty
                          ? 'Tanya tentang catatan di workspace...'
                          : 'Tanya lanjutan...',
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
          ],
        ),
      ),
    );
  }
}
