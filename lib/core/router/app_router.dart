import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/presentation/screens/login_screen.dart';
import 'package:notify/features/workspace/presentation/screens/shared_page_screen.dart';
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
        name: 'shared',
        builder: (context, state) => SharedPageScreen(
          token: state.pathParameters['token'] ?? '',
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
