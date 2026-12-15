import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/realtime_sync_service.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/portability_sheet.dart';
import 'package:notify/features/ai/presentation/widgets/workspace_qa_sheet.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:notify/features/workspace/presentation/widgets/global_search_sheet.dart';
import 'package:notify/features/workspace/presentation/widgets/page_template_sheet.dart';

/// Beranda utama bergaya iOS 18 Native HIG (Apple Notes, Reminders & Things 3):
/// Large Title, Spotlight Search + AI pill, Widget Kegiatan Hari Ini ala Apple Calendar,
/// Grid 2x2 Apple Reminders dengan counter, dan daftar Inset Grouped.
class HomeDashboardView extends ConsumerWidget {
  const HomeDashboardView({
    super.key,
    required this.onOpenDrawer,
    required this.onOpenWorkspaceSwitcher,
    required this.onOpenPresence,
  });

  final VoidCallback onOpenDrawer;
  final VoidCallback onOpenWorkspaceSwitcher;
  final VoidCallback onOpenPresence;

  void _openPage(WidgetRef ref, String pageId) {
    ref.read(selectedDatabaseIdProvider.notifier).select(null);
    ref.read(selectedPageIdProvider.notifier).select(pageId);
    ref.read(activeWorkspaceTabProvider.notifier).select(WorkspaceTab.pages);
  }

  void _openDatabase(WidgetRef ref, String databaseId) {
    ref.read(selectedDatabaseIdProvider.notifier).select(databaseId);
    ref
        .read(activeWorkspaceTabProvider.notifier)
        .select(WorkspaceTab.databases);
  }

  void _showTodayActivitiesSheet(
    BuildContext context,
    WidgetRef ref,
    TodayActivitiesSummary summary,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppPalette.iosBlueDark : AppPalette.iosBlue;
    final green = isDark ? AppPalette.iosGreenDark : AppPalette.iosGreen;
    final sepColor =
        isDark ? AppPalette.separatorDark : AppPalette.separatorLight;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor:
          isDark ? AppPalette.cardBgDark : AppPalette.groupedBgLight,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Kegiatan Hari Ini (${summary.dateLabel})',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (summary.items.isEmpty)
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color:
                        isDark ? const Color(0xFF2C2C2E) : AppPalette.cardBgLight,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: const Text(
                    'Belum ada checklist atau jadwal database untuk hari ini. '
                    'Buat checklist di halaman atau tambah baris dengan tanggal hari ini di Calendar/Table.',
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: Material(
                    color: isDark
                        ? const Color(0xFF2C2C2E)
                        : AppPalette.cardBgLight,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    clipBehavior: Clip.antiAlias,
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: summary.items.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 0.5,
                        thickness: 0.5,
                        indent: 52,
                        color: sepColor.withValues(alpha: 0.6),
                      ),
                      itemBuilder: (_, index) {
                        final item = summary.items[index];
                        return ListTile(
                          leading: Icon(
                            item.isDone
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: item.isDone ? green : accent,
                          ),
                          title: Text(
                            item.title,
                            style: item.isDone
                                ? const TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                  )
                                : null,
                          ),
                          subtitle: Text(item.sourceLabel),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: isDark
                                ? AppPalette.secondaryLabelDark
                                : AppPalette.secondaryLabelLight,
                          ),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            if (item.pageId != null) {
                              _openPage(ref, item.pageId!);
                            } else if (item.databaseId != null) {
                              _openDatabase(ref, item.databaseId!);
                            }
                          },
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final user = ref.watch(currentUserProvider);
    final workspace = ref.watch(activeWorkspaceProvider).value;
    final role = ref.watch(activeWorkspaceRoleProvider);
    final pages = ref.watch(activePagesProvider).value ?? const <PageNode>[];
    final databases =
        ref.watch(workspaceDatabasesProvider).value ?? const <DatabaseModel>[];
    final favoriteIds = ref.watch(favoritePageIdsProvider);
    final realtimeState = ref.watch(realtimeSyncCoordinatorProvider);
    final todaySummary = ref.watch(todayActivitiesProvider).value ??
        TodayActivitiesSummary(
          items: const [],
          dateLabel: formatShortIndonesianDate(DateTime.now()),
        );

    final greetingName = _resolveGreetingName(user?.displayName, user?.email);
    final iosBlue = isDark ? AppPalette.iosBlueDark : AppPalette.iosBlue;
    final iosOrange = isDark ? AppPalette.iosOrangeDark : AppPalette.iosOrange;
    final iosPurple = isDark ? AppPalette.iosPurpleDark : AppPalette.iosPurple;
    final iosGreen = isDark ? AppPalette.iosGreenDark : AppPalette.iosGreen;
    final iosRed = isDark ? AppPalette.iosRedDark : AppPalette.iosRed;
    final secondaryLabel =
        isDark ? AppPalette.secondaryLabelDark : AppPalette.secondaryLabelLight;
    final cardBg = isDark ? AppPalette.cardBgDark : AppPalette.cardBgLight;
    final searchFill =
        isDark ? AppPalette.searchFillDark : AppPalette.searchFillLight;
    final separatorColor =
        isDark ? AppPalette.separatorDark : AppPalette.separatorLight;

    final sortedPages = [...pages]
      ..sort((a, b) {
        final aFav = favoriteIds.contains(a.id) ? 0 : 1;
        final bFav = favoriteIds.contains(b.id) ? 0 : 1;
        if (aFav != bFav) return aFav.compareTo(bFav);
        return b.updatedAt.compareTo(a.updatedAt);
      });

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        6,
        AppSpacing.md,
        88,
      ),
      children: [
        // 1. iOS Large Title Header + Minimal Actions
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: onOpenWorkspaceSwitcher,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              workspace?.name ?? 'My Workspace',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: iosBlue,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 16,
                            color: iosBlue,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Text(
                    'Halo, $greetingName',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (realtimeState.isConnected ||
                realtimeState.onlineMembers.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _IosHeaderIconButton(
                  tooltip:
                      'Anggota online (${realtimeState.onlineMembers.length})',
                  onPressed: onOpenPresence,
                  icon: Icons.people_outline_rounded,
                  iconColor: iosBlue,
                  backgroundColor: cardBg,
                  badgeColor:
                      realtimeState.isConnected ? iosGreen : iosOrange,
                ),
              ),
            if (SupabaseConfig.isConfigured)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _IosHeaderIconButton(
                  tooltip: 'Sinkronkan',
                  onPressed: () =>
                      ref.read(workspaceControllerProvider.notifier).sync(),
                  icon: Icons.sync_rounded,
                  iconColor: iosBlue,
                  backgroundColor: cardBg,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _IosHeaderIconButton(
                  tooltip: 'Auth',
                  onPressed: () => context.go('/login'),
                  icon: Icons.login_outlined,
                  iconColor: iosBlue,
                  backgroundColor: cardBg,
                ),
              ),
            _IosHeaderIconButton(
              tooltip: 'Open navigation menu',
              onPressed: onOpenDrawer,
              icon: Icons.menu_rounded,
              iconColor: theme.colorScheme.onSurface,
              backgroundColor: cardBg,
            ),
          ],
        ),
        const SizedBox(height: 8),

        // 2. iOS Spotlight Search Bar + Tinted AI Mode Pill
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => showGlobalSearchSheet(context: context, ref: ref),
                borderRadius: BorderRadius.circular(11),
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  decoration: BoxDecoration(
                    color: searchFill,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 19,
                        color: secondaryLabel,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Search',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: secondaryLabel,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Tanya Workspace',
              child: Tooltip(
                message: 'Tanya Workspace',
                child: InkWell(
                  onTap: () => showWorkspaceQaSheet(context: context, ref: ref),
                  borderRadius: BorderRadius.circular(11),
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: iosBlue.withValues(alpha: isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome,
                          size: 15,
                          color: iosBlue,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'AI mode',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: iosBlue,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 3. Apple Calendar + Things 3 "Kegiatan Hari Ini" Widget Card
        _IosTodayWidgetCard(
          summary: todaySummary,
          pagesCount: pages.length,
          isDark: isDark,
          canEdit: role.canEdit,
          accentColor: iosBlue,
          redColor: iosRed,
          cardBg: cardBg,
          secondaryLabel: secondaryLabel,
          separatorColor: separatorColor,
          onOpenDetails: () =>
              _showTodayActivitiesSheet(context, ref, todaySummary),
          onPrimaryAction: () async {
            if (todaySummary.items.isNotEmpty) {
              _showTodayActivitiesSheet(context, ref, todaySummary);
              return;
            }
            if (pages.isNotEmpty) {
              _openPage(ref, sortedPages.first.id);
              return;
            }
            if (role.canEdit) {
              await ref
                  .read(workspaceControllerProvider.notifier)
                  .createPage();
            }
          },
        ),
        const SizedBox(height: 10),

        // 4. Apple Reminders 2x2 Smart Summary Grid
        Row(
          children: [
            Expanded(
              child: _IosReminderStatCard(
                label: 'Pages',
                countLabel: '${pages.length}',
                icon: Icons.description_rounded,
                circleColor: iosBlue,
                cardBg: cardBg,
                secondaryLabel: secondaryLabel,
                onTap: () => ref
                    .read(activeWorkspaceTabProvider.notifier)
                    .select(WorkspaceTab.pages),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _IosReminderStatCard(
                label: 'Database',
                countLabel: '${databases.length}',
                icon: Icons.table_chart_rounded,
                circleColor: iosOrange,
                cardBg: cardBg,
                secondaryLabel: secondaryLabel,
                onTap: () => ref
                    .read(activeWorkspaceTabProvider.notifier)
                    .select(WorkspaceTab.databases),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _IosReminderStatCard(
                label: 'Template',
                countLabel: '4',
                icon: Icons.auto_awesome_mosaic_rounded,
                circleColor: iosPurple,
                cardBg: cardBg,
                secondaryLabel: secondaryLabel,
                onTap: role.canEdit
                    ? () => showPageTemplatePickerSheet(context: context, ref: ref)
                    : () => ref
                        .read(activeWorkspaceTabProvider.notifier)
                        .select(WorkspaceTab.pages),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _IosReminderStatCard(
                label: 'Import',
                countLabel: 'MD',
                icon: Icons.upload_file_rounded,
                circleColor: iosGreen,
                cardBg: cardBg,
                secondaryLabel: secondaryLabel,
                onTap: role.canEdit
                    ? () => showWorkspaceImportSheet(context: context, ref: ref)
                    : () => showPagePortabilitySheet(
                          context: context,
                          ref: ref,
                          page: pages.isNotEmpty ? pages.first : null,
                          canEdit: false,
                        ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 5. Apple Notes / iOS Inset Grouped "Quick Actions" List
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Quick Actions',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(0, 26),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () => ref
                    .read(activeWorkspaceTabProvider.notifier)
                    .select(WorkspaceTab.pages),
                child: Text(
                  'See All',
                  style: TextStyle(
                    color: iosBlue,
                    fontWeight: FontWeight.w500,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: _buildInsetGroupedRows(
              context: context,
              ref: ref,
              pages: pages,
              sortedPages: sortedPages,
              databases: databases,
              favoriteIds: favoriteIds,
              canEdit: role.canEdit,
              iosBlue: iosBlue,
              iosOrange: iosOrange,
              iosPurple: iosPurple,
              secondaryLabel: secondaryLabel,
              separatorColor: separatorColor,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildInsetGroupedRows({
    required BuildContext context,
    required WidgetRef ref,
    required List<PageNode> pages,
    required List<PageNode> sortedPages,
    required List<DatabaseModel> databases,
    required Set<String> favoriteIds,
    required bool canEdit,
    required Color iosBlue,
    required Color iosOrange,
    required Color iosPurple,
    required Color secondaryLabel,
    required Color separatorColor,
  }) {
    final rows = <Widget>[];

    if (pages.isEmpty && databases.isEmpty) {
      if (canEdit) {
        rows.add(
          _IosGroupedRow(
            icon: Icons.note_add_rounded,
            circleColor: iosBlue,
            title: 'Buat Halaman Pertama',
            subtitle: 'Mulai catatan dengan block editor',
            trailingText: 'Baru',
            secondaryLabel: secondaryLabel,
            onTap: () =>
                ref.read(workspaceControllerProvider.notifier).createPage(),
          ),
        );
        rows.add(
          _IosGroupedRow(
            icon: Icons.auto_awesome_mosaic_rounded,
            circleColor: iosPurple,
            title: 'Dari Template',
            subtitle: 'Catatan Rapat, Brief Proyek, Review',
            trailingText: '4 siap',
            secondaryLabel: secondaryLabel,
            onTap: () =>
                showPageTemplatePickerSheet(context: context, ref: ref),
          ),
        );
      } else {
        rows.add(
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(
              'Belum ada halaman yang tersedia di workspace ini.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: secondaryLabel,
                  ),
            ),
          ),
        );
      }
    } else {
      for (final page in sortedPages.take(4)) {
        final isFav = favoriteIds.contains(page.id);
        rows.add(
          _IosGroupedRow(
            icon: isFav ? Icons.star_rounded : Icons.description_rounded,
            circleColor: isFav ? iosOrange : iosBlue,
            title: page.title,
            subtitle: isFav ? 'Halaman Favorit' : 'Catatan Workspace',
            trailingText: formatShortIndonesianDate(page.updatedAt),
            secondaryLabel: secondaryLabel,
            onTap: () => _openPage(ref, page.id),
          ),
        );
      }
      if (databases.isNotEmpty) {
        rows.add(
          _IosGroupedRow(
            icon: Icons.table_chart_rounded,
            circleColor: iosOrange,
            title: databases.first.title,
            subtitle: 'Database (${databases.length} tabel)',
            trailingText: 'Buka',
            secondaryLabel: secondaryLabel,
            onTap: () => _openDatabase(ref, databases.first.id),
          ),
        );
      }
    }

    // Sisipkan hairline separator khas iOS Inset Grouped antar baris
    final separated = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      separated.add(rows[i]);
      if (i < rows.length - 1) {
        separated.add(
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: 52,
            color: separatorColor.withValues(alpha: 0.6),
          ),
        );
      }
    }
    return separated;
  }

  String _resolveGreetingName(String? displayName, String? email) {
    final cleanName = displayName?.trim() ?? '';
    if (cleanName.isNotEmpty) return cleanName;
    final cleanEmail = email?.trim() ?? '';
    if (cleanEmail.isNotEmpty) {
      final at = cleanEmail.indexOf('@');
      return at > 0 ? cleanEmail.substring(0, at) : cleanEmail;
    }
    return 'Teman';
  }
}

class _IosHeaderIconButton extends StatelessWidget {
  const _IosHeaderIconButton({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    required this.iconColor,
    required this.backgroundColor,
    this.badgeColor,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: backgroundColor,
          ),
          child: IconButton(
            tooltip: tooltip,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: onPressed,
            icon: Icon(icon, size: 19, color: iconColor),
          ),
        ),
        if (badgeColor != null)
          Positioned(
            right: 1,
            top: 1,
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  width: 1.5,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Widget Card "Kegiatan Hari Ini" bergaya Apple Calendar + Things 3.
class _IosTodayWidgetCard extends StatelessWidget {
  const _IosTodayWidgetCard({
    required this.summary,
    required this.pagesCount,
    required this.isDark,
    required this.canEdit,
    required this.accentColor,
    required this.redColor,
    required this.cardBg,
    required this.secondaryLabel,
    required this.separatorColor,
    required this.onOpenDetails,
    required this.onPrimaryAction,
  });

  final TodayActivitiesSummary summary;
  final int pagesCount;
  final bool isDark;
  final bool canEdit;
  final Color accentColor;
  final Color redColor;
  final Color cardBg;
  final Color secondaryLabel;
  final Color separatorColor;
  final VoidCallback onOpenDetails;
  final VoidCallback onPrimaryAction;

  static const _shortMonths = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MEI',
    'JUN',
    'JUL',
    'AGT',
    'SEP',
    'OKT',
    'NOV',
    'DES',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final monthText = _shortMonths[now.month - 1];
    final dayText = '${now.day}';
    final firstItem = summary.items.isNotEmpty ? summary.items.first : null;
    final progressText = summary.totalCount > 0
        ? '${summary.completedCount}/${summary.totalCount} Selesai'
        : '$pagesCount Halaman';
    final ctaLabel = summary.items.isNotEmpty
        ? 'Lihat Agenda'
        : (pagesCount > 0
            ? 'Buka Catatan'
            : (canEdit ? 'Buat Catatan' : 'Lihat Catatan'));

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onOpenDetails,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  // Mini Apple Calendar Icon (header merah + angka tanggal tebal)
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF2C2C2E) : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: separatorColor.withValues(alpha: 0.55),
                        width: 0.8,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          color: redColor,
                          padding: const EdgeInsets.symmetric(vertical: 1.5),
                          alignment: Alignment.center,
                          child: Text(
                            monthText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 8,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              height: 1.1,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              dayText,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kegiatan Hari Ini',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          summary.totalCount > 0
                              ? '${summary.pendingCount} kegiatan aktif • ${summary.dateLabel}'
                              : summary.dateLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: secondaryLabel,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      progressText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accentColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(
                height: 0.5,
                thickness: 0.5,
                color: separatorColor.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    firstItem == null
                        ? Icons.event_note_outlined
                        : (firstItem.isDone
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded),
                    size: 18,
                    color: firstItem == null
                        ? secondaryLabel
                        : (firstItem.isDone
                            ? (isDark
                                ? AppPalette.iosGreenDark
                                : AppPalette.iosGreen)
                            : accentColor),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      firstItem == null
                          ? 'Belum ada kegiatan terjadwal hari ini'
                          : (summary.totalCount > 1
                              ? '${firstItem.title} (+${summary.totalCount - 1} lagi)'
                              : firstItem.title),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight:
                            firstItem != null ? FontWeight.w500 : FontWeight.w400,
                        color: firstItem != null
                            ? theme.colorScheme.onSurface
                            : secondaryLabel,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: onPrimaryAction,
                    style: FilledButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                    child: Text(
                      ctaLabel,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu ringkasan 2x2 bergaya Apple Reminders (ikon bulat warna iOS + angka tebal kanan atas).
class _IosReminderStatCard extends StatelessWidget {
  const _IosReminderStatCard({
    required this.label,
    required this.countLabel,
    required this.icon,
    required this.circleColor,
    required this.cardBg,
    required this.secondaryLabel,
    required this.onTap,
  });

  final String label;
  final String countLabel;
  final IconData icon;
  final Color circleColor;
  final Color cardBg;
  final Color secondaryLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: circleColor,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: Colors.white, size: 16),
                  ),
                  Text(
                    countLabel,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: secondaryLabel,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Baris daftar bergaya iOS Inset Grouped dengan ikon bulat berwarna dan chevron kanan.
class _IosGroupedRow extends StatelessWidget {
  const _IosGroupedRow({
    required this.icon,
    required this.circleColor,
    required this.title,
    required this.subtitle,
    required this.trailingText,
    required this.secondaryLabel,
    required this.onTap,
  });

  final IconData icon;
  final Color circleColor;
  final String title;
  final String subtitle;
  final String trailingText;
  final Color secondaryLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: circleColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: Colors.white, size: 17),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondaryLabel,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              trailingText,
              style: theme.textTheme.labelSmall?.copyWith(
                color: secondaryLabel,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 2),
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
