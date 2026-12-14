import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/editor/data/editor_repository.dart';
import 'package:notify/features/editor/domain/editor_models.dart';
import 'package:notify/features/editor/presentation/controllers/editor_controller.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Bottom sheet untuk melihat, menyimpan snapshot, dan memulihkan riwayat versi halaman.
class PageVersionsSheet extends ConsumerWidget {
  const PageVersionsSheet({
    super.key,
    required this.pageId,
    required this.pageTitle,
    required this.editorState,
    required this.onRestored,
  });

  final String pageId;
  final String pageTitle;
  final EditorState editorState;
  final ValueChanged<PageVersionModel> onRestored;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final versionsAsync = ref.watch(pageVersionsProvider(pageId));
    final canEdit = ref.watch(activeWorkspaceRoleProvider).canEdit;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Riwayat Versi',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  if (canEdit)
                    FilledButton.icon(
                      onPressed: () async {
                        await ref
                            .read(editorControllerProvider.notifier)
                            .saveSnapshot(
                              pageId: pageId,
                              title: pageTitle,
                              editorState: editorState,
                            );
                      },
                      icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                      label: const Text('Simpan Versi'),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              versionsAsync.when(
                data: (versions) {
                  if (versions.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                      child: Text(
                        'Belum ada riwayat versi tersimpan. Ketuk "Simpan Versi" '
                        'untuk membuat snapshot.',
                      ),
                    );
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: versions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final version = versions[index];
                      final localTime = version.createdAt.toLocal();
                      final timestamp =
                          '${localTime.year}-${localTime.month.toString().padLeft(2, '0')}-${localTime.day.toString().padLeft(2, '0')} '
                          '${localTime.hour.toString().padLeft(2, '0')}:${localTime.minute.toString().padLeft(2, '0')}';

                      return Card(
                        margin: EdgeInsets.zero,
                        child: ListTile(
                          leading: const Icon(Icons.history),
                          title: Text(version.title),
                          subtitle: Text(
                            '$timestamp • ${version.createdByEmail}',
                          ),
                          trailing: canEdit
                              ? TextButton(
                                  onPressed: () async {
                                    await ref
                                        .read(editorControllerProvider.notifier)
                                        .restoreVersion(version);
                                    if (!context.mounted) return;
                                    onRestored(version);
                                    Navigator.of(context).pop();
                                  },
                                  child: const Text('Pulihkan'),
                                )
                              : null,
                        ),
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Text('Gagal memuat riwayat versi: $error'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
