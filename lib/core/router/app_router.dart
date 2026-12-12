import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/presentation/screens/login_screen.dart';
import 'package:notify/features/workspace/presentation/screens/workspace_home_screen.dart';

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
        builder: (context, state) => const WorkspaceHomeScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
    ],
  );
});
