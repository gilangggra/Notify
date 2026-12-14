import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/editor/data/editor_repository.dart';
import 'package:notify/features/editor/presentation/controllers/editor_controller.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Bottom sheet untuk melihat, menambah, menyelesaikan, dan menghapus komentar halaman.
class PageCommentsSheet extends ConsumerStatefulWidget {
  const PageCommentsSheet({
    super.key,
    required this.pageId,
    required this.pageTitle,
  });

  final String pageId;
  final String pageTitle;

  @override
  ConsumerState<PageCommentsSheet> createState() => _PageCommentsSheetState();
}

class _PageCommentsSheetState extends ConsumerState<PageCommentsSheet> {
  final _commentController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _errorText = null);
    try {
      await ref.read(editorControllerProvider.notifier).addComment(
            pageId: widget.pageId,
            content: _commentController.text,
          );
      _commentController.clear();
    } on FormatException catch (e) {
      setState(() => _errorText = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final commentsAsync = ref.watch(pageCommentsProvider(widget.pageId));
    final canEdit = ref.watch(activeWorkspaceRoleProvider).canEdit;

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
              Text(
                'Komentar: ${widget.pageTitle}',
                style: theme.textTheme.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.sm),
              commentsAsync.when(
                data: (comments) {
                  if (comments.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                      child: Text('Belum ada komentar pada halaman ini.'),
                    );
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: comments.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final comment = comments[index];
                      return Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      comment.authorEmail,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (comment.isResolved)
                                    const Chip(
                                      label: Text('Selesai'),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  if (canEdit) ...[
                                    IconButton(
                                      tooltip: comment.isResolved
                                          ? 'Buka kembali'
                                          : 'Tandai selesai',
                                      onPressed: () {
                                        ref
                                            .read(editorControllerProvider
                                                .notifier)
                                            .toggleCommentResolved(
                                              commentId: comment.id,
                                              isResolved: !comment.isResolved,
                                            );
                                      },
                                      icon: Icon(
                                        comment.isResolved
                                            ? Icons.check_circle
                                            : Icons.check_circle_outline,
                                        size: 18,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Hapus komentar',
                                      onPressed: () {
                                        ref
                                            .read(editorControllerProvider
                                                .notifier)
                                            .deleteComment(comment.id);
                                      },
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                comment.content,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  decoration: comment.isResolved
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Text('Gagal memuat komentar: $error'),
              ),
              if (canEdit) ...[
                const SizedBox(height: AppSpacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _commentController,
                        decoration: InputDecoration(
                          labelText: 'Tulis komentar',
                          hintText: 'Tambahkan catatan diskusi...',
                          errorText: _errorText,
                        ),
                        onSubmitted: (_) => _submit(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(
                      onPressed: _submit,
                      child: const Text('Kirim'),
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
