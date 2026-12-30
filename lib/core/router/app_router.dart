import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/ai/data/workspace_qa_repository.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/presentation/screens/login_screen.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/screens/workspace_home_screen.dart';

/// Provider router utama aplikasi dengan auth redirect guard.
///
/// Router dibuat SEKALI. Perubahan status login hanya memicu evaluasi ulang
/// `redirect` lewat [GoRouter.refreshListenable], tanpa mereset stack navigasi.
final goRouterProvider = Provider<GoRouter>((ref) {
  final authChanges = ValueNotifier<int>(0);
  ref.onDispose(authChanges.dispose);
  ref.listen(currentUserProvider, (_, _) => authChanges.value++);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: authChanges,
    redirect: (context, state) {
      if (!SupabaseConfig.isConfigured) {
        return null;
      }
      final currentUser = ref.read(currentUserProvider);
      final isLoggingIn = state.matchedLocation == '/login';
      final isPublicShared = state.matchedLocation.startsWith('/shared/');
      if (currentUser == null && !isLoggingIn && !isPublicShared) {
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
        builder: (context, state) => const WorkspaceHomeScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/shared/:token',
        name: 'shared-page',
        builder: (context, state) {
          final token = state.pathParameters['token'] ?? '';
          return _SharedPageViewerScreen(token: token);
        },
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _SharedPageViewerScreen extends ConsumerWidget {
  const _SharedPageViewerScreen({required this.token});

  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageAsync = ref.watch(sharedPageProvider(token));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Halaman Dibagikan'),
        leading: IconButton(
          tooltip: 'Beranda',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go('/'),
        ),
      ),
      body: pageAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text('Gagal memuat halaman: $err'),
          ),
        ),
        data: (page) {
          if (page == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Text('Halaman tidak ditemukan atau tidak lagi publik.'),
              ),
            );
          }
          final plainText = extractPlainTextFromContentJson(page.contentJson);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  page.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.md),
                SelectableText(
                  plainText.isEmpty ? '(Halaman kosong)' : plainText,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
