import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/workspace_drawer.dart';

/// Layar utama Workspace mobile (sidebar tree halaman + preview halaman aktif).
class WorkspaceHomeScreen extends ConsumerWidget {
  const WorkspaceHomeScreen({super.key});

  Future<void> _showRenameDialog(
    BuildContext context,
    WidgetRef ref,
    PageNode page,
  ) async {
    final controller = TextEditingController(text: page.title);
    final newTitle = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ganti Nama Halaman'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Judul halaman',
          ),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (newTitle != null) {
      await ref.read(workspaceControllerProvider.notifier).renamePage(
            pageId: page.id,
            title: newTitle,
          );
    }
  }

  void _showTrashSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final archivedAsync = ref.watch(archivedPagesProvider);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Trash',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  archivedAsync.when(
                    data: (pages) {
                      if (pages.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                          child: Text('Trash kosong.'),
                        );
                      }
                      return Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: pages.length,
                          itemBuilder: (context, index) {
                            final page = pages[index];
                            return ListTile(
                              leading: const Icon(Icons.description_outlined),
                              title: Text(page.title),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Pulihkan',
                                    onPressed: () {
                                      ref
                                          .read(workspaceControllerProvider
                                              .notifier)
                                          .restoreFromTrash(page.id);
                                    },
                                    icon: const Icon(Icons.restore_outlined),
                                  ),
                                  IconButton(
                                    tooltip: 'Hapus permanen',
                                    onPressed: () {
                                      ref
                                          .read(workspaceControllerProvider
                                              .notifier)
                                          .deletePermanently(page.id);
                                    },
                                    icon: const Icon(Icons.delete_forever_outlined),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      );
                    },
                    loading: () => const Center(
                      child: CircularProgressIndicator(),
                    ),
                    error: (error, _) => Text('Gagal memuat Trash: $error'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final selectedPage = ref.watch(selectedPageProvider);
    final pagesAsync = ref.watch(activePagesProvider);
    final controllerState = ref.watch(workspaceControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(selectedPage?.title ?? 'Notify Workspace'),
        actions: [
          if (selectedPage != null)
            IconButton(
              tooltip: 'Ganti nama',
              onPressed: () => _showRenameDialog(context, ref, selectedPage),
              icon: const Icon(Icons.edit_outlined),
            ),
          if (SupabaseConfig.isConfigured)
            IconButton(
              tooltip: 'Sinkronkan',
              onPressed: controllerState.isLoading
                  ? null
                  : () => ref.read(workspaceControllerProvider.notifier).sync(),
              icon: const Icon(Icons.sync_outlined),
            )
          else
            IconButton(
              tooltip: 'Auth',
              onPressed: () => context.go('/login'),
              icon: const Icon(Icons.login_outlined),
            ),
        ],
      ),
      drawer: WorkspaceDrawer(
        onRenamePage: (page) => _showRenameDialog(context, ref, page),
        onOpenTrash: () => _showTrashSheet(context, ref),
      ),
      body: SafeArea(
        child: pagesAsync.when(
          data: (pages) {
            if (pages.isEmpty || selectedPage == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.note_alt_outlined,
                        size: 56,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Mulai Workspace Anda',
                        style: theme.textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Buat halaman pertama untuk mulai mencatat dengan '
                        'struktur nested pages.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      FilledButton.icon(
                        onPressed: () {
                          ref
                              .read(workspaceControllerProvider.notifier)
                              .createPage();
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Buat Halaman Pertama'),
                      ),
                    ],
                  ),
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          selectedPage.title,
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                      Chip(
                        avatar: Icon(
                          selectedPage.isSynced
                              ? Icons.cloud_done_outlined
                              : Icons.cloud_off_outlined,
                          size: 16,
                        ),
                        label: Text(
                          selectedPage.isSynced ? 'Synced' : 'Lokal',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Expanded(
                    child: Card(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            'Editor blok (AppFlowyEditor) untuk halaman '
                            '"${selectedPage.title}" akan dihubungkan di Step 5.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Text('Gagal memuat workspace: $error'),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          ref.read(workspaceControllerProvider.notifier).createPage();
        },
        icon: const Icon(Icons.add),
        label: const Text('Halaman Baru'),
      ),
    );
  }
}
