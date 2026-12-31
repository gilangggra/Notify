import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/domain/auth_model.dart';

/// Exception khusus untuk validasi dan error autentikasi yang ramah pengguna.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Service / UseCase untuk validasi input dan alur autentikasi.
class AuthService {
  const AuthService(this._repository);

  final AuthRepository _repository;

  static final RegExp _emailRegex = RegExp(
    r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
  );

  String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Email wajib diisi.';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Format email tidak valid.';
    }
    return null;
  }

  String? validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) {
      return 'Password wajib diisi.';
    }
    if (password.length < 6) {
      return 'Password minimal 6 karakter.';
    }
    return null;
  }

  String? validateDisplayName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Nama tampilan wajib diisi.';
    }
    if (trimmed.length > 60) {
      return 'Nama tampilan maksimal 60 karakter.';
    }
    return null;
  }

  String? validateConfirmPassword(String? value, String newPassword) {
    final confirm = value ?? '';
    if (confirm.isEmpty) {
      return 'Konfirmasi password wajib diisi.';
    }
    if (confirm != newPassword) {
      return 'Konfirmasi password tidak cocok.';
    }
    return null;
  }

  Future<AppUser?> signIn({
    required String email,
    required String password,
  }) async {
    _ensureValidCredentials(email: email, password: password);
    try {
      return await _repository.signInWithEmail(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (error) {
      throw AuthFailure(_mapSupabaseError(error.message));
    } on StateError catch (error) {
      throw AuthFailure(error.message);
    }
  }

  Future<AppUser?> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    _ensureValidCredentials(email: email, password: password);
    try {
      return await _repository.signUpWithEmail(
        email: email.trim(),
        password: password,
        displayName: displayName,
      );
    } on AuthException catch (error) {
      throw AuthFailure(_mapSupabaseError(error.message));
    } on StateError catch (error) {
      throw AuthFailure(error.message);
    }
  }

  Future<bool> signInWithGoogle() async {
    try {
      return await _repository.signInWithGoogle();
    } on AuthException catch (error) {
      throw AuthFailure(_mapSupabaseError(error.message));
    } on StateError catch (error) {
      throw AuthFailure(error.message);
    }
  }

  Future<AppUser?> updateProfile({
    required String displayName,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    final nameError = validateDisplayName(displayName);
    if (nameError != null) {
      throw AuthFailure(nameError);
    }
    try {
      return await _repository.updateProfile(
        displayName: displayName.trim(),
        avatarUrl: avatarUrl,
        clearAvatar: clearAvatar,
      );
    } on AuthException catch (error) {
      throw AuthFailure(_mapSupabaseError(error.message));
    } on StateError catch (error) {
      throw AuthFailure(error.message);
    }
  }

  Future<void> updatePassword({
    required String newPassword,
    required String confirmPassword,
  }) async {
    final pwdError = validatePassword(newPassword);
    if (pwdError != null) {
      throw AuthFailure(pwdError);
    }
    final confirmError = validateConfirmPassword(confirmPassword, newPassword);
    if (confirmError != null) {
      throw AuthFailure(confirmError);
    }
    try {
      await _repository.updatePassword(newPassword);
    } on AuthException catch (error) {
      throw AuthFailure(_mapSupabaseError(error.message));
    } on StateError catch (error) {
      throw AuthFailure(error.message);
    }
  }

  Future<String?> uploadAvatar({
    required Uint8List bytes,
    required String fileExtension,
    String? workspaceId,
  }) async {
    try {
      return await _repository.uploadAvatar(
        bytes: bytes,
        fileExtension: fileExtension,
        workspaceId: workspaceId,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> resetPassword(String email) async {
    final emailError = validateEmail(email);
    if (emailError != null) {
      throw AuthFailure(emailError);
    }
    try {
      await _repository.resetPasswordForEmail(email.trim());
    } on AuthException catch (error) {
      throw AuthFailure(_mapSupabaseError(error.message));
    } on StateError catch (error) {
      throw AuthFailure(error.message);
    }
  }

  Future<void> signOut() async {
    await _repository.signOut();
  }

  void _ensureValidCredentials({
    required String email,
    required String password,
  }) {
    final emailError = validateEmail(email);
    if (emailError != null) {
      throw AuthFailure(emailError);
    }
    final passwordError = validatePassword(password);
    if (passwordError != null) {
      throw AuthFailure(passwordError);
    }
  }

  String _mapSupabaseError(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'Email atau password salah.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Email belum dikonfirmasi. Cek kotak masuk Anda.';
    }
    if (lower.contains('user already registered')) {
      return 'Email ini sudah terdaftar. Silakan masuk.';
    }
    if (lower.contains('same password') ||
        lower.contains('different from the old password')) {
      return 'Password baru harus berbeda dari password sebelumnya.';
    }
    if (lower.contains('provider is not enabled')) {
      return 'Login Google belum diaktifkan di pengaturan Supabase.';
    }
    return message;
  }
}

final authServiceProvider = Provider<AuthService>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return AuthService(repository);
});
