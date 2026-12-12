import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/presentation/controllers/auth_controller.dart';
import 'package:notify/features/auth/presentation/screens/login_screen.dart';

/// Provider router utama aplikasi dengan auth redirect guard.
final goRouterProvider = Provider<GoRouter>((ref) {
  final currentUser = ref.watch(currentUserProvider);

  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      if (!SupabaseConfig.isConfigured) {
        return null;
      }
      final isLoggingIn = state.matchedLocation == '/login';
      if (currentUser == null && !isLoggingIn) {
        return '/login';
      }
      if (currentUser != null && isLoggingIn) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        name: 'home',
        builder: (context, state) => const _CoreBootstrapScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
    ],
  );
});

class _CoreBootstrapScreen extends ConsumerWidget {
  const _CoreBootstrapScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final supabaseReady = SupabaseConfig.isConfigured;
    final currentUser = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notify'),
        actions: [
          if (currentUser != null)
            IconButton(
              tooltip: 'Keluar',
              onPressed: () {
                ref.read(authControllerProvider.notifier).signOut();
              },
              icon: const Icon(Icons.logout_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Core Foundation Ready',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Riverpod, GoRouter, AppTheme, dan fitur Auth sudah terpasang '
                'untuk Fase 1.',
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: AppSpacing.lg),
              Card(
                child: ListTile(
                  leading: Icon(
                    supabaseReady
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_off_outlined,
                    color: supabaseReady
                        ? theme.colorScheme.primary
                        : theme.colorScheme.secondary,
                  ),
                  title: const Text('Status Supabase'),
                  subtitle: Text(
                    supabaseReady
                        ? 'Terkonfigurasi via --dart-define'
                        : 'Mode lokal (SUPABASE_URL & ANON_KEY belum diisi)',
                  ),
                ),
              ),
              if (currentUser != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(currentUser.displayName ?? currentUser.email),
                    subtitle: Text(currentUser.email),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                onPressed: () => context.go('/login'),
                icon: const Icon(Icons.login_outlined),
                label: const Text('Preview Rute Auth'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
