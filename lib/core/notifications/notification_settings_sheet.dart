import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';

/// Popup pengaturan Notifikasi & Pengingat Notify di tab Settings.
Future<void> showNotificationSettingsDialog(
  BuildContext context,
  WidgetRef ref,
) {
  return showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: 'Notifikasi & Pengingat',
    maxWidth: 460,
    maxHeight: 580,
    builder: (dialogContext) => Consumer(
      builder: (dialogContext, ref, _) {
        final theme = Theme.of(dialogContext);
        final isDark = theme.brightness == Brightness.dark;
        final settings = ref.watch(notificationSettingsProvider);
        final notifier = ref.read(notificationSettingsProvider.notifier);
        final notifService = ref.read(notificationServiceProvider);
        final mutedInk =
            isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
        final borderColor = isDark
            ? AppPalette.synchroBorderDark
            : AppPalette.synchroBorderLight;

        const leadOptions = <(int, String)>[
          (15, '15 menit'),
          (30, '30 menit'),
          (60, '1 jam'),
          (1440, '1 hari'),
        ];

        Future<void> toggleMaster(bool value) async {
          if (value) {
            await notifService.requestPermissions();
          }
          await notifier.update(settings.copyWith(enabled: value));
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SynchroPopupHeader(
              title: 'Notifikasi & Pengingat',
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Aktifkan Notifikasi',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        'Terima pengingat deadline, rapat, dan @mention',
                        style: TextStyle(color: mutedInk, fontSize: 12.5),
                      ),
                      value: settings.enabled,
                      onChanged: toggleMaster,
                    ),
                    Divider(height: 16, color: borderColor),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Pengingat Deadline Tugas'),
                      subtitle: Text(
                        'Otomatis dibatalkan saat tugas selesai',
                        style: TextStyle(color: mutedInk, fontSize: 12.5),
                      ),
                      value: settings.taskRemindersEnabled,
                      onChanged: settings.enabled
                          ? (v) => notifier.update(
                                settings.copyWith(taskRemindersEnabled: v),
                              )
                          : null,
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Pengingat Jadwal Rapat'),
                      subtitle: Text(
                        'Notifikasi sebelum rapat dimulai',
                        style: TextStyle(color: mutedInk, fontSize: 12.5),
                      ),
                      value: settings.meetingRemindersEnabled,
                      onChanged: settings.enabled
                          ? (v) => notifier.update(
                                settings.copyWith(meetingRemindersEnabled: v),
                              )
                          : null,
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Notifikasi @Mention & Aktivitas'),
                      subtitle: Text(
                        'Pemberitahuan instan dari pembaruan tim Realtime',
                        style: TextStyle(color: mutedInk, fontSize: 12.5),
                      ),
                      value: settings.mentionAlertsEnabled,
                      onChanged: settings.enabled
                          ? (v) => notifier.update(
                                settings.copyWith(mentionAlertsEnabled: v),
                              )
                          : null,
                    ),
                    Divider(height: 20, color: borderColor),
                    Text(
                      'Waktu Pengingat Sebelum Acara',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (minutes, label) in leadOptions)
                          ChoiceChip(
                            label: Text(label),
                            selected: settings.leadMinutes == minutes,
                            onSelected: settings.enabled
                                ? (_) => notifier.update(
                                      settings.copyWith(leadMinutes: minutes),
                                    )
                                : null,
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    OutlinedButton.icon(
                      onPressed: settings.enabled
                          ? () async {
                              await notifService.sendTestNotification();
                              if (!dialogContext.mounted) return;
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                const SnackBar(
                                  content: Text('Notifikasi uji telah dikirim.'),
                                ),
                              );
                            }
                          : null,
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: const Text('Kirim Notifikasi Uji'),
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
