import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/features/auth/domain/auth_model.dart';

/// Deep link redirect URL untuk alur OAuth mobile (Google Sign-In via Supabase).
const String notifyOAuthRedirectUrl = 'com.gilang.notify://login-callback';

/// Kontrak repositori autentikasi agar mudah di-test dan tidak terikat langsung ke UI.
abstract class AuthRepository {
  AppUser? get currentUser;
  Stream<AppUser?> watchAuthState();
  Future<AppUser?> signInWithEmail({
    required String email,
    required String password,
  });
  Future<AppUser?> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  });
  Future<bool> signInWithGoogle();
  Future<AppUser?> updateProfile({
    required String displayName,
    String? avatarUrl,
    bool clearAvatar = false,
  });
  Future<void> updatePassword(String newPassword);
  Future<String?> uploadAvatar({
    required Uint8List bytes,
    required String fileExtension,
    String? workspaceId,
  });
  Future<void> resetPasswordForEmail(String email);
  Future<void> signOut();
}

/// Implementasi AuthRepository menggunakan Supabase Auth.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  AppUser? get currentUser {
    final user = _client.auth.currentUser;
    return user == null ? null : AppUser.fromSupabase(user);
  }

  @override
  Stream<AppUser?> watchAuthState() {
    return _client.auth.onAuthStateChange.map((event) {
      final user = event.session?.user;
      return user == null ? null : AppUser.fromSupabase(user);
    });
  }

  @override
  Future<AppUser?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    final user = response.user;
    return user == null ? null : AppUser.fromSupabase(user);
  }

  @override
  Future<AppUser?> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final response = await _client.auth.signUp(
      email: email,
      password: password,
      data: displayName != null && displayName.trim().isNotEmpty
          ? {'display_name': displayName.trim()}
          : null,
    );
    final user = response.user;
    if (user != null && (user.identities?.isEmpty ?? false)) {
      // Saat konfirmasi email aktif, Supabase mengembalikan user dengan
      // identities kosong jika email sudah pernah terdaftar.
      throw const AuthException('User already registered');
    }
    return user == null ? null : AppUser.fromSupabase(user);
  }

  @override
  Future<bool> signInWithGoogle() async {
    return _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kIsWeb ? null : notifyOAuthRedirectUrl,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  @override
  Future<AppUser?> updateProfile({
    required String displayName,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    final cleanName = displayName.trim();
    final data = <String, dynamic>{
      'display_name': cleanName,
      'full_name': cleanName,
      if (clearAvatar)
        'avatar_url': null
      else if (avatarUrl != null)
        'avatar_url': avatarUrl.trim(),
    };
    final response = await _client.auth.updateUser(UserAttributes(data: data));
    final user = response.user;
    return user == null ? null : AppUser.fromSupabase(user);
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    await _client.auth.updateUser(UserAttributes(password: newPassword));
  }

  @override
  Future<String?> uploadAvatar({
    required Uint8List bytes,
    required String fileExtension,
    String? workspaceId,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null || workspaceId == null || workspaceId.isEmpty) {
      return null;
    }
    final ext = fileExtension.replaceAll('.', '').toLowerCase();
    final safeExt = ext.isEmpty ? 'jpg' : ext;
    final path =
        '$workspaceId/avatar_${user.id}_${DateTime.now().millisecondsSinceEpoch}.$safeExt';
    final contentType = switch (safeExt) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'image/jpeg',
    };
    await _client.storage.from('workspace-assets').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: true,
          ),
        );
    return _client.storage.from('workspace-assets').getPublicUrl(path);
  }

  @override
  Future<void> resetPasswordForEmail(String email) async {
    await _client.auth.resetPasswordForEmail(email);
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}

/// Fallback aman saat SUPABASE_URL / SUPABASE_ANON_KEY belum dikonfigurasi.
class UnconfiguredAuthRepository implements AuthRepository {
  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _user;

  @override
  AppUser? get currentUser => _user;

  @override
  Stream<AppUser?> watchAuthState() => _controller.stream;

  @override
  Future<AppUser?> signInWithEmail({
    required String email,
    required String password,
  }) {
    throw StateError(
      'Supabase belum dikonfigurasi. Jalankan dengan '
      '--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...',
    );
  }

  @override
  Future<AppUser?> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) {
    throw StateError(
      'Supabase belum dikonfigurasi. Jalankan dengan '
      '--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...',
    );
  }

  @override
  Future<bool> signInWithGoogle() {
    throw StateError(
      'Supabase belum dikonfigurasi. Login Google memerlukan koneksi cloud Supabase.',
    );
  }

  @override
  Future<AppUser?> updateProfile({
    required String displayName,
    String? avatarUrl,
    bool clearAvatar = false,
  }) {
    throw StateError(
      'Supabase belum dikonfigurasi. Pembaruan profil memerlukan akun cloud Supabase.',
    );
  }

  @override
  Future<void> updatePassword(String newPassword) {
    throw StateError(
      'Supabase belum dikonfigurasi. Ubah password memerlukan akun cloud Supabase.',
    );
  }

  @override
  Future<String?> uploadAvatar({
    required Uint8List bytes,
    required String fileExtension,
    String? workspaceId,
  }) async =>
      null;

  @override
  Future<void> resetPasswordForEmail(String email) {
    throw StateError(
      'Supabase belum dikonfigurasi. Reset password memerlukan koneksi cloud Supabase.',
    );
  }

  @override
  Future<void> signOut() async {
    _user = null;
    if (!_controller.isClosed) {
      _controller.add(null);
    }
  }

  void dispose() {
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (!SupabaseConfig.isConfigured) {
    final repo = UnconfiguredAuthRepository();
    ref.onDispose(repo.dispose);
    return repo;
  }
  return SupabaseAuthRepository(Supabase.instance.client);
});

final authStateProvider = StreamProvider<AppUser?>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return repository.watchAuthState();
});

final currentUserProvider = Provider<AppUser?>((ref) {
  final asyncUser = ref.watch(authStateProvider);
  return asyncUser.maybeWhen(
    data: (user) => user,
    orElse: () => ref.watch(authRepositoryProvider).currentUser,
  );
});
