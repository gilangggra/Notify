import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/realtime_sync_service.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/ai/presentation/widgets/ai_assistant_sheet.dart';
import 'package:notify/features/ai/presentation/widgets/workspace_qa_sheet.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/presentation/controllers/auth_controller.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_my_tasks_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/home_dashboard_view.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_task_detail_modal.dart';
import 'package:notify/features/workspace/presentation/widgets/workspace_drawer.dart';
import 'package:notify/features/workspace/presentation/widgets/workspace_members_sheet.dart';

/// Layar utama Workspace mobile Synchro + AI dengan 4 tab
/// (`Home`, `My Task`, `Projects`, `Settings`) serta tombol `+` di tengah Bottom Navbar.
class WorkspaceHomeScreen extends ConsumerStatefulWidget {
  const WorkspaceHomeScreen({super.key});

  @override
  ConsumerState<WorkspaceHomeScreen> createState() =>
      _WorkspaceHomeScreenState();
}

class _WorkspaceHomeScreenState extends ConsumerState<WorkspaceHomeScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(workspaceControllerProvider.notifier).sync();
    });
  }

  void _showPresenceSheet() {
    showSynchroPopupDialog<void>(
      context: context,
      barrierLabel: 'Anggota Online',
      maxWidth: 440,
      maxHeight: 460,
      builder: (dialogContext) => Consumer(
        builder: (dialogContext, ref, _) {
          final presence = ref.watch(realtimeSyncCoordinatorProvider);
          final members = presence.onlineMembers;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SynchroPopupHeader(
                title: presence.isConnected
                    ? 'Realtime Terhubung (${members.length} online)'
                    : 'Realtime Offline / Lokal',
                trailing: Icon(
                  Icons.circle,
                  size: 10,
                  color: presence.isConnected ? Colors.green : Colors.amber,
                ),
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: members.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                          child: Text('Belum ada anggota lain yang aktif.'),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: members.length,
                          itemBuilder: (context, index) {
                            final member = members[index];
                            return ListTile(
                              leading: CircleAvatar(
                                child: Text(member.initials),
                              ),
                              title: Text(member.email),
                              subtitle: const Text('Aktif di workspace'),
                              trailing: const Icon(
                                Icons.circle,
                                size: 10,
                                color: Colors.green,
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showQuickCreateSheet() {
    final role = ref.read(activeWorkspaceRoleProvider);
    showSynchroPopupDialog<void>(
      context: context,
      barrierLabel: 'Buat Baru',
      maxWidth: 440,
      maxHeight: 480,
      builder: (dialogContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SynchroPopupHeader(
            title: 'Buat Baru',
            onClose: () => Navigator.of(dialogContext).pop(),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (role.canEdit) ...[
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      leading: const Icon(Icons.add_task_rounded),
                      title: const Text('Create Task'),
                      subtitle: const Text(
                        'Buat tugas lengkap dengan status, prioritas & subtask',
                      ),
                      onTap: () {
                        Navigator.of(dialogContext).pop();
                        showCreateSynchroTaskSheet(context: context, ref: ref);
                      },
                    ),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      leading: const Icon(Icons.create_new_folder_outlined),
                      title: const Text('New Project'),
                      subtitle: const Text('Proyek baru pada dashboard Synchro'),
                      onTap: () {
                        Navigator.of(dialogContext).pop();
                        showCreateSynchroProjectSheet(
                          context: context,
                          ref: ref,
                        );
                      },
                    ),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      leading: const Icon(Icons.event_available_outlined),
                      title: const Text('Schedule Meeting'),
                      subtitle: const Text('Tambahkan jadwal rapat ke kalender'),
                      onTap: () {
                        Navigator.of(dialogContext).pop();
                        showScheduleSynchroMeetingSheet(
                          context: context,
                          ref: ref,
                        );
                      },
                    ),
                    const Divider(height: 12),
                  ],
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    leading: const Icon(Icons.auto_awesome),
                    title: const Text('AI Assistant (Gemini)'),
                    subtitle: const Text(
                      'Ringkas, perbaiki, atau buat task dari AI',
                    ),
                    onTap: () {
                      Navigator.of(dialogContext).pop();
                      showAiAssistantSheet(context: context, ref: ref);
                    },
                  ),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    leading: const Icon(Icons.psychology_outlined),
                    title: const Text('Tanya Workspace (AI Q&A)'),
                    subtitle: const Text(
                      'Tanya jawab cerdas berbasis Gemini AI',
                    ),
                    onTap: () {
                      Navigator.of(dialogContext).pop();
                      showWorkspaceQaSheet(context: context, ref: ref);
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeTab = ref.watch(activeWorkspaceTabProvider);
    final role = ref.watch(activeWorkspaceRoleProvider);
    final realtimeState = ref.watch(realtimeSyncCoordinatorProvider);
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    PreferredSizeWidget? buildTabAppBar() {
      if (activeTab == WorkspaceTab.home || activeTab == WorkspaceTab.myTask) {
        return null;
      }

      final titleText = switch (activeTab) {
        WorkspaceTab.home => 'Dashboard',
        WorkspaceTab.myTask => 'My Task',
        WorkspaceTab.projects => 'Projects',
        WorkspaceTab.settings => 'Setelan',
      };

      final isDark = Theme.of(context).brightness == Brightness.dark;
      final separatorColor =
          isDark ? AppPalette.separatorDark : AppPalette.separatorLight;

      return AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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
          icon: const Icon(Icons.menu),
        ),
        title: Text(titleText),
        actions: [
          if (activeTab == WorkspaceTab.projects && role.canEdit)
            IconButton(
              tooltip: 'New Project',
              onPressed: () =>
                  showCreateSynchroProjectSheet(context: context, ref: ref),
              icon: const Icon(Icons.add_rounded),
            ),
          if (SupabaseConfig.isConfigured)
            _WorkspacePresenceButton(
              state: realtimeState,
              onPressed: _showPresenceSheet,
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
        case WorkspaceTab.myTask:
          return SynchroMyTasksTabView(
            onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
            onOpenWorkspaceSwitcher: () => showWorkspaceSwitcherSheet(
              context,
              ref,
              ref.read(activeWorkspaceProvider).value,
            ),
          );
        case WorkspaceTab.projects:
          return _ProjectsTabBody(canEdit: role.canEdit);
        case WorkspaceTab.settings:
          return const _SettingsTabBody();
      }
    }

    return Scaffold(
      key: _scaffoldKey,
      appBar: buildTabAppBar(),
      drawer: WorkspaceDrawer(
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

class _ProjectsTabBody extends ConsumerWidget {
  const _ProjectsTabBody({required this.canEdit});

  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final projectsAsync = ref.watch(synchroProjectsProvider);

    return projectsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Gagal memuat proyek: $err')),
      data: (projects) {
        if (projects.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.folder_outlined, size: 42, color: mutedInk),
                    const SizedBox(height: 10),
                    Text('Belum Ada Proyek', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      'Buat proyek Synchro untuk mengelompokkan tugas dan progres tim.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: mutedInk,
                      ),
                    ),
                    if (canEdit) ...[
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: primaryInk,
                        ),
                        onPressed: () => showCreateSynchroProjectSheet(
                          context: context,
                          ref: ref,
                        ),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('New Project'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            96,
          ),
          itemCount: projects.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, index) {
            final project = projects[index];
            return Material(
              color: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                side: BorderSide(color: borderColor),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => showSynchroProjectDetailModal(
                  context: context,
                  project: project,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            project.isFavorite
                                ? Icons.star_rounded
                                : Icons.folder_outlined,
                            size: 18,
                            color: project.isFavorite
                                ? AppPalette.iosYellow
                                : primaryInk,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              project.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          SynchroPriorityPill(
                            priority: project.priority,
                            compact: true,
                          ),
                        ],
                      ),
                      if (project.description.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          project.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: mutedInk,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          SynchroStatusPill(
                            status: project.status,
                            compact: true,
                          ),
                          const Spacer(),
                          SynchroAvatarStack(
                            names: project.assignees,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${project.progress}%',
                            style: TextStyle(
                              color: primaryInk,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SettingsTabBody extends ConsumerWidget {
  const _SettingsTabBody();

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
    final currentUser = ref.watch(currentUserProvider);

    final accountTitle = currentUser != null
        ? (currentUser.displayName?.trim().isNotEmpty == true
            ? currentUser.displayName!
            : currentUser.email)
        : 'Masuk / Daftar Akun';
    final accountSubtitle = currentUser != null
        ? currentUser.email
        : 'Sinkronkan workspace Anda ke cloud';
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
              style: theme.textTheme.bodySmall?.copyWith(color: secondaryLabel),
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
                  onTap: () => showWorkspaceMembersPopup(
                    context: context,
                    workspace: workspace,
                  ),
                ),
              ],
            ],
          ),
        ),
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
                  'Tanya jawab cerdas dari seluruh proyek & tugas',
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
        if (currentUser != null) ...[
          _sectionLabel(context, 'AKUN', secondaryLabel),
          Material(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.md),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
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
                      tab: WorkspaceTab.projects,
                      label: 'Projects',
                      icon: Icons.folder_outlined,
                      activeIcon: Icons.folder_rounded,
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
                          color: primaryInk,
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          color:
                              isDark ? AppPalette.synchroBlack : Colors.white,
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
