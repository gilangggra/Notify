import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/auth/application/auth_service.dart';

/// Controller Riverpod untuk mengelola aksi login, register, dan logout.
class AuthController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    return _runAuthAction(
      () => ref.read(authServiceProvider).signIn(
            email: email,
            password: password,
          ),
    );
  }

  Future<bool> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    return _runAuthAction(
      () => ref.read(authServiceProvider).signUp(
            email: email,
            password: password,
            displayName: displayName,
          ),
    );
  }

  Future<bool> resetPassword(String email) async {
    return _runAuthAction(
      () => ref.read(authServiceProvider).resetPassword(email),
    );
  }

  Future<void> signOut() async {
    await _runAuthAction(
      () => ref.read(authServiceProvider).signOut(),
    );
  }

  Future<bool> _runAuthAction(Future<Object?> Function() action) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(action);
    if (!ref.mounted) return false;
    state = result.whenData((_) {});
    return !result.hasError;
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, void>(
  AuthController.new,
);
