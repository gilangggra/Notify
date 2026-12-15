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
import 'package:notify/features/synchro/presentation/screens/synchro_my_tasks_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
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
                  leading: const Icon(Icons.add_task_rounded),
                  title: const Text('Create Task'),
                  subtitle: const Text(
                    'Buat tugas lengkap dengan status, prioritas & deadline',
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    showCreateSynchroTaskSheet(context: context, ref: ref);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.create_new_folder_outlined),
                  title: const Text('New Project'),
                  subtitle: const Text('Proyek baru pada dashboard Synchro'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    showCreateSynchroProjectSheet(context: context, ref: ref);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.event_available_outlined),
                  title: const Text('Schedule Meeting'),
                  subtitle: const Text('Tambahkan jadwal rapat ke kalender'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    showScheduleSynchroMeetingSheet(
                      context: context,
                      ref: ref,
                    );
                  },
                ),
                const Divider(height: 1),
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
    final pagesShowingList = ref.watch(pagesShowingListProvider);
    final role = ref.watch(activeWorkspaceRoleProvider);
    final selectedDatabase = ref.watch(selectedDatabaseProvider);
    final selectedPage = ref.watch(selectedPageProvider);
    final pagesAsync = ref.watch(activePagesProvider);
    final controllerState = ref.watch(workspaceControllerProvider);
    final realtimeState = ref.watch(realtimeSyncCoordinatorProvider);
    final favoriteIds = ref.watch(favoritePageIdsProvider);
    final isPagesEditor = activeTab == WorkspaceTab.pages &&
        !pagesShowingList &&
        selectedPage != null;
    final isFavorite =
        isPagesEditor && favoriteIds.contains(selectedPage.id);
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
        ref.read(pagesShowingListProvider.notifier).showEditor();
        ref
            .read(activeWorkspaceTabProvider.notifier)
            .select(WorkspaceTab.pages);
      }
    });

    PreferredSizeWidget? buildTabAppBar() {
      if (activeTab == WorkspaceTab.home || activeTab == WorkspaceTab.myTask) {
        return null;
      }

      final titleText = switch (activeTab) {
        WorkspaceTab.home => 'Notify',
        WorkspaceTab.myTask => 'My Task',
        WorkspaceTab.pages =>
            isPagesEditor ? selectedPage.title : 'Halaman',
        WorkspaceTab.databases => selectedDatabase?.title ?? 'Databases',
        WorkspaceTab.settings => 'Setelan',
      };

      final isDark = Theme.of(context).brightness == Brightness.dark;
      final iosBlue = isDark ? AppPalette.iosBlueDark : AppPalette.iosBlue;
      final separatorColor =
          isDark ? AppPalette.separatorDark : AppPalette.separatorLight;
      final appBarBg = isPagesEditor
          ? (isDark ? AppPalette.groupedBgDark : AppPalette.cardBgLight)
          : Theme.of(context).scaffoldBackgroundColor;

      return AppBar(
        backgroundColor: appBarBg,
        titleSpacing: 4,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(0.5),
          child: Divider(
            height: 0.5,
            thickness: 0.5,
            color: separatorColor.withValues(alpha: 0.55),
          ),
        ),
        leading: IconButton(
          tooltip: 'Open navigation menu',
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
          icon: Icon(Icons.menu_rounded, color: iosBlue),
        ),
        title: Text(
          titleText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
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
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: () => showGlobalSearchSheet(context: context, ref: ref),
            icon: Icon(Icons.search_rounded, size: 20, color: iosBlue),
          ),
          IconButton(
            tooltip: 'Tanya Workspace',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: () => showWorkspaceQaSheet(context: context, ref: ref),
            icon: Icon(Icons.auto_awesome, size: 19, color: iosBlue),
          ),
          if (isPagesEditor)
            IconButton(
              tooltip: isFavorite ? 'Hapus dari favorit' : 'Tambah ke favorit',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () => ref
                  .read(favoritePageIdsProvider.notifier)
                  .toggle(selectedPage.id),
              icon: Icon(
                isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                size: 21,
                color: isFavorite ? AppPalette.iosYellow : iosBlue,
              ),
            ),
          if (role.canEdit &&
              activeTab == WorkspaceTab.databases &&
              selectedDatabase != null)
            IconButton(
              tooltip: 'Ganti nama database',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () => _showRenameDatabaseDialog(selectedDatabase),
              icon: Icon(Icons.edit_outlined, size: 19, color: iosBlue),
            )
          else if (role.canEdit && isPagesEditor)
            IconButton(
              tooltip: 'Ganti nama',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () => _showRenameDialog(selectedPage),
              icon: Icon(Icons.edit_outlined, size: 19, color: iosBlue),
            ),
          if ((activeTab == WorkspaceTab.databases &&
                  selectedDatabase != null) ||
              (activeTab == WorkspaceTab.pages &&
                  (selectedPage != null || role.canEdit)))
            IconButton(
              tooltip: 'Import / Export',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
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
              icon: Icon(Icons.ios_share_rounded, size: 19, color: iosBlue),
            ),
          if (SupabaseConfig.isConfigured)
            IconButton(
              tooltip: 'Sinkronkan',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: controllerState.isLoading
                  ? null
                  : () => ref.read(workspaceControllerProvider.notifier).sync(),
              icon: Icon(Icons.sync_rounded, size: 20, color: iosBlue),
            )
          else
            IconButton(
              tooltip: 'Auth',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () => context.go('/login'),
              icon: Icon(Icons.login_outlined, size: 20, color: iosBlue),
            ),
          const SizedBox(width: 4),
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
        case WorkspaceTab.myTask:
          return SynchroMyTasksTabView(
            onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
            onOpenWorkspaceSwitcher: () => showWorkspaceSwitcherSheet(
              context,
              ref,
              ref.read(activeWorkspaceProvider).value,
            ),
          );
        case WorkspaceTab.pages:
          return _PagesTabBody(
            pagesAsync: pagesAsync,
            selectedPage: selectedPage,
            showingList: pagesShowingList,
            canEdit: role.canEdit,
            onCreatePage: () =>
                ref.read(workspaceControllerProvider.notifier).createPage(),
            onOpenTemplates: () =>
                showPageTemplatePickerSheet(context: context, ref: ref),
            onRenamePage: _showRenameDialog,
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
              onSelectTab: (tab) {
                if (tab == WorkspaceTab.pages) {
                  ref.read(pagesShowingListProvider.notifier).showList();
                } else if (tab == WorkspaceTab.databases &&
                    activeTab == WorkspaceTab.databases) {
                  ref.read(selectedDatabaseIdProvider.notifier).select(null);
                }
                ref.read(activeWorkspaceTabProvider.notifier).select(tab);
              },
              onTapCreate: _showQuickCreateSheet,
            ),
    );
  }
}

enum _PagesFilter { all, favorites }

class _PagesTabBody extends ConsumerStatefulWidget {
  const _PagesTabBody({
    required this.pagesAsync,
    required this.selectedPage,
    required this.showingList,
    required this.canEdit,
    required this.onCreatePage,
    required this.onOpenTemplates,
    required this.onRenamePage,
  });

  final AsyncValue<List<PageNode>> pagesAsync;
  final PageNode? selectedPage;
  final bool showingList;
  final bool canEdit;
  final VoidCallback onCreatePage;
  final VoidCallback onOpenTemplates;
  final ValueChanged<PageNode> onRenamePage;

  @override
  ConsumerState<_PagesTabBody> createState() => _PagesTabBodyState();
}

class _PagesTabBodyState extends ConsumerState<_PagesTabBody> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _PagesFilter _filter = _PagesFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openPageEditor(String pageId) {
    ref.read(selectedDatabaseIdProvider.notifier).select(null);
    ref.read(selectedPageIdProvider.notifier).select(pageId);
    ref.read(pagesShowingListProvider.notifier).showEditor();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final iosBlue = isDark ? AppPalette.iosBlueDark : AppPalette.iosBlue;
    final iosIndigo = isDark ? AppPalette.iosIndigoDark : AppPalette.iosIndigo;
    final iosRed = isDark ? AppPalette.iosRedDark : AppPalette.iosRed;
    final cardBg = isDark ? AppPalette.cardBgDark : AppPalette.cardBgLight;
    final searchFill =
        isDark ? AppPalette.searchFillDark : AppPalette.searchFillLight;
    final secondaryLabel =
        isDark ? AppPalette.secondaryLabelDark : AppPalette.secondaryLabelLight;
    final separatorColor =
        isDark ? AppPalette.separatorDark : AppPalette.separatorLight;
    final favoriteIds = ref.watch(favoritePageIdsProvider);

    return widget.pagesAsync.when(
      data: (pages) {
        if (pages.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxWidth: 380),
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: iosBlue.withValues(alpha: isDark ? 0.2 : 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.note_alt_rounded,
                        size: 28,
                        color: iosBlue,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Mulai Workspace Anda',
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      widget.canEdit
                          ? 'Buat halaman pertama untuk mulai mencatat dengan '
                              'struktur nested pages.'
                          : 'Belum ada halaman yang tersedia di workspace ini.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: secondaryLabel,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (widget.canEdit) ...[
                      const SizedBox(height: AppSpacing.lg),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: widget.onCreatePage,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Buat Halaman Pertama'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: widget.onOpenTemplates,
                          icon: const Icon(Icons.auto_awesome_mosaic_outlined),
                          label: const Text('Dari Template'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }

        // Level 2: Focused Apple Notes Editor dengan tombol kembali "‹ Semua Halaman"
        if (!widget.showingList && widget.selectedPage != null) {
          final editorCanvasBg =
              isDark ? AppPalette.groupedBgDark : AppPalette.cardBgLight;
          return ColoredBox(
            color: editorCanvasBg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, AppSpacing.md, 0),
                  child: SizedBox(
                    height: 28,
                    child: Row(
                      children: [
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: iosBlue,
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            minimumSize: const Size(0, 26),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          onPressed: () => ref
                              .read(pagesShowingListProvider.notifier)
                              .showList(),
                          icon: const Icon(Icons.chevron_left_rounded, size: 20),
                          label: const Text(
                            'Semua Halaman',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${pages.length} catatan',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: secondaryLabel,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: PageEditorView(
                    key: ValueKey(widget.selectedPage!.id),
                    page: widget.selectedPage!,
                  ),
                ),
              ],
            ),
          );
        }

        // Level 1: Apple Notes Master List View (Cari, Filter, Favorit, Preview Isi)
        final pageById = {for (final p in pages) p.id: p};
        final normalizedQuery = _query.trim().toLowerCase();

        final filtered = pages.where((page) {
          if (_filter == _PagesFilter.favorites &&
              !favoriteIds.contains(page.id)) {
            return false;
          }
          if (normalizedQuery.isEmpty) return true;
          if (page.title.toLowerCase().contains(normalizedQuery)) return true;
          final body =
              extractPlainTextFromContentJson(page.contentJson).toLowerCase();
          return body.contains(normalizedQuery);
        }).toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

        final favoritePages = _filter == _PagesFilter.all
            ? filtered.where((p) => favoriteIds.contains(p.id)).toList()
            : const <PageNode>[];
        final regularPages = _filter == _PagesFilter.all
            ? filtered.where((p) => !favoriteIds.contains(p.id)).toList()
            : filtered;

        Widget buildSectionHeader(String title) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Text(
              title,
              style: theme.textTheme.labelSmall?.copyWith(
                color: secondaryLabel,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
          );
        }

        Widget buildPageGroup(List<PageNode> groupPages) {
          return Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: AppShadows.cardBorder(isDark),
              boxShadow: AppShadows.card(isDark),
            ),
            child: Material(
              color: cardBg,
              borderRadius: BorderRadius.circular(AppRadius.md),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < groupPages.length; i++) ...[
                    _buildIosPageRow(
                      page: groupPages[i],
                      parentTitle: groupPages[i].parentId == null
                          ? null
                          : pageById[groupPages[i].parentId]?.title,
                      isFav: favoriteIds.contains(groupPages[i].id),
                      iosBlue: iosBlue,
                      iosIndigo: iosIndigo,
                      iosRed: iosRed,
                      secondaryLabel: secondaryLabel,
                    ),
                    if (i < groupPages.length - 1)
                      Divider(
                        height: 0.5,
                        thickness: 0.5,
                        indent: 58,
                        color: separatorColor.withValues(alpha: 0.55),
                      ),
                  ],
                ],
              ),
            ),
          );
        }

        final favCount =
            pages.where((p) => favoriteIds.contains(p.id)).length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            104,
          ),
          children: [
            // Spotlight Search bar
            Container(
              height: 40,
              decoration: BoxDecoration(
                color: searchFill,
                borderRadius: BorderRadius.circular(11),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                style: theme.textTheme.bodyMedium,
                decoration: InputDecoration(
                  hintText: 'Cari halaman atau isi catatan...',
                  hintStyle: theme.textTheme.bodyMedium?.copyWith(
                    color: secondaryLabel,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: secondaryLabel,
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Hapus pencarian',
                          icon: Icon(
                            Icons.cancel_rounded,
                            size: 18,
                            color: secondaryLabel,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Filter Pills + Aksi Cepat Buat Baru
            Row(
              children: [
                _IosFilterPill(
                  label: 'Semua (${pages.length})',
                  selected: _filter == _PagesFilter.all,
                  accentColor: iosBlue,
                  unselectedBg: cardBg,
                  secondaryLabel: secondaryLabel,
                  onTap: () => setState(() => _filter = _PagesFilter.all),
                ),
                const SizedBox(width: 6),
                _IosFilterPill(
                  label: 'Favorit ($favCount)',
                  selected: _filter == _PagesFilter.favorites,
                  accentColor: iosBlue,
                  unselectedBg: cardBg,
                  secondaryLabel: secondaryLabel,
                  onTap: () => setState(() => _filter = _PagesFilter.favorites),
                ),
                const Spacer(),
                if (widget.canEdit)
                  FilledButton.icon(
                    onPressed: widget.onCreatePage,
                    style: FilledButton.styleFrom(
                      backgroundColor: iosBlue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text(
                      'Baru',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),

            if (filtered.isEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Column(
                  children: [
                    Icon(
                      _filter == _PagesFilter.favorites
                          ? Icons.star_border_rounded
                          : Icons.search_off_rounded,
                      size: 36,
                      color: secondaryLabel,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      _filter == _PagesFilter.favorites
                          ? 'Belum ada halaman favorit'
                          : 'Tidak ada halaman yang cocok',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _filter == _PagesFilter.favorites
                          ? 'Ketuk bintang pada catatan penting agar tampil di sini.'
                          : 'Coba kata kunci lain atau buat catatan baru.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondaryLabel,
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              if (favoritePages.isNotEmpty) ...[
                buildSectionHeader('FAVORIT (${favoritePages.length})'),
                buildPageGroup(favoritePages),
              ],
              if (regularPages.isNotEmpty) ...[
                buildSectionHeader(
                  _filter == _PagesFilter.favorites
                      ? 'FAVORIT (${regularPages.length})'
                      : (normalizedQuery.isNotEmpty
                          ? 'HASIL PENCARIAN (${regularPages.length})'
                          : 'SEMUA CATATAN (${regularPages.length})'),
                ),
                buildPageGroup(regularPages),
              ],
            ],
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text('Gagal memuat halaman: $error'),
      ),
    );
  }

  Widget _buildIosPageRow({
    required PageNode page,
    required String? parentTitle,
    required bool isFav,
    required Color iosBlue,
    required Color iosIndigo,
    required Color iosRed,
    required Color secondaryLabel,
  }) {
    final theme = Theme.of(context);
    final rawSnippet = extractPlainTextFromContentJson(page.contentJson)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final dateText = formatShortIndonesianDate(page.updatedAt);
    final subtitleText = rawSnippet.isNotEmpty
        ? '$dateText  •  $rawSnippet'
        : '$dateText  •  Catatan kosong';

    return InkWell(
      onTap: () => _openPageEditor(page.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isFav
                    ? AppPalette.iosOrange
                    : (parentTitle != null ? iosIndigo : iosBlue),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                isFav
                    ? Icons.star_rounded
                    : (parentTitle != null
                        ? Icons.subdirectory_arrow_right_rounded
                        : Icons.description_rounded),
                color: Colors.white,
                size: 17,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    page.title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    parentTitle != null
                        ? '↳ $parentTitle  •  $subtitleText'
                        : subtitleText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondaryLabel,
                      fontSize: 12.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (widget.canEdit)
              PopupMenuButton<String>(
                tooltip: 'Opsi halaman',
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.more_horiz_rounded,
                  size: 20,
                  color: secondaryLabel,
                ),
                onSelected: (action) async {
                  switch (action) {
                    case 'favorite':
                      ref
                          .read(favoritePageIdsProvider.notifier)
                          .toggle(page.id);
                    case 'rename':
                      widget.onRenamePage(page);
                    case 'subpage':
                      await ref
                          .read(workspaceControllerProvider.notifier)
                          .createPage(parentId: page.id);
                    case 'trash':
                      await ref
                          .read(workspaceControllerProvider.notifier)
                          .moveToTrash(page.id);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'favorite',
                    child: Text(
                      isFav ? 'Hapus dari Favorit' : 'Tambah ke Favorit',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'rename',
                    child: Text('Ganti Nama'),
                  ),
                  const PopupMenuItem(
                    value: 'subpage',
                    child: Text('Tambah Sub-halaman'),
                  ),
                  PopupMenuItem(
                    value: 'trash',
                    child: Text(
                      'Pindah ke Trash',
                      style: TextStyle(color: iosRed),
                    ),
                  ),
                ],
              ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: secondaryLabel.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}

class _IosFilterPill extends StatelessWidget {
  const _IosFilterPill({
    required this.label,
    required this.selected,
    required this.accentColor,
    required this.unselectedBg,
    required this.secondaryLabel,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accentColor;
  final Color unselectedBg;
  final Color secondaryLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: selected
          ? accentColor.withValues(alpha: isDark ? 0.24 : 0.14)
          : unselectedBg,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected ? accentColor : secondaryLabel,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
          ),
        ),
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
    final isDark = theme.brightness == Brightness.dark;
    final iosBlue = isDark ? AppPalette.iosBlueDark : AppPalette.iosBlue;
    final iosOrange = isDark ? AppPalette.iosOrangeDark : AppPalette.iosOrange;
    final cardBg = isDark ? AppPalette.cardBgDark : AppPalette.cardBgLight;
    final secondaryLabel =
        isDark ? AppPalette.secondaryLabelDark : AppPalette.secondaryLabelLight;
    final separatorColor =
        isDark ? AppPalette.separatorDark : AppPalette.separatorLight;

    if (selectedDatabase != null) {
      return ColoredBox(
        color: isDark ? AppPalette.groupedBgDark : AppPalette.cardBgLight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, AppSpacing.md, 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: iosBlue,
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                  onPressed: () => ref
                      .read(selectedDatabaseIdProvider.notifier)
                      .select(null),
                  icon: const Icon(Icons.chevron_left_rounded, size: 22),
                  label: const Text(
                    'Semua Database',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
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
        ),
      );
    }

    final databasesAsync = ref.watch(workspaceDatabasesProvider);
    return databasesAsync.when(
      data: (databases) {
        if (databases.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxWidth: 380),
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: iosOrange.withValues(alpha: isDark ? 0.2 : 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.table_chart_rounded,
                        size: 28,
                        color: iosOrange,
                      ),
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
                        color: secondaryLabel,
                      ),
                    ),
                    if (canEdit) ...[
                      const SizedBox(height: AppSpacing.lg),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => ref
                              .read(databaseControllerProvider.notifier)
                              .createDatabase(),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Buat Database Pertama'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            104,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
              child: Text(
                'DATABASE WORKSPACE (${databases.length})',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: secondaryLabel,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: AppShadows.cardBorder(isDark),
                boxShadow: AppShadows.card(isDark),
              ),
              child: Material(
                color: cardBg,
                borderRadius: BorderRadius.circular(AppRadius.md),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < databases.length; i++) ...[
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 2,
                        ),
                        leading: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: iosOrange,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.table_chart_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        title: Text(
                          databases[i].title,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Diperbarui ${formatShortIndonesianDate(databases[i].updatedAt)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: secondaryLabel,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: secondaryLabel.withValues(alpha: 0.7),
                        ),
                        onTap: () => ref
                            .read(selectedDatabaseIdProvider.notifier)
                            .select(databases[i].id),
                      ),
                      if (i < databases.length - 1)
                        Divider(
                          height: 0.5,
                          thickness: 0.5,
                          indent: 60,
                          color: separatorColor.withValues(alpha: 0.55),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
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

  Widget _iosIconBadge(IconData icon, Color color) {
    return Container(
      width: 29,
      height: 29,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(icon, color: Colors.white, size: 17),
    );
  }

  Widget _sectionLabel(BuildContext context, String text, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final iosBlue = isDark ? AppPalette.iosBlueDark : AppPalette.iosBlue;
    final iosGreen = isDark ? AppPalette.iosGreenDark : AppPalette.iosGreen;
    final iosIndigo = isDark ? AppPalette.iosIndigoDark : AppPalette.iosIndigo;
    final iosPurple = isDark ? AppPalette.iosPurpleDark : AppPalette.iosPurple;
    final iosOrange = isDark ? AppPalette.iosOrangeDark : AppPalette.iosOrange;
    final iosRed = isDark ? AppPalette.iosRedDark : AppPalette.iosRed;
    final cardBg = isDark ? AppPalette.cardBgDark : AppPalette.cardBgLight;
    final secondaryLabel =
        isDark ? AppPalette.secondaryLabelDark : AppPalette.secondaryLabelLight;
    final separatorColor =
        isDark ? AppPalette.separatorDark : AppPalette.separatorLight;

    final workspace = ref.watch(activeWorkspaceProvider).value;
    final role = ref.watch(activeWorkspaceRoleProvider);
    final themeMode = ref.watch(themeModeProvider);
    final archivedCount =
        ref.watch(archivedPagesProvider).value?.length ?? 0;
    final currentUser = ref.watch(currentUserProvider);

    final accountTitle = currentUser != null
        ? (currentUser.displayName?.trim().isNotEmpty == true
            ? currentUser.displayName!
            : currentUser.email)
        : 'Masuk / Daftar Akun';
    final accountSubtitle = currentUser != null
        ? currentUser.email
        : 'Sinkronkan catatan Anda ke cloud';
    final initials = accountTitle.isNotEmpty
        ? accountTitle.substring(0, 1).toUpperCase()
        : 'N';

    Widget hairline() => Divider(
          height: 0.5,
          thickness: 0.5,
          indent: 58,
          color: separatorColor.withValues(alpha: 0.55),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        104,
      ),
      children: [
        // 1. Apple ID-style Account Card
        Material(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppRadius.md),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 6,
            ),
            leading: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [iosBlue, iosIndigo],
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                initials,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            title: Text(
              accountTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              accountSubtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: secondaryLabel,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: currentUser == null
                ? Icon(
                    Icons.chevron_right_rounded,
                    color: secondaryLabel.withValues(alpha: 0.7),
                  )
                : null,
            onTap: currentUser == null ? () => context.go('/login') : null,
          ),
        ),

        // 2. Workspace Group
        _sectionLabel(context, 'WORKSPACE', secondaryLabel),
        Material(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppRadius.md),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: _iosIconBadge(Icons.workspaces_rounded, iosBlue),
                title: const Text('Workspace Aktif'),
                subtitle: Text(
                  workspace?.name ?? 'My Workspace',
                  style: TextStyle(color: secondaryLabel),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: iosBlue.withValues(alpha: isDark ? 0.22 : 0.12),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        role.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: iosBlue,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: secondaryLabel.withValues(alpha: 0.7),
                    ),
                  ],
                ),
                onTap: () =>
                    showWorkspaceSwitcherSheet(context, ref, workspace),
              ),
              if (workspace != null) ...[
                hairline(),
                ListTile(
                  leading: _iosIconBadge(Icons.group_rounded, iosGreen),
                  title: const Text('Anggota & Hak Akses'),
                  subtitle: Text(
                    'Undang rekan atau ubah peran RBAC',
                    style: TextStyle(color: secondaryLabel),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: secondaryLabel.withValues(alpha: 0.7),
                  ),
                  onTap: () => showWorkspaceMembersSheet(context, workspace),
                ),
              ],
            ],
          ),
        ),

        // 3. Tampilan & AI Group
        _sectionLabel(context, 'TAMPILAN & AI', secondaryLabel),
        Material(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppRadius.md),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: _iosIconBadge(
                  switch (themeMode) {
                    ThemeMode.light => Icons.light_mode_rounded,
                    ThemeMode.dark => Icons.dark_mode_rounded,
                    ThemeMode.system => Icons.brightness_auto_rounded,
                  },
                  iosIndigo,
                ),
                title: const Text('Tema Aplikasi'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      switch (themeMode) {
                        ThemeMode.light => 'Terang',
                        ThemeMode.dark => 'Gelap',
                        ThemeMode.system => 'Ikuti Sistem',
                      },
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondaryLabel,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: secondaryLabel.withValues(alpha: 0.7),
                    ),
                  ],
                ),
                onTap: () => showThemePickerDialog(context, ref),
              ),
              hairline(),
              ListTile(
                leading: _iosIconBadge(Icons.auto_awesome, iosPurple),
                title: const Text('Tanya Workspace (AI Q&A)'),
                subtitle: Text(
                  'Tanya jawab cerdas dari seluruh catatan',
                  style: TextStyle(color: secondaryLabel),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: secondaryLabel.withValues(alpha: 0.7),
                ),
                onTap: () => showWorkspaceQaSheet(context: context, ref: ref),
              ),
              hairline(),
              ListTile(
                leading: _iosIconBadge(Icons.key_rounded, iosOrange),
                title: const Text('Pengaturan AI (Gemini)'),
                subtitle: Text(
                  'Atur Gemini API Key pribadi (BYOK)',
                  style: TextStyle(color: secondaryLabel),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: secondaryLabel.withValues(alpha: 0.7),
                ),
                onTap: () =>
                    showGeminiApiKeyDialog(context: context, ref: ref),
              ),
            ],
          ),
        ),

        // 4. Data & Akun Group
        if (role.canEdit || currentUser != null) ...[
          _sectionLabel(context, 'DATA & AKUN', secondaryLabel),
          Material(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.md),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (role.canEdit) ...[
                  ListTile(
                    leading: _iosIconBadge(Icons.delete_rounded, iosRed),
                    title: const Text('Trash'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (archivedCount > 0)
                          Text(
                            '$archivedCount',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: secondaryLabel,
                            ),
                          ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: secondaryLabel.withValues(alpha: 0.7),
                        ),
                      ],
                    ),
                    onTap: onOpenTrash,
                  ),
                  if (currentUser != null) hairline(),
                ],
                if (currentUser != null)
                  ListTile(
                    leading: _iosIconBadge(Icons.logout_rounded, iosRed),
                    title: Text(
                      'Keluar Akun',
                      style: TextStyle(
                        color: iosRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () =>
                        ref.read(authControllerProvider.notifier).signOut(),
                  ),
              ],
            ),
          ),
        ],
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
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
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
      final color = selected ? primaryInk : inactiveColor;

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
                    color: primaryInk,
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
                      tab: WorkspaceTab.myTask,
                      label: 'My Task',
                      icon: Icons.check_box_outlined,
                      activeIcon: Icons.check_box_rounded,
                    ),
                    const SizedBox(width: 78),
                    buildNavItem(
                      tab: WorkspaceTab.pages,
                      label: 'Pages',
                      icon: Icons.description_outlined,
                      activeIcon: Icons.description_rounded,
                    ),
                    buildNavItem(
                      tab: WorkspaceTab.databases,
                      label: 'Databases',
                      icon: Icons.table_chart_outlined,
                      activeIcon: Icons.table_chart_rounded,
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
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.5 : 0.22,
                        ),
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
                          color: isDark
                              ? AppPalette.synchroWhite
                              : AppPalette.synchroBlack,
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          color: isDark ? AppPalette.synchroBlack : Colors.white,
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
