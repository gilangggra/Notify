import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/sync/connectivity_sync_service.dart';
import 'package:notify/core/theme/app_theme.dart';

/// Banner tipis di bagian atas layar utama yang hanya muncul saat perangkat offline,
/// sedang menyinkronkan, atau masih memiliki perubahan lokal yang menunggu sinkronisasi.
class OfflineSyncBanner extends ConsumerWidget {
  const OfflineSyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(connectivitySyncCoordinatorProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      child: status.shouldShowBanner
          ? _BannerBody(
              status: status,
              isDark: isDark,
              onSyncTap: () => ref
                  .read(connectivitySyncCoordinatorProvider.notifier)
                  .syncNow(),
            )
          : const SizedBox.shrink(),
    );
  }
}

class _BannerBody extends StatelessWidget {
  const _BannerBody({
    required this.status,
    required this.isDark,
    required this.onSyncTap,
  });

  final OfflineSyncStatus status;
  final bool isDark;
  final VoidCallback onSyncTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bool isOffline = !status.isOnline;
    final bool isSyncing = status.isSyncing;
    final int pending = status.pendingCount;

    final Color bgColor;
    final Color fgColor;
    final Color borderColor;
    final String message;

    if (isOffline) {
      bgColor = isDark ? const Color(0xFF332615) : const Color(0xFFFFF4E5);
      fgColor = isDark ? const Color(0xFFFFC168) : const Color(0xFF9A5200);
      borderColor = isDark ? const Color(0xFF5A3D18) : const Color(0xFFF7D5A8);
      message = pending > 0
          ? 'Mode Offline · $pending perubahan menunggu sinkron'
          : 'Mode Offline · Perubahan disimpan lokal';
    } else if (isSyncing) {
      bgColor = isDark ? const Color(0xFF172638) : const Color(0xFFEAF3FF);
      fgColor = isDark ? const Color(0xFF7CB7FF) : const Color(0xFF1458B8);
      borderColor = isDark ? const Color(0xFF28415E) : const Color(0xFFC5DEFF);
      message = pending > 0
          ? 'Menyinkronkan $pending perubahan ke cloud...'
          : 'Menyinkronkan data workspace...';
    } else {
      bgColor = isDark ? const Color(0xFF2B2418) : const Color(0xFFFFF7E8);
      fgColor = isDark ? const Color(0xFFFFCC80) : const Color(0xFF945700);
      borderColor = isDark ? const Color(0xFF4A3B22) : const Color(0xFFF2D7A8);
      message = '$pending perubahan belum tersinkron ke cloud';
    }

    return Semantics(
      liveRegion: true,
      label: message,
      child: Container(
        key: const ValueKey('offline_sync_banner'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: bgColor,
          border: Border(
            bottom: BorderSide(color: borderColor, width: 1),
          ),
        ),
        child: Row(
          children: [
            if (isSyncing)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: fgColor,
                ),
              )
            else
              Icon(
                isOffline
                    ? Icons.cloud_off_rounded
                    : Icons.cloud_upload_outlined,
                size: 16,
                color: fgColor,
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: fgColor,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (!isOffline && !isSyncing && pending > 0) ...[
              const SizedBox(width: 8),
              InkWell(
                onTap: onSyncTap,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: fgColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    'Sinkronkan',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: fgColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
