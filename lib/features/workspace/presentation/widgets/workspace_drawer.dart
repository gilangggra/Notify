import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/presentation/controllers/auth_controller.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_my_tasks_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/workspace/application/workspace_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/page_tree_tile.dart';
import 'package:notify/features/workspace/presentation/widgets/workspace_members_sheet.dart';

/// Drawer sidebar mobile untuk navigasi workspace, switcher, anggota, & trash.
class WorkspaceDrawer extends ConsumerWidget {
  const WorkspaceDrawer({
    super.key,
    required this.onRenamePage,
    required this.onOpenTrash,
    this.onOpenImport,
    this.onOpenTemplates,
    this.onOpenAiSettings,
  });

  final ValueChanged<PageNode> onRenamePage;
  final VoidCallback onOpenTrash;
  final VoidCallback? onOpenImport;
  final VoidCallback? onOpenTemplates;
  final VoidCallback? onOpenAiSettings;

  void _showThemePickerDialog(BuildContext context, WidgetRef ref) =>
      showThemePickerDialog(context, ref);

  void _showWorkspaceSwitcherSheet(
    BuildContext context,
    WidgetRef drawerRef,
    WorkspaceModel? active,
  ) =>
      showWorkspaceSwitcherSheet(context, drawerRef, active);

  void _showMembersSheet(
    BuildContext context,
    WorkspaceModel workspace,
  ) =>
      showWorkspaceMembersSheet(context, workspace);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sidebarBg =
        isDark ? AppPalette.synchroSidebarDark : AppPalette.synchroSidebarLight;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    final workspaceAsync = ref.watch(activeWorkspaceProvider);
    final role = ref.watch(activeWorkspaceRoleProvider);
    final pagesAsync = ref.watch(activePagesProvider);
    final archivedCount =
        ref.watch(archivedPagesProvider).value?.length ?? 0;
    final selectedPage = ref.watch(selectedPageProvider);
    final searchQuery = ref.watch(workspaceSearchQueryProvider);
    final workspaceService = ref.watch(workspaceServiceProvider);
    final currentUser = ref.watch(currentUserProvider);
    final databasesAsync = ref.watch(workspaceDatabasesProvider);
    final selectedDatabaseId = ref.watch(selectedDatabaseIdProvider);
    final favoriteIds = ref.watch(favoritePageIdsProvider);
    final themeMode = ref.watch(themeModeProvider);
    final activePages = pagesAsync.value ?? const <PageNode>[];
    final favoritePages =
        activePages.where((p) => favoriteIds.contains(p.id)).toList();
    final synchroTasksCount = ref.watch(synchroTasksProvider).value?.length ?? 0;
    final synchroActivityCount =
        ref.watch(synchroActivitiesProvider).value?.length ?? 0;

    return Drawer(
      backgroundColor: sidebarBg,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Synchro Sidebar Top Profile + Workspace Header
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.xs,
                AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      onTap: () {
                        final ws = workspaceAsync.value;
                        _showWorkspaceSwitcherSheet(context, ref, ws);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: primaryInk,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                (currentUser?.email ?? 'N')
                                    .substring(0, 1)
                                    .toUpperCase(),
                                style: TextStyle(
                                  color: isDark
                                      ? AppPalette.synchroBlack
                                      : Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: workspaceAsync.when(
                                data: (ws) => Text(
                                  ws.name,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                loading: () =>
                                    const Text('Memuat workspace...'),
                                error: (_, _) => const Text('Workspace'),
                              ),
                            ),
                            Icon(Icons.unfold_more, size: 18, color: mutedInk),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (workspaceAsync.value != null)
                    IconButton(
                      tooltip: 'Anggota workspace',
                      onPressed: () {
                        final ws = workspaceAsync.value!;
                        Navigator.of(context).pop();
                        _showMembersSheet(context, ws);
                      },
                      icon: const Icon(Icons.group_outlined, size: 20),
                    ),
                ],
              ),
            ),
            if (role.canEdit)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                child: Tooltip(
                  message: 'Create Task',
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryInk,
                      foregroundColor:
                          isDark ? AppPalette.synchroBlack : Colors.white,
                      minimumSize: const Size(double.infinity, 36),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                    ),
                    onPressed: () {
                      Navigator.of(context).pop();
                      showCreateSynchroTaskSheet(context: context, ref: ref);
                    },
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text(
                      'Create Task',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    leading: const Icon(Icons.dashboard_outlined, size: 19),
                    title: const Text('Dashboard'),
                    onTap: () {
                      ref
                          .read(activeWorkspaceTabProvider.notifier)
                          .select(WorkspaceTab.home);
                      Navigator.of(context).pop();
                    },
                  ),
                  ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    leading: const Icon(Icons.check_box_outlined, size: 19),
                    title: const Text('My Task'),
                    trailing: synchroTasksCount > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppPalette.synchroPeachBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '$synchroTasksCount',
                              style: const TextStyle(
                                color: AppPalette.synchroPeachFg,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )
                        : null,
                    onTap: () {
                      ref
                          .read(myTaskStatusFilterProvider.notifier)
                          .select(null);
                      ref
                          .read(activeWorkspaceTabProvider.notifier)
                          .select(WorkspaceTab.myTask);
                      Navigator.of(context).pop();
                    },
                  ),
                  ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    leading: const Icon(Icons.inbox_outlined, size: 19),
                    title: const Text('Inbox'),
                    trailing: synchroActivityCount > 0
                        ? Text(
                            '$synchroActivityCount',
                            style: TextStyle(
                              color: mutedInk,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        : null,
                    onTap: () {
                      Navigator.of(context).pop();
                      showSynchroInboxSheet(context: context, ref: ref);
                    },
                  ),
                  ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    leading: const Icon(Icons.folder_outlined, size: 19),
                    title: const Text('Portfolio'),
                    onTap: () {
                      ref
                          .read(activeWorkspaceTabProvider.notifier)
                          .select(WorkspaceTab.databases);
                      Navigator.of(context).pop();
                    },
                  ),
                  const Divider(height: 1),
                  const SizedBox(height: AppSpacing.xs),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    child: TextField(
                      onChanged: (value) {
                        ref
                            .read(workspaceSearchQueryProvider.notifier)
                            .setQuery(value);
                      },
                      decoration: InputDecoration(
                        hintText: 'Cari halaman...',
                        prefixIcon: Icon(Icons.search_rounded, color: mutedInk),
                        fillColor: cardBg,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          borderSide: BorderSide(color: borderColor),
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (favoritePages.isNotEmpty) ...[
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.xs,
                        AppSpacing.md,
                        0,
                      ),
                      child: Text(
                        'Favorit',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    ...favoritePages.take(4).toList().asMap().entries.map(
                      (entry) {
                        const dotColors = [
                          Color(0xFFEC4899),
                          Color(0xFF10B981),
                          Color(0xFFF97316),
                          Color(0xFF6366F1),
                        ];
                        final page = entry.value;
                        final dotColor = dotColors[entry.key % dotColors.length];
                        return ListTile(
                          dense: true,
                          visualDensity: const VisualDensity(vertical: -2),
                          selected: selectedDatabaseId == null &&
                              selectedPage?.id == page.id,
                          leading: Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(left: 4),
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          title: Text(
                            page.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () {
                            ref
                                .read(selectedDatabaseIdProvider.notifier)
                                .select(null);
                            ref
                                .read(selectedPageIdProvider.notifier)
                                .select(page.id);
                            Navigator.of(context).pop();
                          },
                        );
                      },
                    ),
                  ],
                  const Divider(height: 1),
                  pagesAsync.when(
                    data: (pages) {
                      final filtered =
                          workspaceService.searchPages(pages, searchQuery);
                      if (filtered.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Text(
                            searchQuery.isEmpty
                                ? 'Belum ada halaman.'
                                : 'Halaman tidak ditemukan.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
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
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: tree.length,
                        itemBuilder: (context, index) {
                          return PageTreeTile(
                            entry: tree[index],
                            selectedPageId: selectedDatabaseId == null
                                ? selectedPage?.id
                                : null,
                            onSelectPage: (page) {
                              ref
                                  .read(selectedDatabaseIdProvider.notifier)
                                  .select(null);
                              ref
                                  .read(selectedPageIdProvider.notifier)
                                  .select(page.id);
                              Navigator.of(context).pop();
                            },
                            onCreateSubPage: (parent) async {
                              if (!role.canEdit) return;
                              await ref
                                  .read(workspaceControllerProvider.notifier)
                                  .createPage(parentId: parent.id);
                            },
                            onRenamePage: (page) {
                              if (!role.canEdit) return;
                              onRenamePage(page);
                            },
                            onArchivePage: (page) {
                              if (!role.canEdit) return;
                              ref
                                  .read(workspaceControllerProvider.notifier)
                                  .moveToTrash(page.id);
                            },
                          );
                        },
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => Center(
                      child: Text('Gagal memuat halaman: $error'),
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.xs,
                      AppSpacing.xs,
                      0,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Databases',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (role.canEdit)
                          IconButton(
                            tooltip: 'Database baru',
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              await ref
                                  .read(databaseControllerProvider.notifier)
                                  .createDatabase();
                              if (context.mounted) Navigator.of(context).pop();
                            },
                            icon: const Icon(Icons.add, size: 20),
                          ),
                      ],
                    ),
                  ),
                  databasesAsync.when(
                    data: (databases) {
                      if (databases.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            0,
                            AppSpacing.md,
                            AppSpacing.xs,
                          ),
                          child: Text(
                            'Belum ada database.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      }
                      return ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: databases.length,
                        itemBuilder: (context, index) {
                          final db = databases[index];
                          final isSelected = selectedDatabaseId == db.id;
                          return ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            selected: isSelected,
                            leading: const Icon(Icons.table_chart_outlined,
                                size: 18),
                            title: Text(
                              db.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: role.canEdit
                                ? IconButton(
                                    tooltip: 'Hapus database',
                                    onPressed: () {
                                      ref
                                          .read(databaseControllerProvider
                                              .notifier)
                                          .deleteDatabase(db.id);
                                    },
                                    icon: const Icon(Icons.delete_outline,
                                        size: 18),
                                  )
                                : null,
                            onTap: () {
                              ref
                                  .read(selectedDatabaseIdProvider.notifier)
                                  .select(db.id);
                              Navigator.of(context).pop();
                            },
                          );
                        },
                      );
                    },
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
                  const Divider(height: 1),
                  if (role.canEdit && onOpenTemplates != null)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: const Icon(Icons.auto_awesome_mosaic_outlined),
                      title: const Text('Template Halaman'),
                      onTap: () {
                        Navigator.of(context).pop();
                        onOpenTemplates!();
                      },
                    ),
                  if (role.canEdit && onOpenImport != null)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: const Icon(Icons.upload_file_outlined),
                      title: const Text('Import (.md / .csv)'),
                      onTap: () {
                        Navigator.of(context).pop();
                        onOpenImport!();
                      },
                    ),
                  if (role.canEdit)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: const Icon(Icons.delete_outline),
                      title: const Text('Trash'),
                      trailing:
                          archivedCount > 0 ? Text('$archivedCount') : null,
                      onTap: () {
                        Navigator.of(context).pop();
                        onOpenTrash();
                      },
                    ),
                  ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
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
                        ThemeMode.system => 'Sistem',
                      },
                    ),
                    onTap: () => _showThemePickerDialog(context, ref),
                  ),
                  if (onOpenAiSettings != null)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: const Icon(Icons.auto_awesome_outlined),
                      title: const Text('Pengaturan AI (Gemini)'),
                      onTap: () {
                        Navigator.of(context).pop();
                        onOpenAiSettings!();
                      },
                    ),
                  ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(Icons.settings_outlined),
                    title: const Text('Settings'),
                    onTap: () {
                      ref
                          .read(activeWorkspaceTabProvider.notifier)
                          .select(WorkspaceTab.settings);
                      Navigator.of(context).pop();
                    },
                  ),
                  if (currentUser != null)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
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
          ],
        ),
      ),
    );
  }
}

/// Menampilkan dialog pemilih tema Light / Dark / System.
void showThemePickerDialog(BuildContext context, WidgetRef ref) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => Consumer(
      builder: (dialogContext, dialogRef, _) {
        final currentMode = dialogRef.watch(themeModeProvider);
        Widget buildOption({
          required ThemeMode mode,
          required String label,
          required IconData icon,
        }) {
          final selected = currentMode == mode;
          return ListTile(
            leading: Icon(icon),
            title: Text(label),
            trailing: selected ? const Icon(Icons.check) : null,
            onTap: () {
              dialogRef.read(themeModeProvider.notifier).setThemeMode(mode);
              Navigator.of(dialogContext).pop();
            },
          );
        }

        return AlertDialog(
          title: const Text('Pilih Tema Aplikasi'),
          contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              buildOption(
                mode: ThemeMode.system,
                label: 'Ikuti Sistem',
                icon: Icons.brightness_auto_outlined,
              ),
              buildOption(
                mode: ThemeMode.light,
                label: 'Terang (Light)',
                icon: Icons.light_mode_outlined,
              ),
              buildOption(
                mode: ThemeMode.dark,
                label: 'Gelap (Dark)',
                icon: Icons.dark_mode_outlined,
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<void> _showCreateWorkspaceDialogHelper(
  BuildContext context,
  WorkspaceController controller,
) async {
  final name = await showTextPromptDialog(
    context: context,
    title: 'Workspace Baru',
    labelText: 'Nama workspace',
    hintText: 'Contoh: Tim Produk, Kuliah',
    confirmLabel: 'Buat',
  );
  if (name == null) return;
  await controller.createWorkspace(name);
}

/// Menampilkan bottom sheet pemilih / pembuat Workspace aktif.
void showWorkspaceSwitcherSheet(
  BuildContext context,
  WidgetRef ref,
  WorkspaceModel? active,
) {
  final controller = ref.read(workspaceControllerProvider.notifier);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => Consumer(
      builder: (sheetContext, sheetRef, _) {
        final workspaces =
            sheetRef.watch(userWorkspacesProvider).value ?? const [];
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Pilih Workspace',
                          style: Theme.of(sheetContext).textTheme.titleLarge,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _showCreateWorkspaceDialogHelper(context, controller);
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Baru'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                ...workspaces.map(
                  (ws) => ListTile(
                    leading: const Icon(Icons.workspaces_outlined),
                    title: Text(ws.name),
                    trailing: active?.id == ws.id
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () {
                      controller.switchWorkspace(ws.id);
                      Navigator.of(sheetContext).pop();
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

/// Menampilkan bottom sheet kelola anggota & RBAC workspace.
void showWorkspaceMembersSheet(
  BuildContext context,
  WorkspaceModel workspace,
) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => WorkspaceMembersSheet(workspace: workspace),
  );
}
