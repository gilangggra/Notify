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
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/presentation/controllers/auth_controller.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/database/presentation/screens/database_view_screen.dart';
import 'package:notify/features/editor/presentation/widgets/page_editor_view.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/global_search_sheet.dart';
import 'package:notify/features/workspace/presentation/widgets/home_dashboard_view.dart';
import 'package:notify/features/workspace/presentation/widgets/page_template_sheet.dart';
import 'package:notify/features/workspace/presentation/widgets/workspace_drawer.dart';

/// Layar utama Workspace mobile dengan 4 tab (Home, Pages, Databases, Settings)
/// dan tombol aksi `+` di tengah Bottom Navigation Bar.
class WorkspaceHomeScreen extends ConsumerStatefulWidget {
  const WorkspaceHomeScreen({super.key});

  @override
  ConsumerState<WorkspaceHomeScreen> createState() =>
      _WorkspaceHomeScreenState();
}

class _WorkspaceHomeScreenState extends ConsumerState<WorkspaceHomeScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  Future<void> _showRenameDialog(PageNode page) async {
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

  Future<void> _showRenameDatabaseDialog(DatabaseModel database) async {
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

  void _showPresenceSheet() {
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

  void _showTrashSheet() {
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

  void _showQuickCreateSheet() {
    final role = ref.read(activeWorkspaceRoleProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Buat Baru',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              if (role.canEdit) ...[
                ListTile(
                  leading: const Icon(Icons.note_add_outlined),
                  title: const Text('Halaman Baru'),
                  subtitle: const Text('Mulai catatan kosong di block editor'),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await ref
                        .read(workspaceControllerProvider.notifier)
                        .createPage();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.auto_awesome_mosaic_outlined),
                  title: const Text('Dari Template'),
                  subtitle: const Text('Catatan Rapat, Brief Proyek, Review'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    showPageTemplatePickerSheet(context: context, ref: ref);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.table_chart_outlined),
                  title: const Text('Database Baru'),
                  subtitle: const Text('Table, Kanban Board & Calendar'),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await ref
                        .read(databaseControllerProvider.notifier)
                        .createDatabase();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.upload_file_outlined),
                  title: const Text('Import (.md / .csv)'),
                  subtitle: const Text('Impor file Markdown atau CSV'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    showWorkspaceImportSheet(context: context, ref: ref);
                  },
                ),
              ] else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Text(
                    'Mode Viewer (read-only): Anda tidak memiliki izin menambah konten baru.',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeTab = ref.watch(activeWorkspaceTabProvider);
    final role = ref.watch(activeWorkspaceRoleProvider);
    final selectedDatabase = ref.watch(selectedDatabaseProvider);
    final selectedPage = ref.watch(selectedPageProvider);
    final pagesAsync = ref.watch(activePagesProvider);
    final controllerState = ref.watch(workspaceControllerProvider);
    final realtimeState = ref.watch(realtimeSyncCoordinatorProvider);
    final favoriteIds = ref.watch(favoritePageIdsProvider);
    final isFavorite =
        selectedPage != null && favoriteIds.contains(selectedPage.id);
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    // Sinkronisasi otomatis tab saat user memilih database/halaman dari Drawer,
    // Global Search, atau sitasi Workspace Q&A.
    ref.listen<String?>(selectedDatabaseIdProvider, (prev, next) {
      if (next != null && next != prev) {
        ref
            .read(activeWorkspaceTabProvider.notifier)
            .select(WorkspaceTab.databases);
      }
    });
    ref.listen<String?>(selectedPageIdProvider, (prev, next) {
      if (next != null &&
          next != prev &&
          ref.read(selectedDatabaseIdProvider) == null) {
        ref
            .read(activeWorkspaceTabProvider.notifier)
            .select(WorkspaceTab.pages);
      }
    });

    PreferredSizeWidget? buildTabAppBar() {
      if (activeTab == WorkspaceTab.home) return null;

      final titleText = switch (activeTab) {
        WorkspaceTab.home => 'Notify',
        WorkspaceTab.pages => selectedPage?.title ?? 'Halaman',
        WorkspaceTab.databases => selectedDatabase?.title ?? 'Databases',
        WorkspaceTab.settings => 'Setelan',
      };

      return AppBar(
        leading: IconButton(
          tooltip: 'Open navigation menu',
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
          icon: const Icon(Icons.menu_rounded),
        ),
        title: Text(titleText),
        actions: [
          if (realtimeState.isConnected ||
              realtimeState.onlineMembers.isNotEmpty)
            _WorkspacePresenceButton(
              state: realtimeState,
              onPressed: _showPresenceSheet,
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
          if (activeTab == WorkspaceTab.pages && selectedPage != null)
            IconButton(
              tooltip: isFavorite ? 'Hapus dari favorit' : 'Tambah ke favorit',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              onPressed: () => ref
                  .read(favoritePageIdsProvider.notifier)
                  .toggle(selectedPage.id),
              icon: Icon(
                isFavorite ? Icons.star : Icons.star_border,
                color: isFavorite ? Colors.amber : null,
              ),
            ),
          if (role.canEdit &&
              activeTab == WorkspaceTab.databases &&
              selectedDatabase != null)
            IconButton(
              tooltip: 'Ganti nama database',
              visualDensity: VisualDensity.compact,
              onPressed: () => _showRenameDatabaseDialog(selectedDatabase),
              icon: const Icon(Icons.edit_outlined),
            )
          else if (role.canEdit &&
              activeTab == WorkspaceTab.pages &&
              selectedPage != null)
            IconButton(
              tooltip: 'Ganti nama',
              visualDensity: VisualDensity.compact,
              onPressed: () => _showRenameDialog(selectedPage),
              icon: const Icon(Icons.edit_outlined),
            ),
          if ((activeTab == WorkspaceTab.databases &&
                  selectedDatabase != null) ||
              (activeTab == WorkspaceTab.pages &&
                  (selectedPage != null || role.canEdit)))
            IconButton(
              tooltip: 'Import / Export',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                if (activeTab == WorkspaceTab.databases &&
                    selectedDatabase != null) {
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
      );
    }

    Widget buildBody() {
      switch (activeTab) {
        case WorkspaceTab.home:
          return HomeDashboardView(
            onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
            onOpenWorkspaceSwitcher: () => showWorkspaceSwitcherSheet(
              context,
              ref,
              ref.read(activeWorkspaceProvider).value,
            ),
            onOpenPresence: _showPresenceSheet,
          );
        case WorkspaceTab.pages:
          return _PagesTabBody(
            pagesAsync: pagesAsync,
            selectedPage: selectedPage,
            canEdit: role.canEdit,
            onCreatePage: () =>
                ref.read(workspaceControllerProvider.notifier).createPage(),
            onOpenTemplates: () =>
                showPageTemplatePickerSheet(context: context, ref: ref),
          );
        case WorkspaceTab.databases:
          return _DatabasesTabBody(
            selectedDatabase: selectedDatabase,
            canEdit: role.canEdit,
          );
        case WorkspaceTab.settings:
          return _SettingsTabBody(
            onOpenTrash: _showTrashSheet,
          );
      }
    }

    return Scaffold(
      key: _scaffoldKey,
      appBar: buildTabAppBar(),
      drawer: WorkspaceDrawer(
        onRenamePage: _showRenameDialog,
        onOpenTrash: _showTrashSheet,
        onOpenImport: () => showWorkspaceImportSheet(context: context, ref: ref),
        onOpenTemplates: () =>
            showPageTemplatePickerSheet(context: context, ref: ref),
        onOpenAiSettings: () =>
            showGeminiApiKeyDialog(context: context, ref: ref),
      ),
      body: SafeArea(child: buildBody()),
      bottomNavigationBar: keyboardOpen
          ? null
          : _ModernBottomBar(
              activeTab: activeTab,
              onSelectTab: (tab) =>
                  ref.read(activeWorkspaceTabProvider.notifier).select(tab),
              onTapCreate: _showQuickCreateSheet,
            ),
    );
  }
}

class _PagesTabBody extends StatelessWidget {
  const _PagesTabBody({
    required this.pagesAsync,
    required this.selectedPage,
    required this.canEdit,
    required this.onCreatePage,
    required this.onOpenTemplates,
  });

  final AsyncValue<List<PageNode>> pagesAsync;
  final PageNode? selectedPage;
  final bool canEdit;
  final VoidCallback onCreatePage;
  final VoidCallback onOpenTemplates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return pagesAsync.when(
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
                    canEdit
                        ? 'Buat halaman pertama untuk mulai mencatat dengan '
                            'struktur nested pages.'
                        : 'Belum ada halaman yang tersedia di workspace ini.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (canEdit) ...[
                    const SizedBox(height: AppSpacing.lg),
                    FilledButton.icon(
                      onPressed: onCreatePage,
                      icon: const Icon(Icons.add),
                      label: const Text('Buat Halaman Pertama'),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    OutlinedButton.icon(
                      onPressed: onOpenTemplates,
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
          key: ValueKey(selectedPage!.id),
          page: selectedPage!,
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text('Gagal memuat halaman: $error'),
      ),
    );
  }
}

class _DatabasesTabBody extends ConsumerWidget {
  const _DatabasesTabBody({
    required this.selectedDatabase,
    required this.canEdit,
  });

  final DatabaseModel? selectedDatabase;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    if (selectedDatabase != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              0,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                avatar: const Icon(Icons.arrow_back_rounded, size: 16),
                label: const Text('Semua Database'),
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    ref.read(selectedDatabaseIdProvider.notifier).select(null),
              ),
            ),
          ),
          Expanded(
            child: DatabaseViewScreen(
              key: ValueKey(selectedDatabase!.id),
              database: selectedDatabase!,
            ),
          ),
        ],
      );
    }

    final databasesAsync = ref.watch(workspaceDatabasesProvider);
    return databasesAsync.when(
      data: (databases) {
        if (databases.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.table_chart_outlined,
                    size: 56,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Belum Ada Database',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    canEdit
                        ? 'Buat tabel database untuk mengelola tugas dengan Table, Kanban Board, atau Calendar.'
                        : 'Belum ada database di workspace ini.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (canEdit) ...[
                    const SizedBox(height: AppSpacing.lg),
                    FilledButton.icon(
                      onPressed: () => ref
                          .read(databaseControllerProvider.notifier)
                          .createDatabase(),
                      icon: const Icon(Icons.add),
                      label: const Text('Buat Database Pertama'),
                    ),
                  ],
                ],
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            104,
          ),
          itemCount: databases.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
          itemBuilder: (context, index) {
            final db = databases[index];
            return Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: theme.brightness == Brightness.dark
                        ? AppPalette.peachBgDark
                        : AppPalette.peachBgLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.table_chart_rounded,
                    color: theme.brightness == Brightness.dark
                        ? AppPalette.peachFgDark
                        : AppPalette.peachFgLight,
                  ),
                ),
                title: Text(db.title),
                subtitle: Text(
                  'Diperbarui ${formatShortIndonesianDate(db.updatedAt)}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => ref
                    .read(selectedDatabaseIdProvider.notifier)
                    .select(db.id),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('Gagal memuat database: $error')),
    );
  }
}

class _SettingsTabBody extends ConsumerWidget {
  const _SettingsTabBody({required this.onOpenTrash});

  final VoidCallback onOpenTrash;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final workspace = ref.watch(activeWorkspaceProvider).value;
    final role = ref.watch(activeWorkspaceRoleProvider);
    final themeMode = ref.watch(themeModeProvider);
    final archivedCount =
        ref.watch(archivedPagesProvider).value?.length ?? 0;
    final currentUser = ref.watch(currentUserProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        104,
      ),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.workspaces_outlined),
                title: const Text('Workspace Aktif'),
                subtitle: Text(workspace?.name ?? 'My Workspace'),
                trailing: Chip(
                  label: Text(role.label),
                  visualDensity: VisualDensity.compact,
                ),
                onTap: () =>
                    showWorkspaceSwitcherSheet(context, ref, workspace),
              ),
              if (workspace != null) ...[
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.group_outlined),
                  title: const Text('Anggota & Hak Akses'),
                  subtitle: const Text('Undang rekan atau ubah peran RBAC'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showWorkspaceMembersSheet(context, workspace),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: Icon(
                  switch (themeMode) {
                    ThemeMode.light => Icons.light_mode_outlined,
                    ThemeMode.dark => Icons.dark_mode_outlined,
                    ThemeMode.system => Icons.brightness_auto_outlined,
                  },
                ),
                title: const Text('Tema Aplikasi'),
                subtitle: Text(
                  switch (themeMode) {
                    ThemeMode.light => 'Terang',
                    ThemeMode.dark => 'Gelap',
                    ThemeMode.system => 'Ikuti Sistem',
                  },
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showThemePickerDialog(context, ref),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.question_answer_outlined),
                title: const Text('Tanya Workspace (AI Q&A)'),
                subtitle: const Text('Tanya jawab cerdas dari seluruh catatan'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showWorkspaceQaSheet(context: context, ref: ref),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.key_outlined),
                title: const Text('Pengaturan AI (Gemini)'),
                subtitle: const Text('Atur Gemini API Key pribadi (BYOK)'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showGeminiApiKeyDialog(context: context, ref: ref),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              if (role.canEdit) ...[
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Trash'),
                  trailing: archivedCount > 0 ? Text('$archivedCount') : null,
                  onTap: onOpenTrash,
                ),
                const Divider(height: 1),
              ],
              if (currentUser != null)
                ListTile(
                  leading: Icon(
                    Icons.logout_outlined,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    currentUser.displayName ?? currentUser.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: const Text('Keluar akun'),
                  onTap: () =>
                      ref.read(authControllerProvider.notifier).signOut(),
                )
              else
                ListTile(
                  leading: const Icon(Icons.login_outlined),
                  title: const Text('Masuk / Daftar Akun'),
                  subtitle: const Text('Sinkronkan catatan Anda ke cloud'),
                  onTap: () => context.go('/login'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ModernBottomBar extends StatelessWidget {
  const _ModernBottomBar({
    required this.activeTab,
    required this.onSelectTab,
    required this.onTapCreate,
  });

  final WorkspaceTab activeTab;
  final ValueChanged<WorkspaceTab> onSelectTab;
  final VoidCallback onTapCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final iosBlue = isDark ? AppPalette.iosBlueDark : AppPalette.iosBlue;
    final iosIndigo = isDark ? AppPalette.iosIndigoDark : AppPalette.iosIndigo;
    final inactiveColor =
        isDark ? AppPalette.secondaryLabelDark : AppPalette.secondaryLabelLight;
    final separatorColor =
        isDark ? AppPalette.separatorDark : AppPalette.separatorLight;
    final barBg = isDark ? AppPalette.cardBgDark : AppPalette.cardBgLight;

    Widget buildNavItem({
      required WorkspaceTab tab,
      required String label,
      required IconData icon,
      required IconData activeIcon,
    }) {
      final selected = activeTab == tab;
      final color = selected ? iosBlue : inactiveColor;

      return Expanded(
        child: InkWell(
          onTap: () => onSelectTab(tab),
          child: SizedBox(
            height: 62,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(selected ? activeIcon : icon, color: color, size: 22),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: -0.1,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: selected ? 16 : 0,
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: SizedBox(
        height: 80,
        child: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            SizedBox(
              height: 64,
              width: double.infinity,
              child: CustomPaint(
                painter: _NotchedBottomBarPainter(
                  backgroundColor: barBg,
                  borderColor: separatorColor.withValues(alpha: 0.45),
                  isDark: isDark,
                ),
                child: Row(
                  children: [
                    buildNavItem(
                      tab: WorkspaceTab.home,
                      label: 'Home',
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home_rounded,
                    ),
                    buildNavItem(
                      tab: WorkspaceTab.pages,
                      label: 'Pages',
                      icon: Icons.description_outlined,
                      activeIcon: Icons.description_rounded,
                    ),
                    const SizedBox(width: 78),
                    buildNavItem(
                      tab: WorkspaceTab.databases,
                      label: 'Databases',
                      icon: Icons.table_chart_outlined,
                      activeIcon: Icons.table_chart_rounded,
                    ),
                    buildNavItem(
                      tab: WorkspaceTab.settings,
                      label: 'Settings',
                      icon: Icons.settings_outlined,
                      activeIcon: Icons.settings_rounded,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              child: Tooltip(
                message: 'Buat Baru',
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: iosBlue.withValues(alpha: isDark ? 0.45 : 0.35),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onTapCreate,
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [iosBlue, iosIndigo],
                          ),
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotchedBottomBarPainter extends CustomPainter {
  const _NotchedBottomBarPainter({
    required this.backgroundColor,
    required this.borderColor,
    required this.isDark,
  });

  final Color backgroundColor;
  final Color borderColor;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    const corner = 22.0;
    const notchHalfWidth = 54.0;
    const notchDepth = 36.0;
    final centerX = size.width / 2;

    final path = Path()
      ..moveTo(0, corner)
      ..quadraticBezierTo(0, 0, corner, 0)
      ..lineTo(centerX - notchHalfWidth, 0)
      ..cubicTo(
        centerX - 30,
        0,
        centerX - 28,
        notchDepth,
        centerX,
        notchDepth,
      )
      ..cubicTo(
        centerX + 28,
        notchDepth,
        centerX + 30,
        0,
        centerX + notchHalfWidth,
        0,
      )
      ..lineTo(size.width - corner, 0)
      ..quadraticBezierTo(size.width, 0, size.width, corner)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: isDark ? 0.3 : 0.07)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.save();
    canvas.translate(0, -3);
    canvas.drawPath(path, shadowPaint);
    canvas.restore();

    final fillPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _NotchedBottomBarPainter oldDelegate) {
    return oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.isDark != isDark;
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
