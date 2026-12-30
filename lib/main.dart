import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/router/app_router.dart';
import 'package:notify/core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseConfig.initialize();
  final notifications = LocalNotificationGateway();
  await notifications.initialize();
  await notifications.requestPermissions();

  runApp(const ProviderScope(child: NotifyApp()));
}

class NotifyApp extends ConsumerWidget {
  const NotifyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'Notify',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
