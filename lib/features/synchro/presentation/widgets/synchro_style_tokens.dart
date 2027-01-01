import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';

/// Warna & ikon badge status bergaya Synchro (To-do, In Progress, In Review, Completed).
({Color bg, Color fg, String label, IconData icon}) synchroStatusStyle(
  SynchroTaskStatus status,
  bool isDark,
) {
  return switch (status) {
    SynchroTaskStatus.todo => (
        bg: isDark ? AppPalette.synchroSoftFillDark : const Color(0xFFF3F4F6),
        fg: isDark ? const Color(0xFFD4D4D8) : const Color(0xFF52525B),
        label: 'To-do',
        icon: Icons.adjust_rounded,
      ),
    SynchroTaskStatus.inProgress => (
        bg: isDark ? AppPalette.synchroBlueBgDark : AppPalette.synchroBlueBg,
        fg: isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg,
        label: 'In Progress',
        icon: Icons.donut_large_rounded,
      ),
    SynchroTaskStatus.review => (
        bg: isDark ? AppPalette.synchroPeachBgDark : const Color(0xFFFFF7ED),
        fg: isDark ? AppPalette.synchroPeachFgDark : const Color(0xFFD97706),
        label: 'In Review',
        icon: Icons.wb_sunny_outlined,
      ),
    SynchroTaskStatus.done => (
        bg: isDark ? AppPalette.synchroGreenBgDark : AppPalette.synchroGreenBg,
        fg: isDark ? AppPalette.synchroGreenFgDark : AppPalette.synchroGreenFg,
        label: 'Completed',
        icon: Icons.task_outlined,
      ),
  };
}

/// Warna badge prioritas (Urgent = coral-red pastel, Medium = amber pastel, Normal = neutral).
({Color bg, Color fg, String label}) synchroPriorityStyle(
  SynchroPriority priority,
  bool isDark,
) {
  return switch (priority) {
    SynchroPriority.urgent => (
        bg: isDark ? AppPalette.synchroRedBgDark : AppPalette.synchroRedBg,
        fg: isDark ? AppPalette.synchroRedFgDark : AppPalette.synchroRedFg,
        label: priority.label,
      ),
    SynchroPriority.medium => (
        bg: isDark ? AppPalette.synchroAmberBgDark : AppPalette.synchroAmberBg,
        fg: isDark ? AppPalette.synchroAmberFgDark : AppPalette.synchroAmberFg,
        label: priority.label,
      ),
    SynchroPriority.normal => (
        bg: isDark ? AppPalette.synchroSoftFillDark : const Color(0xFFF3F4F6),
        fg: isDark ? AppPalette.synchroMutedDark : const Color(0xFF52525B),
        label: priority.label,
      ),
  };
}

/// Warna bar progress mengikuti referensi Synchro Kanban (teal/emerald adaptif Light & Dark).
Color synchroProgressColor(
  int progress,
  SynchroTaskStatus status, {
  bool isDark = false,
}) {
  if (status == SynchroTaskStatus.done || progress >= 100) {
    return isDark ? AppPalette.synchroGreenFgDark : const Color(0xFF3E7B74);
  }
  if (progress <= 0) {
    return isDark ? AppPalette.synchroBarTrackDark : const Color(0xFFE5E7EB);
  }
  return isDark ? const Color(0xFF2DD4BF) : const Color(0xFF3E7B74);
}

/// Pasangan warna chip Assignee (indigo pastel, hijau mint pastel, amber pastel, peach).
({Color bg, Color fg}) synchroAssigneeChipColors(String name, bool isDark) {
  if (isDark) {
    const darkPairs = [
      (bg: Color(0xFF2B2145), fg: Color(0xFFC4B5FD)),
      (bg: Color(0xFF143326), fg: Color(0xFF86EFAC)),
      (bg: Color(0xFF3A2A14), fg: Color(0xFFFCD34D)),
      (bg: Color(0xFF1E293B), fg: Color(0xFF93C5FD)),
    ];
    return darkPairs[name.hashCode.abs() % darkPairs.length];
  }
  const lightPairs = [
    (bg: Color(0xFFEDE9FE), fg: Color(0xFF6D28D9)),
    (bg: Color(0xFFDCFCE7), fg: Color(0xFF15803D)),
    (bg: Color(0xFFFEF3C7), fg: Color(0xFFB45309)),
    (bg: Color(0xFFE0F2FE), fg: Color(0xFF0369A1)),
  ];
  return lightPairs[name.hashCode.abs() % lightPairs.length];
}

const List<String> _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatSynchroDueDate(DateTime date) {
  final local = date.toLocal();
  final month = _shortMonths[(local.month - 1).clamp(0, 11)];
  final day = local.day.toString().padLeft(2, '0');
  return '$month $day, ${local.year}';
}

String formatSynchroDayMonth(DateTime date) {
  final local = date.toLocal();
  final month = _shortMonths[(local.month - 1).clamp(0, 11)];
  return '${local.day} $month';
}

/// Pill status Synchro dengan dot indikator di sisi kiri (To-do, In Progress, In Review, Completed).
class SynchroStatusPill extends StatelessWidget {
  const SynchroStatusPill({
    super.key,
    required this.status,
    this.count,
    this.compact = false,
  });

  final SynchroTaskStatus status;
  final int? count;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final style = synchroStatusStyle(status, isDark);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: style.bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            style.icon,
            size: compact ? 13 : 15,
            color: style.fg,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              style.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: style.fg,
                fontSize: compact ? 11 : 12.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.25)
                    : Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: style.fg,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pill prioritas Synchro (Urgent, Medium, Normal).
class SynchroPriorityPill extends StatelessWidget {
  const SynchroPriorityPill({
    super.key,
    required this.priority,
    this.compact = false,
  });

  final SynchroPriority priority;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final style = synchroPriorityStyle(priority, isDark);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: style.bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        style.label,
        style: TextStyle(
          color: style.fg,
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Ikon sinyal 3-bar prioritas dalam kotak border seperti pada kartu Kanban referensi
/// (Urgent = 3 bar merah, Medium = 2 bar biru, Normal = bar abu-abu netral).
class SynchroPriorityBarsIcon extends StatelessWidget {
  const SynchroPriorityBarsIcon({
    super.key,
    required this.priority,
  });

  final SynchroPriority priority;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final inactiveColor =
        isDark ? const Color(0xFF3F3F46) : const Color(0xFFD4D4D8);

    final (activeCount, activeColor) = switch (priority) {
      SynchroPriority.urgent => (
          3,
          isDark ? AppPalette.synchroRedFgDark : AppPalette.synchroRedFg,
        ),
      SynchroPriority.medium => (
          2,
          isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg,
        ),
      SynchroPriority.normal => (
          1,
          isDark ? AppPalette.synchroMutedDark : const Color(0xFF71717A),
        ),
    };

    const heights = [5.0, 8.0, 11.0];

    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor, width: 1),
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Container(
              width: 2.5,
              height: heights[i],
              decoration: BoxDecoration(
                color: i < activeCount ? activeColor : inactiveColor,
                borderRadius: BorderRadius.circular(1.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tumpukan avatar kolaborator melingkar (overlap -6px) bergaya Synchro.
class SynchroAvatarStack extends StatelessWidget {
  const SynchroAvatarStack({
    super.key,
    required this.names,
    this.size = 24,
    this.maxVisible = 3,
    this.showOverflowCount = true,
  });

  final List<String> names;
  final double size;
  final int maxVisible;
  final bool showOverflowCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effective = names.isEmpty ? const ['G'] : names;
    final visible = effective.take(maxVisible).toList();
    final extra = effective.length - visible.length;
    final step = size * 0.68;
    final totalItems = visible.length + (showOverflowCount && extra > 0 ? 1 : 0);

    return SizedBox(
      height: size,
      width: size + (totalItems - 1) * step,
      child: Stack(
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(
              left: i * step,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: synchroAssigneeChipColors(visible[i], isDark).bg,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark ? AppPalette.synchroCardDark : Colors.white,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  visible[i].trim().isEmpty
                      ? 'U'
                      : visible[i].trim().substring(0, 1).toUpperCase(),
                  style: TextStyle(
                    color: synchroAssigneeChipColors(visible[i], isDark).fg,
                    fontSize: size * 0.42,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          if (showOverflowCount && extra > 0)
            Positioned(
              left: visible.length * step,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppPalette.synchroSoftFillDark
                      : const Color(0xFFF3F4F6),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark ? AppPalette.synchroCardDark : Colors.white,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  '+$extra',
                  style: TextStyle(
                    color: isDark
                        ? AppPalette.synchroWhite
                        : AppPalette.synchroBlack,
                    fontSize: size * 0.36,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Standar ukuran tombol & kontrol Synchro agar konsisten di Home, My Task, dan Card.
class SynchroControlSizes {
  const SynchroControlSizes._();

  static const double headerHeight = 36.0;
  static const double headerAvatarRadius = 18.0;
  static const double headerIconSize = 18.0;
  static const double compactHeight = 34.0;
}

/// Avatar profil pengguna seragam di header Home maupun My Task (36x36).
class SynchroHeaderAvatar extends StatelessWidget {
  const SynchroHeaderAvatar({
    super.key,
    required this.initials,
    required this.onTap,
  });

  final String initials;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

    return Tooltip(
      message: 'Buka menu navigasi',
      child: Semantics(
        button: true,
        label: 'Buka menu navigasi',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: CircleAvatar(
            radius: SynchroControlSizes.headerAvatarRadius,
            backgroundColor:
                isDark ? AppPalette.synchroSoftFillDark : primaryInk,
            child: Text(
              initials,
              style: TextStyle(
                color: isDark ? AppPalette.synchroWhite : Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol ikon kotak hairline seragam (36x36) di seluruh bar header.
class SynchroHeaderIconButton extends StatelessWidget {
  const SynchroHeaderIconButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    this.badgeColor,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData icon;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final iconColor =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: SynchroControlSizes.headerHeight,
          height: SynchroControlSizes.headerHeight,
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: IconButton(
            tooltip: tooltip,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(
              minWidth: SynchroControlSizes.headerHeight,
              minHeight: SynchroControlSizes.headerHeight,
            ),
            onPressed: onPressed,
            icon: Icon(
              icon,
              size: SynchroControlSizes.headerIconSize,
              color: iconColor,
            ),
          ),
        ),
        if (badgeColor != null)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: theme.scaffoldBackgroundColor,
                  width: 1.5,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Tombol CTA `+ Invite` seragam (tinggi 36px, padding 10px) di Home & My Task.
class SynchroInviteButton extends StatelessWidget {
  const SynchroInviteButton({
    super.key,
    required this.onPressed,
  });

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

    return Tooltip(
      message: 'Undang anggota',
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: AppPalette.ctaBg(isDark),
          foregroundColor: AppPalette.ctaFg(isDark),
          minimumSize: const Size(0, SynchroControlSizes.headerHeight),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.add_rounded, size: 15),
        label: const Text(
          'Invite',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Helper seragam untuk menampilkan popup modal Synchro terpusat (bukan bottom sheet)
/// dengan animasi scale + fade, sudut membulat 18px, dan batas dimensi responsif.
Future<T?> showSynchroPopupDialog<T>({
  required BuildContext context,
  required String barrierLabel,
  required WidgetBuilder builder,
  double maxWidth = 480,
  double maxHeight = 640,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    transitionBuilder: (dialogContext, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (dialogContext, _, _) {
      final theme = Theme.of(dialogContext);
      final isDark = theme.brightness == Brightness.dark;
      final cardBg =
          isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
      final borderColor =
          isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;

      return SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.of(dialogContext).viewInsets.bottom + 16,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth,
                maxHeight: maxHeight,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor, width: 1),
                  boxShadow: AppShadows.modal(isDark),
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: cardBg,
                  elevation: 0,
                  surfaceTintColor: Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: builder(dialogContext),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Header standar untuk popup modal Synchro: judul di kiri + tombol tutup `X` di kanan.
class SynchroPopupHeader extends StatelessWidget {
  const SynchroPopupHeader({
    super.key,
    required this.title,
    required this.onClose,
    this.trailing,
  });

  final String title;
  final VoidCallback onClose;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroSoftFillLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 13, 12, 11),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (trailing != null) ...[
                trailing!,
                const SizedBox(width: 8),
              ],
              IconButton(
                tooltip: 'Tutup',
                onPressed: onClose,
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: mutedInk,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: softFill,
                  minimumSize: const Size(30, 30),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: borderColor, width: 1),
                  ),
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, thickness: 1, color: borderColor),
      ],
    );
  }
}

/// Pembungkus label rapi di atas kotak input sehingga tidak ada teks label
/// yang menempel atau memotong garis tepi (*border*) input box.
class SynchroLabeledField extends StatelessWidget {
  const SynchroLabeledField({
    super.key,
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final labelColor =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: labelColor,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

/// Dialog konfirmasi aksi destruktif (mis. hapus tugas/meeting) untuk mencegah
/// kehilangan data tak disengaja (*Error Prevention*).
Future<bool> showSynchroConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Hapus',
  String cancelLabel = 'Batal',
  bool isDestructive = true,
}) async {
  final result = await showSynchroPopupDialog<bool>(
    context: context,
    barrierLabel: title,
    maxWidth: 400,
    maxHeight: 280,
    builder: (dialogContext) {
      final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
      final borderColor =
          isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
      final primaryInk =
          isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
      final mutedInk =
          isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SynchroPopupHeader(
            title: title,
            onClose: () => Navigator.of(dialogContext).pop(false),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  message,
                  style: TextStyle(
                    color: mutedInk,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primaryInk,
                        side: BorderSide(color: borderColor),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: Text(cancelLabel),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: isDestructive
                            ? AppPalette.synchroRedFg
                            : primaryInk,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: Text(confirmLabel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
  return result == true;
}

/// Wrapper kecil untuk memastikan `TextEditingController` dan resource milik dialog
/// baru di-`dispose()` saat widget dialog benar-benar unmount setelah animasi tutup.
class SynchroDisposableScope extends StatefulWidget {
  const SynchroDisposableScope({
    super.key,
    required this.onDispose,
    required this.child,
  });

  final VoidCallback onDispose;
  final Widget child;

  @override
  State<SynchroDisposableScope> createState() => _SynchroDisposableScopeState();
}

class _SynchroDisposableScopeState extends State<SynchroDisposableScope> {
  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
