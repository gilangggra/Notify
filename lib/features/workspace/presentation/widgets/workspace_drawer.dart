import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/presentation/controllers/auth_controller.dart';
import 'package:notify/features/workspace/application/workspace_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/page_tree_tile.dart';

/// Drawer sidebar mobile untuk navigasi workspace, pencarian, dan trash.
class WorkspaceDrawer extends ConsumerWidget {
  const WorkspaceDrawer({
    super.key,
    required this.onRenamePage,
    required this.onOpenTrash,
  });

  final ValueChanged<PageNode> onRenamePage;
  final VoidCallback onOpenTrash;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final workspaceAsync = ref.watch(activeWorkspaceProvider);
    final pagesAsync = ref.watch(activePagesProvider);
    final archivedCount =
        ref.watch(archivedPagesProvider).value?.length ?? 0;
    final selectedPage = ref.watch(selectedPageProvider);
    final searchQuery = ref.watch(workspaceSearchQueryProvider);
    final workspaceService = ref.watch(workspaceServiceProvider);
    final currentUser = ref.watch(currentUserProvider);

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.workspaces_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: workspaceAsync.when(
                      data: (ws) => Text(
                        ws.name,
                        style: theme.textTheme.titleLarge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      loading: () => const Text('Memuat workspace...'),
                      error: (_, _) => const Text('Workspace'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Halaman baru',
                    onPressed: () async {
                      await ref
                          .read(workspaceControllerProvider.notifier)
                          .createPage();
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.note_add_outlined),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: TextField(
                onChanged: (value) {
                  ref
                      .read(workspaceSearchQueryProvider.notifier)
                      .setQuery(value);
                },
                decoration: const InputDecoration(
                  hintText: 'Cari halaman...',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Divider(height: 1),
            Expanded(
              child: pagesAsync.when(
                data: (pages) {
                  final filtered =
                      workspaceService.searchPages(pages, searchQuery);
                  if (filtered.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Text(
                          searchQuery.isEmpty
                              ? 'Belum ada halaman.\nKetuk + untuk membuat.'
                              : 'Halaman tidak ditemukan.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  }

                  final tree = searchQuery.trim().isNotEmpty
                      ? filtered
                          .map((p) => PageTreeEntry(page: p))
                          .toList()
                      : workspaceService.buildPageTree(filtered);

                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                    itemCount: tree.length,
                    itemBuilder: (context, index) {
                      return PageTreeTile(
                        entry: tree[index],
                        selectedPageId: selectedPage?.id,
                        onSelectPage: (page) {
                          ref
                              .read(selectedPageIdProvider.notifier)
                              .select(page.id);
                          Navigator.of(context).pop();
                        },
                        onCreateSubPage: (parent) async {
                          await ref
                              .read(workspaceControllerProvider.notifier)
                              .createPage(parentId: parent.id);
                        },
                        onRenamePage: onRenamePage,
                        onArchivePage: (page) {
                          ref
                              .read(workspaceControllerProvider.notifier)
                              .moveToTrash(page.id);
                        },
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(
                  child: Text('Gagal memuat halaman: $error'),
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Trash'),
              trailing: archivedCount > 0 ? Text('$archivedCount') : null,
              onTap: () {
                Navigator.of(context).pop();
                onOpenTrash();
              },
            ),
            if (currentUser != null)
              ListTile(
                leading: const Icon(Icons.logout_outlined),
                title: Text(
                  currentUser.displayName ?? currentUser.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: const Text('Keluar'),
                onTap: () {
                  Navigator.of(context).pop();
                  ref.read(authControllerProvider.notifier).signOut();
                },
              ),
          ],
        ),
      ),
    );
  }
}
