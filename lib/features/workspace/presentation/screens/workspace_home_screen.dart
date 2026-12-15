import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/realtime_sync_service.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/portability_sheet.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/ai/presentation/widgets/ai_assistant_sheet.dart';
import 'package:notify/features/ai/presentation/widgets/workspace_qa_sheet.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/database/presentation/screens/database_view_screen.dart';
import 'package:notify/features/editor/presentation/widgets/page_editor_view.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/global_search_sheet.dart';
import 'package:notify/features/workspace/presentation/widgets/page_template_sheet.dart';
import 'package:notify/features/workspace/presentation/widgets/workspace_drawer.dart';

/// Layar utama Workspace mobile (sidebar tree halaman + preview halaman aktif).
class WorkspaceHomeScreen extends ConsumerWidget {
  const WorkspaceHomeScreen({super.key});

  Future<void> _showRenameDialog(
    BuildContext context,
    WidgetRef ref,
    PageNode page,
  ) async {
    final newTitle = await showTextPromptDialog(
      context: context,
      title: 'Ganti Nama Halaman',
      labelText: 'Judul halaman',
      initialValue: page.title,
    );

    if (newTitle != null) {
      await ref.read(workspaceControllerProvider.notifier).renamePage(
            pageId: page.id,
            title: newTitle,
          );
    }
  }

  Future<void> _showRenameDatabaseDialog(
    BuildContext context,
    WidgetRef ref,
    DatabaseModel database,
  ) async {
    final newTitle = await showTextPromptDialog(
      context: context,
      title: 'Ganti Nama Database',
      labelText: 'Nama database',
      initialValue: database.title,
    );

    if (newTitle != null) {
      await ref.read(databaseControllerProvider.notifier).renameDatabase(
            databaseId: database.id,
            title: newTitle,
          );
    }
  }

  void _showPresenceSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final members = ref.watch(workspacePresenceProvider);
          final pages = ref.watch(activePagesProvider).value ?? const [];
          final pageTitles = {for (final p in pages) p.id: p.title};

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Anggota Online (${members.length})',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (members.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                      child: Text('Belum ada anggota lain yang aktif.'),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: members.length,
                        itemBuilder: (context, index) {
                          final member = members[index];
                          final pageTitle = member.pageId == null
                              ? null
                              : pageTitles[member.pageId];
                          return ListTile(
                            leading: CircleAvatar(
                              child: Text(member.initials),
                            ),
                            title: Text(member.email),
                            subtitle: Text(
                              pageTitle != null
                                  ? 'Sedang membuka: $pageTitle'
                                  : 'Aktif di workspace',
                            ),
                            trailing: const Icon(
                              Icons.circle,
                              size: 10,
                              color: Colors.green,
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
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
    final role = ref.watch(activeWorkspaceRoleProvider);
    final selectedDatabase = ref.watch(selectedDatabaseProvider);
    final selectedPage = ref.watch(selectedPageProvider);
    final pagesAsync = ref.watch(activePagesProvider);
    final controllerState = ref.watch(workspaceControllerProvider);
    final realtimeState = ref.watch(realtimeSyncCoordinatorProvider);
    final favoriteIds = ref.watch(favoritePageIdsProvider);
    final isFavorite =
        selectedPage != null && favoriteIds.contains(selectedPage.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          selectedDatabase?.title ?? selectedPage?.title ?? 'Notify Workspace',
        ),
        actions: [
          if (realtimeState.isConnected ||
              realtimeState.onlineMembers.isNotEmpty)
            _WorkspacePresenceButton(
              state: realtimeState,
              onPressed: () => _showPresenceSheet(context, ref),
            ),
          IconButton(
            tooltip: 'Pencarian cepat',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            onPressed: () => showGlobalSearchSheet(context: context, ref: ref),
            icon: const Icon(Icons.search),
          ),
          IconButton(
            tooltip: 'Tanya Workspace',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            onPressed: () => showWorkspaceQaSheet(context: context, ref: ref),
            icon: const Icon(Icons.question_answer_outlined),
          ),
          if (selectedDatabase == null && selectedPage != null)
            IconButton(
              tooltip: isFavorite ? 'Hapus dari favorit' : 'Tambah ke favorit',
              visualDensity: VisualDensity.compact,
              onPressed: () => ref
                  .read(favoritePageIdsProvider.notifier)
                  .toggle(selectedPage.id),
              icon: Icon(
                isFavorite ? Icons.star : Icons.star_border,
                color: isFavorite ? Colors.amber : null,
              ),
            ),
          if (role.canEdit && selectedDatabase != null)
            IconButton(
              tooltip: 'Ganti nama database',
              visualDensity: VisualDensity.compact,
              onPressed: () =>
                  _showRenameDatabaseDialog(context, ref, selectedDatabase),
              icon: const Icon(Icons.edit_outlined),
            )
          else if (role.canEdit && selectedPage != null)
            IconButton(
              tooltip: 'Ganti nama',
              visualDensity: VisualDensity.compact,
              onPressed: () => _showRenameDialog(context, ref, selectedPage),
              icon: const Icon(Icons.edit_outlined),
            ),
          if (selectedDatabase != null || selectedPage != null || role.canEdit)
            IconButton(
              tooltip: 'Import / Export',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                if (selectedDatabase != null) {
                  showDatabasePortabilitySheet(
                    context: context,
                    ref: ref,
                    database: selectedDatabase,
                    canEdit: role.canEdit,
                  );
                } else {
                  showPagePortabilitySheet(
                    context: context,
                    ref: ref,
                    page: selectedPage,
                    canEdit: role.canEdit,
                  );
                }
              },
              icon: const Icon(Icons.import_export),
            ),
          if (SupabaseConfig.isConfigured)
            IconButton(
              tooltip: 'Sinkronkan',
              visualDensity: VisualDensity.compact,
              onPressed: controllerState.isLoading
                  ? null
                  : () => ref.read(workspaceControllerProvider.notifier).sync(),
              icon: const Icon(Icons.sync_outlined),
            )
          else
            IconButton(
              tooltip: 'Auth',
              visualDensity: VisualDensity.compact,
              onPressed: () => context.go('/login'),
              icon: const Icon(Icons.login_outlined),
            ),
        ],
      ),
      drawer: WorkspaceDrawer(
        onRenamePage: (page) => _showRenameDialog(context, ref, page),
        onOpenTrash: () => _showTrashSheet(context, ref),
        onOpenImport: () => showWorkspaceImportSheet(context: context, ref: ref),
        onOpenTemplates: () =>
            showPageTemplatePickerSheet(context: context, ref: ref),
        onOpenAiSettings: () => showGeminiApiKeyDialog(context: context, ref: ref),
      ),
      body: SafeArea(
        child: selectedDatabase != null
            ? DatabaseViewScreen(
                key: ValueKey(selectedDatabase.id),
                database: selectedDatabase,
              )
            : pagesAsync.when(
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
                        role.canEdit
                            ? 'Buat halaman pertama untuk mulai mencatat dengan '
                                'struktur nested pages.'
                            : 'Belum ada halaman yang tersedia di workspace ini.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      if (role.canEdit) ...[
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
                        const SizedBox(height: AppSpacing.sm),
                        OutlinedButton.icon(
                          onPressed: () => showPageTemplatePickerSheet(
                            context: context,
                            ref: ref,
                          ),
                          icon: const Icon(Icons.auto_awesome_mosaic_outlined),
                          label: const Text('Dari Template'),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }

            return PageEditorView(
              key: ValueKey(selectedPage.id),
              page: selectedPage,
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Text('Gagal memuat workspace: $error'),
          ),
        ),
      ),
      floatingActionButton: (selectedDatabase != null || !role.canEdit)
          ? null
          : FloatingActionButton.extended(
              onPressed: () {
                ref.read(workspaceControllerProvider.notifier).createPage();
              },
              icon: const Icon(Icons.add),
              label: const Text('Halaman Baru'),
            ),
    );
  }
}

class _WorkspacePresenceButton extends StatelessWidget {
  const _WorkspacePresenceButton({
    required this.state,
    required this.onPressed,
  });

  final RealtimeState state;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final count = state.onlineMembers.length;
    final label = count > 0 ? '$count online' : 'Live';
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(
        Icons.circle,
        size: 10,
        color: state.isConnected ? Colors.green : Colors.amber,
      ),
      label: Text(label),
    );
  }
}
