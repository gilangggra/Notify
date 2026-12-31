import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/notifications/notification_settings_sheet.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/connectivity_sync_service.dart';
import 'package:notify/core/sync/offline_sync_banner.dart';
import 'package:notify/core/sync/realtime_sync_service.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/ai/presentation/widgets/ai_assistant_sheet.dart';
import 'package:notify/features/ai/presentation/widgets/workspace_qa_sheet.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/presentation/controllers/auth_controller.dart';
import 'package:notify/features/auth/presentation/widgets/account_profile_sheets.dart';
import 'package:notify/features/synchro/data/synchro_inbox_cloud_sync.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_my_tasks_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_projects_board_view.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/home_dashboard_view.dart';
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
    ref.watch(notificationReminderCoordinatorProvider);
    ref.watch(synchroInboxSyncCoordinatorProvider);
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    PreferredSizeWidget? buildTabAppBar() {
      if (activeTab == WorkspaceTab.home ||
          activeTab == WorkspaceTab.myTask ||
          activeTab == WorkspaceTab.projects) {
        return null;
      }

      final titleText = switch (activeTab) {
        WorkspaceTab.home => 'Dashboard',
        WorkspaceTab.myTask => 'My Task',
        WorkspaceTab.projects => 'Projects',
        WorkspaceTab.settings => 'Setelan',
      };

      final isDark = Theme.of(context).brightness == Brightness.dark;
      final borderColor =
          isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;

      return AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 4,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 1,
            color: borderColor,
          ),
        ),
        leading: IconButton(
          tooltip: 'Open navigation menu',
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
          icon: const Icon(Icons.menu_rounded),
        ),
        title: Text(titleText),
        actions: [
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
          return KeyedSubtree(
            key: const ValueKey(WorkspaceTab.home),
            child: HomeDashboardView(
              onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
              onOpenWorkspaceSwitcher: () => showWorkspaceSwitcherSheet(
                context,
                ref,
                ref.read(activeWorkspaceProvider).value,
              ),
              onOpenPresence: _showPresenceSheet,
            ),
          );
        case WorkspaceTab.myTask:
          return KeyedSubtree(
            key: const ValueKey(WorkspaceTab.myTask),
            child: SynchroMyTasksTabView(
              onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
              onOpenWorkspaceSwitcher: () => showWorkspaceSwitcherSheet(
                context,
                ref,
                ref.read(activeWorkspaceProvider).value,
              ),
            ),
          );
        case WorkspaceTab.projects:
          return KeyedSubtree(
            key: const ValueKey(WorkspaceTab.projects),
            child: SynchroProjectsBoardView(
              canEdit: role.canEdit,
              onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
            ),
          );
        case WorkspaceTab.settings:
          return const KeyedSubtree(
            key: ValueKey(WorkspaceTab.settings),
            child: _SettingsTabBody(),
          );
      }
    }

    return Scaffold(
      key: _scaffoldKey,
      appBar: buildTabAppBar(),
      drawer: WorkspaceDrawer(
        onOpenAiSettings: () =>
            showGeminiApiKeyDialog(context: context, ref: ref),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const OfflineSyncBanner(),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: buildBody(),
              ),
            ),
          ],
        ),
      ),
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

class _SettingsTabBody extends ConsumerWidget {
  const _SettingsTabBody();

  Widget _synchroIconBadge(IconData icon, Color bg, Color fg) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: fg, size: 17),
    );
  }

  Widget _sectionLabel(BuildContext context, String text, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
      ),
    );
  }

  Widget _settingsCard({
    required Color cardBg,
    required Color borderColor,
    required bool isDark,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroSoftFillLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    final blueBg = isDark ? AppPalette.synchroBlueBgDark : AppPalette.synchroBlueBg;
    final blueFg = isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg;
    final greenBg =
        isDark ? AppPalette.synchroGreenBgDark : AppPalette.synchroGreenBg;
    final greenFg =
        isDark ? AppPalette.synchroGreenFgDark : AppPalette.synchroGreenFg;
    final purpleBg =
        isDark ? AppPalette.synchroPurpleBgDark : AppPalette.synchroPurpleBg;
    final purpleFg =
        isDark ? AppPalette.synchroPurpleFgDark : AppPalette.synchroPurpleFg;
    final peachBg =
        isDark ? AppPalette.synchroPeachBgDark : AppPalette.synchroPeachBg;
    final peachFg =
        isDark ? AppPalette.synchroPeachFgDark : AppPalette.synchroPeachFg;
    final redBg = isDark ? AppPalette.synchroRedBgDark : AppPalette.synchroRedBg;
    final redFg = isDark ? AppPalette.synchroRedFgDark : AppPalette.synchroRedFg;

    final workspace = ref.watch(activeWorkspaceProvider).value;
    final role = ref.watch(activeWorkspaceRoleProvider);
    final themeMode = ref.watch(themeModeProvider);
    final notifSettings = ref.watch(notificationSettingsProvider);
    final syncStatus = ref.watch(connectivitySyncCoordinatorProvider);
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
          height: 1,
          thickness: 1,
          indent: 60,
          color: borderColor,
        );

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        104,
      ),
      children: [
        _settingsCard(
          cardBg: cardBg,
          borderColor: borderColor,
          isDark: isDark,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 6,
            ),
            leading: UserAvatarBadge(
              initials: initials,
              avatarUrl: currentUser?.avatarUrl,
              size: 44,
              fontSize: 17,
            ),
            title: Text(
              accountTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              accountSubtitle,
              style: theme.textTheme.bodySmall?.copyWith(color: mutedInk),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: mutedInk,
            ),
            onTap: currentUser == null
                ? () => context.go('/login')
                : () => showEditProfileDialog(context, ref, currentUser),
          ),
        ),
        _sectionLabel(context, 'WORKSPACE', mutedInk),
        _settingsCard(
          cardBg: cardBg,
          borderColor: borderColor,
          isDark: isDark,
          child: Column(
            children: [
              ListTile(
                leading: _synchroIconBadge(
                  Icons.workspaces_rounded,
                  blueBg,
                  blueFg,
                ),
                title: const Text('Workspace Aktif'),
                subtitle: Text(
                  workspace?.name ?? 'My Workspace',
                  style: TextStyle(color: mutedInk),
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
                        color: softFill,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: borderColor),
                      ),
                      child: Text(
                        role.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primaryInk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, color: mutedInk),
                  ],
                ),
                onTap: () =>
                    showWorkspaceSwitcherSheet(context, ref, workspace),
              ),
              if (workspace != null) ...[
                hairline(),
                ListTile(
                  leading: _synchroIconBadge(
                    Icons.group_rounded,
                    greenBg,
                    greenFg,
                  ),
                  title: const Text('Anggota & Hak Akses'),
                  subtitle: Text(
                    'Undang rekan atau ubah peran RBAC',
                    style: TextStyle(color: mutedInk),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: mutedInk),
                  onTap: () => showWorkspaceMembersPopup(
                    context: context,
                    workspace: workspace,
                  ),
                ),
              ],
              hairline(),
              ListTile(
                leading: _synchroIconBadge(
                  !syncStatus.isOnline
                      ? Icons.cloud_off_rounded
                      : (syncStatus.isSyncing
                          ? Icons.sync_rounded
                          : Icons.cloud_done_outlined),
                  !syncStatus.isOnline ? peachBg : greenBg,
                  !syncStatus.isOnline ? peachFg : greenFg,
                ),
                title: const Text('Status Sinkronisasi'),
                subtitle: Text(
                  !syncStatus.isOnline
                      ? (syncStatus.pendingCount > 0
                          ? 'Offline · ${syncStatus.pendingCount} perubahan tertunda'
                          : 'Offline · Disimpan lokal')
                      : syncStatus.isSyncing
                          ? 'Sedang menyinkronkan...'
                          : syncStatus.pendingCount > 0
                              ? 'Online · ${syncStatus.pendingCount} perubahan menunggu'
                              : 'Online · Semua data tersinkron',
                  style: TextStyle(color: mutedInk),
                ),
                trailing: syncStatus.isSyncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.refresh_rounded, color: mutedInk, size: 20),
                onTap: (!syncStatus.isOnline || syncStatus.isSyncing)
                    ? null
                    : () => ref
                        .read(connectivitySyncCoordinatorProvider.notifier)
                        .syncNow(),
              ),
            ],
          ),
        ),
        _sectionLabel(context, 'TAMPILAN & AI', mutedInk),
        _settingsCard(
          cardBg: cardBg,
          borderColor: borderColor,
          isDark: isDark,
          child: Column(
            children: [
              ListTile(
                leading: _synchroIconBadge(
                  switch (themeMode) {
                    ThemeMode.light => Icons.light_mode_rounded,
                    ThemeMode.dark => Icons.dark_mode_rounded,
                    ThemeMode.system => Icons.brightness_auto_rounded,
                  },
                  softFill,
                  primaryInk,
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
                        color: mutedInk,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, color: mutedInk),
                  ],
                ),
                onTap: () => showThemePickerDialog(context, ref),
              ),
              hairline(),
              ListTile(
                leading: _synchroIconBadge(
                  notifSettings.enabled
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_outlined,
                  blueBg,
                  blueFg,
                ),
                title: const Text('Notifikasi & Pengingat'),
                subtitle: Text(
                  notifSettings.enabled
                      ? 'Aktif · ${notifSettings.leadLabel}'
                      : 'Nonaktif',
                  style: TextStyle(color: mutedInk),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: mutedInk),
                onTap: () => showNotificationSettingsDialog(context, ref),
              ),
              hairline(),
              ListTile(
                leading: _synchroIconBadge(
                  Icons.auto_awesome,
                  purpleBg,
                  purpleFg,
                ),
                title: const Text('Tanya Workspace (AI Q&A)'),
                subtitle: Text(
                  'Tanya jawab cerdas dari seluruh proyek & tugas',
                  style: TextStyle(color: mutedInk),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: mutedInk),
                onTap: () => showWorkspaceQaSheet(context: context, ref: ref),
              ),
              hairline(),
              ListTile(
                leading: _synchroIconBadge(
                  Icons.key_rounded,
                  peachBg,
                  peachFg,
                ),
                title: const Text('Pengaturan AI (Gemini)'),
                subtitle: Text(
                  'Atur Gemini API Key pribadi (BYOK)',
                  style: TextStyle(color: mutedInk),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: mutedInk),
                onTap: () =>
                    showGeminiApiKeyDialog(context: context, ref: ref),
              ),
            ],
          ),
        ),
        if (currentUser != null) ...[
          _sectionLabel(context, 'AKUN', mutedInk),
          _settingsCard(
            cardBg: cardBg,
            borderColor: borderColor,
            isDark: isDark,
            child: Column(
              children: [
                ListTile(
                  leading: _synchroIconBadge(
                    Icons.person_outline_rounded,
                    blueBg,
                    blueFg,
                  ),
                  title: const Text('Edit Profil'),
                  subtitle: Text(
                    'Ubah nama tampilan dan foto avatar',
                    style: TextStyle(color: mutedInk),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: mutedInk),
                  onTap: () => showEditProfileDialog(context, ref, currentUser),
                ),
                hairline(),
                ListTile(
                  leading: _synchroIconBadge(
                    Icons.lock_outline_rounded,
                    purpleBg,
                    purpleFg,
                  ),
                  title: const Text('Ubah Password'),
                  subtitle: Text(
                    'Perbarui kata sandi akun Anda',
                    style: TextStyle(color: mutedInk),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: mutedInk),
                  onTap: () => showChangePasswordDialog(context, ref),
                ),
                hairline(),
                ListTile(
                  leading: _synchroIconBadge(Icons.logout_rounded, redBg, redFg),
                  title: Text(
                    'Keluar Akun',
                    style: TextStyle(
                      color: redFg,
                      fontWeight: FontWeight.w600,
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
                    await ref.read(authControllerProvider.notifier).signOut();
                  },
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
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onSelectTab(tab);
            },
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
                    child: Semantics(
                      button: true,
                      label: 'Buat Baru',
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onTapCreate();
                        },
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
