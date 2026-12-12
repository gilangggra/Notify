import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/theme/app_theme.dart';

/// Provider router utama aplikasi.
final goRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        name: 'home',
        builder: (context, state) => const _CoreBootstrapScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const _AuthPlaceholderScreen(),
      ),
    ],
  );
});

class _CoreBootstrapScreen extends StatelessWidget {
  const _CoreBootstrapScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final supabaseReady = SupabaseConfig.isConfigured;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notify'),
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
                'Riverpod, GoRouter, AppTheme, dan konfigurasi Supabase '
                'sudah terpasang untuk Fase 1.',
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

class _AuthPlaceholderScreen extends StatelessWidget {
  const _AuthPlaceholderScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Auth (Step 2)'),
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Halaman Login/Register akan dibangun di Step 2.'),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton(
                  onPressed: () => context.go('/'),
                  child: const Text('Kembali ke Home'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
