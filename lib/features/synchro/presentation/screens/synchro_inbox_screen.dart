import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_task_detail_screen.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_create_sheets.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/widgets/synchro_task_detail_modal.dart';

/// Filter aktif pada panel `All Inbox`.
enum SynchroInboxFilter {
  all('Semua'),
  unread('Belum Dibaca'),
  mentions('@Mentions'),
  bookmarked('Bookmark');

  const SynchroInboxFilter(this.label);
  final String label;
}

/// Membuka halaman penuh Synchro Inbox dengan animasi slide+fade halus.
Future<void> openSynchroInboxScreen(BuildContext context) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, _, _) => const SynchroInboxScreen(),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.05, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

/// Halaman penuh Synchro Inbox mengikuti referensi desain Synchro (Dribbble):
/// - Mobile (`< 720dp`): tampilan penuh `All Inbox` (search, filter, unread dot,
///   bookmark emas, arsip) yang langsung membuka Detail Task/Project/Meeting saat diketuk.
/// - Tablet/Desktop (`>= 720dp`): split-view 2 kolom (`All Inbox` di kiri + Detail live di kanan).
class SynchroInboxScreen extends ConsumerStatefulWidget {
  const SynchroInboxScreen({super.key});

  @override
  ConsumerState<SynchroInboxScreen> createState() => _SynchroInboxScreenState();
}

class _SynchroInboxScreenState extends ConsumerState<SynchroInboxScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  SynchroInboxFilter _filter = SynchroInboxFilter.all;
  bool _showArchived = false;
  String? _selectedActivityId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatInboxTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(local.year, local.month, local.day);
    final diffDays = today.difference(target).inDays;

    if (diffDays == 0) {
      final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
      final minute = local.minute.toString().padLeft(2, '0');
      final period = local.hour >= 12 ? 'PM' : 'AM';
      return '${hour12.toString().padLeft(2, '0')}:$minute $period';
    }
    if (diffDays == 1) {
      return 'Yesterday';
    }
    return formatSynchroDayMonth(local);
  }

  Future<void> _openTargetOnMobile({
    required SynchroActivityModel activity,
    required List<SynchroTaskModel> tasks,
    required List<SynchroProjectModel> projects,
    required List<SynchroMeetingModel> meetings,
    required bool canEdit,
  }) async {
    await ref.read(inboxReadActivityIdsProvider.notifier).addId(activity.id);
    if (!mounted) return;

    if (activity.targetType == 'task') {
      final task = tasks.where((t) => t.id == activity.targetId).firstOrNull;
      if (task != null) {
        await openSynchroTaskDetailScreen(context, task);
        return;
      }
    } else if (activity.targetType == 'project') {
      final project =
          projects.where((p) => p.id == activity.targetId).firstOrNull;
      if (project != null) {
        await showSynchroProjectDetailModal(
          context: context,
          project: project,
        );
        return;
      }
    } else if (activity.targetType == 'meeting') {
      final meeting =
          meetings.where((m) => m.id == activity.targetId).firstOrNull;
      if (meeting != null) {
        await showMeetingDetailPopup(
          context: context,
          ref: ref,
          meeting: meeting,
          canEdit: canEdit,
        );
        return;
      }
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Item "${activity.targetTitle}" sudah tidak tersedia.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? AppPalette.synchroBgDark : AppPalette.synchroBgLight;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroSoftFillLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    final workspace = ref.watch(activeWorkspaceProvider).value;
    final activities =
        ref.watch(synchroActivitiesProvider).value ??
            const <SynchroActivityModel>[];
    final tasks =
        ref.watch(synchroTasksProvider).value ?? const <SynchroTaskModel>[];
    final projects =
        ref.watch(synchroProjectsProvider).value ??
            const <SynchroProjectModel>[];
    final meetings =
        ref.watch(synchroMeetingsProvider).value ??
            const <SynchroMeetingModel>[];
    final canEdit = ref.watch(activeWorkspaceRoleProvider).canEdit;
    final readIds = ref.watch(inboxReadActivityIdsProvider);
    final bookmarkedIds = ref.watch(inboxBookmarkedActivityIdsProvider);
    final archivedIds = ref.watch(inboxArchivedActivityIdsProvider);

    final activeActivities = activities
        .where((a) => _showArchived
            ? archivedIds.contains(a.id)
            : !archivedIds.contains(a.id))
        .toList();

    final unreadCount = activities
        .where((a) => !archivedIds.contains(a.id) && !readIds.contains(a.id))
        .length;

    final q = _query.trim().toLowerCase();
    final filtered = activeActivities.where((act) {
      switch (_filter) {
        case SynchroInboxFilter.all:
          break;
        case SynchroInboxFilter.unread:
          if (readIds.contains(act.id)) return false;
        case SynchroInboxFilter.mentions:
          if (!act.isMention) return false;
        case SynchroInboxFilter.bookmarked:
          if (!bookmarkedIds.contains(act.id)) return false;
      }
      if (q.isEmpty) return true;
      return act.actorName.toLowerCase().contains(q) ||
          act.actionText.toLowerCase().contains(q) ||
          act.targetTitle.toLowerCase().contains(q);
    }).toList();

    final selectedActivity = filtered
            .where((a) => a.id == _selectedActivityId)
            .firstOrNull ??
        (filtered.isNotEmpty ? filtered.first : null);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Tutup',
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                workspace?.name ?? 'Synchro',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: mutedInk,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 15,
                color: mutedInk,
              ),
            ),
            Icon(Icons.inbox_outlined, size: 16, color: primaryInk),
            const SizedBox(width: 5),
            Text(
              'Inbox',
              style: TextStyle(
                color: primaryInk,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          if (unreadCount > 0)
            IconButton(
              tooltip: 'Tandai semua sudah dibaca',
              onPressed: () {
                ref.read(inboxReadActivityIdsProvider.notifier).addAllIds(
                      activities
                          .where((a) => !archivedIds.contains(a.id))
                          .map((a) => a.id),
                    );
              },
              icon: Icon(Icons.done_all_rounded, size: 20, color: primaryInk),
            ),
          PopupMenuButton<String>(
            tooltip: 'Opsi Inbox',
            onSelected: (value) {
              if (value == 'mark_all_read') {
                ref.read(inboxReadActivityIdsProvider.notifier).addAllIds(
                      activities
                          .where((a) => !archivedIds.contains(a.id))
                          .map((a) => a.id),
                    );
              } else if (value == 'toggle_archive') {
                setState(() {
                  _showArchived = !_showArchived;
                  _selectedActivityId = null;
                });
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'mark_all_read',
                child: Row(
                  children: [
                    Icon(Icons.done_all_rounded, size: 17),
                    SizedBox(width: 8),
                    Text('Tandai semua sudah dibaca'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'toggle_archive',
                child: Row(
                  children: [
                    Icon(
                      _showArchived
                          ? Icons.inbox_outlined
                          : Icons.archive_outlined,
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _showArchived ? 'Kembali ke All Inbox' : 'Lihat Arsip',
                    ),
                  ],
                ),
              ),
            ],
            icon: Icon(Icons.more_horiz_rounded, color: primaryInk),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: borderColor),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 720;

            final inboxListPanel = _buildInboxListPane(
              theme: theme,
              isDark: isDark,
              isWide: isWide,
              cardBg: cardBg,
              softFill: softFill,
              borderColor: borderColor,
              primaryInk: primaryInk,
              mutedInk: mutedInk,
              unreadCount: unreadCount,
              filtered: filtered,
              selectedActivityId: selectedActivity?.id,
              readIds: readIds,
              bookmarkedIds: bookmarkedIds,
              tasks: tasks,
              projects: projects,
              meetings: meetings,
              canEdit: canEdit,
            );

            if (!isWide) {
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: inboxListPanel,
              );
            }

            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 360, child: inboxListPanel),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: borderColor, width: 1),
                        boxShadow: AppShadows.card(isDark),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _buildWideDetailPane(
                        activity: selectedActivity,
                        tasks: tasks,
                        projects: projects,
                        meetings: meetings,
                        canEdit: canEdit,
                        primaryInk: primaryInk,
                        mutedInk: mutedInk,
                        softFill: softFill,
                        borderColor: borderColor,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildInboxListPane({
    required ThemeData theme,
    required bool isDark,
    required bool isWide,
    required Color cardBg,
    required Color softFill,
    required Color borderColor,
    required Color primaryInk,
    required Color mutedInk,
    required int unreadCount,
    required List<SynchroActivityModel> filtered,
    required String? selectedActivityId,
    required Set<String> readIds,
    required Set<String> bookmarkedIds,
    required List<SynchroTaskModel> tasks,
    required List<SynchroProjectModel> projects,
    required List<SynchroMeetingModel> meetings,
    required bool canEdit,
  }) {
    final bookmarkFilterActive = _filter == SynchroInboxFilter.bookmarked;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppShadows.card(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header panel: All Inbox + Unread badge + 3 tombol kotak hairline (Filter, Bookmark, More)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          _showArchived ? 'Arsip Inbox' : 'All Inbox',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      if (!_showArchived && unreadCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: softFill,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: borderColor),
                          ),
                          child: Text(
                            '$unreadCount',
                            style: TextStyle(
                              color: primaryInk,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                PopupMenuButton<SynchroInboxFilter>(
                  tooltip: 'Filter Inbox',
                  onSelected: (f) => setState(() => _filter = f),
                  itemBuilder: (_) => [
                    for (final f in SynchroInboxFilter.values)
                      PopupMenuItem(
                        value: f,
                        child: Row(
                          children: [
                            Icon(
                              _filter == f
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Text(f.label),
                          ],
                        ),
                      ),
                  ],
                  child: _InboxToolbarSquare(
                    icon: Icons.filter_alt_outlined,
                    active: _filter != SynchroInboxFilter.all,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    primaryInk: primaryInk,
                    mutedInk: mutedInk,
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() {
                    _filter = bookmarkFilterActive
                        ? SynchroInboxFilter.all
                        : SynchroInboxFilter.bookmarked;
                  }),
                  child: Tooltip(
                    message: 'Filter Bookmark',
                    child: _InboxToolbarSquare(
                      icon: bookmarkFilterActive
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      active: bookmarkFilterActive,
                      activeIconColor: const Color(0xFFF59E0B),
                      cardBg: cardBg,
                      borderColor: borderColor,
                      primaryInk: primaryInk,
                      mutedInk: mutedInk,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() {
                    _showArchived = !_showArchived;
                    _selectedActivityId = null;
                  }),
                  child: Tooltip(
                    message: _showArchived ? 'Tampilkan Aktif' : 'Lihat Arsip',
                    child: _InboxToolbarSquare(
                      icon: _showArchived
                          ? Icons.unarchive_outlined
                          : Icons.inventory_2_outlined,
                      active: _showArchived,
                      cardBg: cardBg,
                      borderColor: borderColor,
                      primaryInk: primaryInk,
                      mutedInk: mutedInk,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Search Inbox...
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: SizedBox(
              height: 38,
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                style: TextStyle(color: primaryInk, fontSize: 12.5),
                decoration: InputDecoration(
                  hintText: 'Search Inbox...',
                  hintStyle: TextStyle(color: mutedInk, fontSize: 12.5),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 17,
                    color: mutedInk,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Bersihkan pencarian',
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: mutedInk,
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: softFill,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    borderSide: BorderSide(color: primaryInk),
                  ),
                ),
              ),
            ),
          ),

          // Filter Chips cepat: All | Unread | @Mentions | Bookmark
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in SynchroInboxFilter.values) ...[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          f.label,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        selected: _filter == f,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Divider(height: 1, thickness: 1, color: borderColor),

          // Daftar item Inbox
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.inbox_outlined,
                            size: 36,
                            color: mutedInk.withValues(alpha: 0.65),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _showArchived
                                ? 'Belum ada notifikasi di arsip.'
                                : switch (_filter) {
                                    SynchroInboxFilter.unread =>
                                      'Semua notifikasi sudah dibaca.',
                                    SynchroInboxFilter.mentions =>
                                      'Belum ada notifikasi @mention.',
                                    SynchroInboxFilter.bookmarked =>
                                      'Belum ada notifikasi yang dibookmark.',
                                    SynchroInboxFilter.all =>
                                      'Belum ada aktivitas masuk di workspace ini.',
                                  },
                            textAlign: TextAlign.center,
                            style: TextStyle(color: mutedInk, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      thickness: 0.7,
                      indent: 48,
                      color: borderColor.withValues(alpha: 0.6),
                    ),
                    itemBuilder: (_, idx) {
                      final act = filtered[idx];
                      final isRead = readIds.contains(act.id);
                      final isBookmarked = bookmarkedIds.contains(act.id);
                      final isSelected = isWide && selectedActivityId == act.id;
                      final avatarColors =
                          synchroAssigneeChipColors(act.actorName, isDark);
                      final initial = act.actorName.trim().isEmpty
                          ? 'S'
                          : act.actorName
                              .trim()
                              .substring(0, 1)
                              .toUpperCase();

                      return Material(
                        color: isSelected ? softFill : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            if (isWide) {
                              setState(() => _selectedActivityId = act.id);
                              ref
                                  .read(inboxReadActivityIdsProvider.notifier)
                                  .addId(act.id);
                            } else {
                              _openTargetOnMobile(
                                activity: act,
                                tasks: tasks,
                                projects: projects,
                                meetings: meetings,
                                canEdit: canEdit,
                              );
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: avatarColors.bg,
                                  child: Text(
                                    initial,
                                    style: TextStyle(
                                      color: avatarColors.fg,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text.rich(
                                        TextSpan(
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: primaryInk,
                                            fontSize: 12.5,
                                            height: 1.35,
                                          ),
                                          children: [
                                            TextSpan(
                                              text: '${act.actorName} ',
                                              style: TextStyle(
                                                fontWeight: isRead
                                                    ? FontWeight.w500
                                                    : FontWeight.w600,
                                              ),
                                            ),
                                            TextSpan(
                                              text: '${act.actionText} ',
                                              style: TextStyle(
                                                color: mutedInk,
                                              ),
                                            ),
                                            TextSpan(
                                              text: act.targetTitle,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _formatInboxTimestamp(act.createdAt),
                                          style: TextStyle(
                                            color: mutedInk,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        if (!isRead) ...[
                                          const SizedBox(width: 5),
                                          Container(
                                            width: 6.5,
                                            height: 6.5,
                                            decoration: const BoxDecoration(
                                              color: AppPalette.synchroOrange,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        InkWell(
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          onTap: () => ref
                                              .read(
                                                inboxBookmarkedActivityIdsProvider
                                                    .notifier,
                                              )
                                              .toggleId(act.id),
                                          child: Tooltip(
                                            message: isBookmarked
                                                ? 'Hapus bookmark'
                                                : 'Bookmark',
                                            child: Padding(
                                              padding: const EdgeInsets.all(2),
                                              child: Icon(
                                                isBookmarked
                                                    ? Icons.bookmark_rounded
                                                    : Icons
                                                        .bookmark_border_rounded,
                                                size: 16,
                                                color: isBookmarked
                                                    ? const Color(0xFFF59E0B)
                                                    : mutedInk.withValues(
                                                        alpha: 0.65,
                                                      ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        PopupMenuButton<String>(
                                          tooltip: 'Aksi item',
                                          padding: EdgeInsets.zero,
                                          iconSize: 16,
                                          onSelected: (action) {
                                            if (action == 'toggle_read') {
                                              final notifier = ref.read(
                                                inboxReadActivityIdsProvider
                                                    .notifier,
                                              );
                                              if (isRead) {
                                                notifier.removeId(act.id);
                                              } else {
                                                notifier.addId(act.id);
                                              }
                                            } else if (action == 'archive') {
                                              final notifier = ref.read(
                                                inboxArchivedActivityIdsProvider
                                                    .notifier,
                                              );
                                              if (_showArchived) {
                                                notifier.removeId(act.id);
                                              } else {
                                                notifier.addId(act.id);
                                              }
                                            }
                                          },
                                          itemBuilder: (_) => [
                                            PopupMenuItem(
                                              value: 'toggle_read',
                                              child: Text(
                                                isRead
                                                    ? 'Tandai belum dibaca'
                                                    : 'Tandai sudah dibaca',
                                              ),
                                            ),
                                            PopupMenuItem(
                                              value: 'archive',
                                              child: Text(
                                                _showArchived
                                                    ? 'Pulihkan ke Inbox'
                                                    : 'Arsipkan',
                                              ),
                                            ),
                                          ],
                                          child: Padding(
                                            padding: const EdgeInsets.all(2),
                                            child: Icon(
                                              Icons.more_horiz_rounded,
                                              size: 16,
                                              color: mutedInk,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildWideDetailPane({
    required SynchroActivityModel? activity,
    required List<SynchroTaskModel> tasks,
    required List<SynchroProjectModel> projects,
    required List<SynchroMeetingModel> meetings,
    required bool canEdit,
    required Color primaryInk,
    required Color mutedInk,
    required Color softFill,
    required Color borderColor,
  }) {
    if (activity == null) {
      return Center(
        child: Text(
          'Pilih salah satu item Inbox untuk melihat detailnya.',
          style: TextStyle(color: mutedInk, fontSize: 13.5),
        ),
      );
    }

    if (activity.targetType == 'task') {
      final task = tasks.where((t) => t.id == activity.targetId).firstOrNull;
      if (task != null) {
        return SynchroTaskDetailScreen(
          key: ValueKey('inbox_task_${task.id}'),
          taskId: task.id,
          initialTask: task,
          embedded: true,
        );
      }
    }

    if (activity.targetType == 'project') {
      final project =
          projects.where((p) => p.id == activity.targetId).firstOrNull;
      if (project != null) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      project.title,
                      style: TextStyle(
                        color: primaryInk,
                        fontSize: 21,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  SynchroPriorityPill(priority: project.priority),
                ],
              ),
              const SizedBox(height: 10),
              SynchroStatusPill(status: project.status, compact: true),
              const SizedBox(height: 14),
              if (project.description.isNotEmpty)
                Text(
                  project.description,
                  style: TextStyle(color: mutedInk, fontSize: 13.5),
                ),
              const SizedBox(height: 16),
              Text(
                'Progress: ${project.progress}% • Due ${formatSynchroDueDate(project.dueDate)}',
                style: TextStyle(
                  color: primaryInk,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => showSynchroProjectDetailModal(
                  context: context,
                  project: project,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('Buka Detail Proyek'),
              ),
            ],
          ),
        );
      }
    }

    if (activity.targetType == 'meeting') {
      final meeting =
          meetings.where((m) => m.id == activity.targetId).firstOrNull;
      if (meeting != null) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                meeting.title,
                style: TextStyle(
                  color: primaryInk,
                  fontSize: 21,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${formatSynchroDueDate(meeting.meetingDate)} • ${meeting.timeRange}',
                style: TextStyle(color: mutedInk, fontSize: 13.5),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => showMeetingDetailPopup(
                  context: context,
                  ref: ref,
                  meeting: meeting,
                  canEdit: canEdit,
                ),
                icon: const Icon(Icons.event_outlined, size: 16),
                label: const Text('Kelola Meeting'),
              ),
            ],
          ),
        );
      }
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Text(
            'Item "${activity.targetTitle}" sudah tidak tersedia di workspace.',
            textAlign: TextAlign.center,
            style: TextStyle(color: mutedInk, fontSize: 13),
          ),
        ),
      ),
    );
  }
}

class _InboxToolbarSquare extends StatelessWidget {
  const _InboxToolbarSquare({
    required this.icon,
    required this.active,
    required this.cardBg,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
    this.activeIconColor,
  });

  final IconData icon;
  final bool active;
  final Color cardBg;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;
  final Color? activeIconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: active ? primaryInk.withValues(alpha: 0.08) : cardBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: active ? (activeIconColor ?? primaryInk) : borderColor,
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: 16,
        color: active ? (activeIconColor ?? primaryInk) : mutedInk,
      ),
    );
  }
}
