import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/presentation/controllers/auth_controller.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_analytics_screen.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_my_tasks_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/workspace_members_sheet.dart';

/// Drawer sidebar Synchro (tanpa fitur AppFlowy) untuk navigasi Dashboard, My Task,
/// Inbox, Projects, Favourite, Tema, Pengaturan AI (Gemini), & Settings.
class WorkspaceDrawer extends ConsumerWidget {
  const WorkspaceDrawer({
    super.key,
    this.onOpenAiSettings,
  });

  final VoidCallback? onOpenAiSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sidebarBg =
        isDark ? AppPalette.synchroSidebarDark : AppPalette.synchroSidebarLight;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    final workspaceAsync = ref.watch(activeWorkspaceProvider);
    final role = ref.watch(activeWorkspaceRoleProvider);
    final currentUser = ref.watch(currentUserProvider);
    final themeMode = ref.watch(themeModeProvider);
    final projects =
        ref.watch(synchroProjectsProvider).value ?? const <SynchroProjectModel>[];
    final favoriteProjects = projects.where((p) => p.isFavorite).toList();
    final synchroTasksCount = ref.watch(synchroTasksProvider).value?.length ?? 0;
    final unreadInboxCount = ref.watch(synchroUnreadInboxCountProvider);
    final activeTab = ref.watch(activeWorkspaceTabProvider);
    final selectedProjectId = ref.watch(selectedProjectIdProvider);
    final activeTileShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.sm),
    );

    return Drawer(
      backgroundColor: sidebarBg,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Profile + Workspace Switcher Header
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
                        showWorkspaceSwitcherSheet(context, ref, ws);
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
                                (() {
                                  final label =
                                      (currentUser?.email ?? '').trim();
                                  return label.isEmpty
                                      ? 'N'
                                      : label.substring(0, 1).toUpperCase();
                                })(),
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
                      backgroundColor: AppPalette.ctaBg(isDark),
                      foregroundColor: AppPalette.ctaFg(isDark),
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                children: [
                  ListTile(
                    dense: true,
                    shape: activeTileShape,
                    selected: activeTab == WorkspaceTab.home,
                    selectedTileColor: cardBg,
                    selectedColor: primaryInk,
                    visualDensity: const VisualDensity(vertical: -1),
                    leading: Icon(
                      activeTab == WorkspaceTab.home
                          ? Icons.dashboard_rounded
                          : Icons.dashboard_outlined,
                      size: 19,
                    ),
                    title: Text(
                      'Dashboard',
                      style: TextStyle(
                        fontWeight: activeTab == WorkspaceTab.home
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    onTap: () {
                      ref
                          .read(activeWorkspaceTabProvider.notifier)
                          .select(WorkspaceTab.home);
                      Navigator.of(context).pop();
                    },
                  ),
                  ListTile(
                    dense: true,
                    shape: activeTileShape,
                    selected: activeTab == WorkspaceTab.myTask,
                    selectedTileColor: cardBg,
                    selectedColor: primaryInk,
                    visualDensity: const VisualDensity(vertical: -1),
                    leading: Icon(
                      activeTab == WorkspaceTab.myTask
                          ? Icons.check_box_rounded
                          : Icons.check_box_outlined,
                      size: 19,
                    ),
                    title: Text(
                      'My Task',
                      style: TextStyle(
                        fontWeight: activeTab == WorkspaceTab.myTask
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    trailing: synchroTasksCount > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppPalette.synchroPeachBgDark
                                  : AppPalette.synchroPeachBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '$synchroTasksCount',
                              style: TextStyle(
                                color: isDark
                                    ? AppPalette.synchroPeachFgDark
                                    : AppPalette.synchroPeachFg,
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
                    shape: activeTileShape,
                    visualDensity: const VisualDensity(vertical: -1),
                    leading: const Icon(Icons.inbox_outlined, size: 19),
                    title: const Text(
                      'Inbox',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    trailing: unreadInboxCount > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppPalette.synchroSoftFillDark
                                  : AppPalette.synchroSoftFillLight,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isDark
                                    ? AppPalette.synchroBorderDark
                                    : AppPalette.synchroBorderLight,
                              ),
                            ),
                            child: Text(
                              '$unreadInboxCount',
                              style: TextStyle(
                                color: primaryInk,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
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
                    shape: activeTileShape,
                    visualDensity: const VisualDensity(vertical: -1),
                    leading: const Icon(Icons.insights_rounded, size: 19),
                    title: const Text(
                      'Statistik',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      openSynchroAnalyticsScreen(context);
                    },
                  ),
                  ListTile(
                    dense: true,
                    shape: activeTileShape,
                    selected: activeTab == WorkspaceTab.projects,
                    selectedTileColor: cardBg,
                    selectedColor: primaryInk,
                    visualDensity: const VisualDensity(vertical: -1),
                    leading: Icon(
                      activeTab == WorkspaceTab.projects
                          ? Icons.folder_rounded
                          : Icons.folder_outlined,
                      size: 19,
                    ),
                    title: Text(
                      'Projects',
                      style: TextStyle(
                        fontWeight: activeTab == WorkspaceTab.projects
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    trailing: projects.isNotEmpty
                        ? Text(
                            '${projects.length}',
                            style: TextStyle(
                              color: mutedInk,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        : null,
                    onTap: () {
                      ref
                          .read(activeWorkspaceTabProvider.notifier)
                          .select(WorkspaceTab.projects);
                      Navigator.of(context).pop();
                    },
                  ),
                  if (favoriteProjects.isNotEmpty) ...[
                    const Divider(height: 14),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.sm,
                        AppSpacing.xs,
                        AppSpacing.sm,
                        2,
                      ),
                      child: Text(
                        'Favourite',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: mutedInk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ...favoriteProjects.take(5).toList().asMap().entries.map(
                      (entry) {
                        const dotColors = [
                          Color(0xFFEC4899),
                          Color(0xFF10B981),
                          Color(0xFFF97316),
                          Color(0xFF6366F1),
                        ];
                        final project = entry.value;
                        final dotColor = dotColors[entry.key % dotColors.length];
                        final isSelectedProject =
                            activeTab == WorkspaceTab.projects &&
                            selectedProjectId == project.id;
                        return ListTile(
                          dense: true,
                          shape: activeTileShape,
                          selected: isSelectedProject,
                          selectedTileColor: cardBg,
                          selectedColor: primaryInk,
                          visualDensity: const VisualDensity(vertical: -1),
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
                            project.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: isSelectedProject
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                          onTap: () {
                            ref
                                .read(selectedProjectIdProvider.notifier)
                                .select(project.id);
                            ref
                                .read(activeWorkspaceTabProvider.notifier)
                                .select(WorkspaceTab.projects);
                            Navigator.of(context).pop();
                          },
                        );
                      },
                    ),
                  ],
                  const Divider(height: 14),
                  ListTile(
                    dense: true,
                    shape: activeTileShape,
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
                    onTap: () => showThemePickerDialog(context, ref),
                  ),
                  if (onOpenAiSettings != null)
                    ListTile(
                      dense: true,
                      shape: activeTileShape,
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
                    shape: activeTileShape,
                    selected: activeTab == WorkspaceTab.settings,
                    selectedTileColor: cardBg,
                    selectedColor: primaryInk,
                    visualDensity: VisualDensity.compact,
                    leading: Icon(
                      activeTab == WorkspaceTab.settings
                          ? Icons.settings_rounded
                          : Icons.settings_outlined,
                    ),
                    title: Text(
                      'Settings',
                      style: TextStyle(
                        fontWeight: activeTab == WorkspaceTab.settings
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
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
                      shape: activeTileShape,
                      visualDensity: VisualDensity.compact,
                      leading: Icon(
                        Icons.logout_outlined,
                        color: isDark
                            ? AppPalette.synchroRedFgDark
                            : AppPalette.synchroRedFg,
                      ),
                      title: Text(
                        'Keluar (${currentUser.email})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isDark
                              ? AppPalette.synchroRedFgDark
                              : AppPalette.synchroRedFg,
                        ),
                      ),
                      onTap: () async {
                        final confirmed = await showSynchroConfirmDialog(
                          context: context,
                          title: 'Keluar Akun?',
                          message:
                              'Anda akan keluar dari akun ${currentUser.email} di perangkat ini.',
                          confirmLabel: 'Keluar',
                        );
                        if (!confirmed) return;
                        if (context.mounted) Navigator.of(context).pop();
                        await ref.read(authControllerProvider.notifier).signOut();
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

  void _showMembersSheet(BuildContext context, WorkspaceModel workspace) {
    showWorkspaceMembersPopup(context: context, workspace: workspace);
  }
}

/// Dialog pemilih tema aplikasi (Sistem / Terang / Gelap).
Future<void> showThemePickerDialog(BuildContext context, WidgetRef ref) async {
  final current = ref.read(themeModeProvider);
  final selected = await showDialog<ThemeMode>(
    context: context,
    builder: (context) => SimpleDialog(
      backgroundColor: AppTheme.cardBackgroundOf(context),
      surfaceTintColor: Colors.transparent,
      shape: AppTheme.dialogShapeOf(context),
      title: const Text('Pilih Tema Aplikasi'),
      children: [
        for (final entry in const [
          (ThemeMode.system, 'Ikuti Sistem', Icons.brightness_auto_outlined),
          (ThemeMode.light, 'Terang (Light)', Icons.light_mode_outlined),
          (ThemeMode.dark, 'Gelap (Dark)', Icons.dark_mode_outlined),
        ])
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(entry.$1),
            child: Row(
              children: [
                Icon(entry.$3, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(entry.$2)),
                if (current == entry.$1)
                  Icon(
                    Icons.check,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
              ],
            ),
          ),
      ],
    ),
  );
  if (selected != null) {
    await ref.read(themeModeProvider.notifier).setThemeMode(selected);
  }
}

/// Popup pemilih dan pembuat workspace.
void showWorkspaceSwitcherSheet(
  BuildContext context,
  WidgetRef ref,
  WorkspaceModel? active,
) {
  showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: 'Pilih Workspace',
    maxWidth: 440,
    maxHeight: 520,
    builder: (dialogContext) => Consumer(
      builder: (dialogContext, ref, _) {
        final workspacesAsync = ref.watch(userWorkspacesProvider);
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        final primaryInk =
            isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SynchroPopupHeader(
              title: 'Pilih Workspace',
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    workspacesAsync.when(
                      data: (items) => Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: items.length,
                          itemBuilder: (_, index) {
                            final ws = items[index];
                            final selected = ws.id == active?.id;
                            return ListTile(
                              dense: true,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              leading: Icon(
                                selected
                                    ? Icons.check_circle_rounded
                                    : Icons.workspaces_outline,
                                color: selected ? primaryInk : null,
                              ),
                              title: Text(
                                ws.name,
                                style: TextStyle(
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                              ),
                              onTap: () {
                                ref
                                    .read(workspaceControllerProvider.notifier)
                                    .switchWorkspace(ws.id);
                                Navigator.of(dialogContext).pop();
                              },
                            );
                          },
                        ),
                      ),
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (err, _) => Text('Gagal memuat: $err'),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: primaryInk,
                        foregroundColor:
                            isDark ? AppPalette.synchroBlack : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () async {
                        final name = await showTextPromptDialog(
                          context: dialogContext,
                          title: 'Workspace Baru',
                          labelText: 'Nama workspace',
                          confirmLabel: 'Buat',
                        );
                        if (name == null || name.trim().isEmpty) return;
                        await ref
                            .read(workspaceControllerProvider.notifier)
                            .createWorkspace(name.trim());
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Buat Workspace Baru'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
