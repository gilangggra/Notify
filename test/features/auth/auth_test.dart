import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/connectivity_sync_service.dart';
import 'package:notify/features/auth/application/auth_service.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/domain/auth_model.dart';
import 'package:notify/main.dart';

class _FakeAuthRepository implements AuthRepository {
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
  }) async {
    _user = AppUser(id: 'user-1', email: email, displayName: 'Gilang');
    _controller.add(_user);
    return _user;
  }

  @override
  Future<AppUser?> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    if (email == 'existing@example.com') {
      throw const AuthException('User already registered');
    }
    _user = AppUser(id: 'user-2', email: email, displayName: displayName);
    _controller.add(_user);
    return _user;
  }

  String? lastResetEmail;
  String? lastUpdatedPassword;
  bool googleSignInCalled = false;

  void setInitialUser(AppUser user) {
    _user = user;
  }

  @override
  Future<bool> signInWithGoogle() async {
    googleSignInCalled = true;
    _user = const AppUser(
      id: 'google-1',
      email: 'gilang.google@example.com',
      displayName: 'Gilang Google',
    );
    _controller.add(_user);
    return true;
  }

  @override
  Future<AppUser?> updateProfile({
    required String displayName,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    _user = (_user ?? const AppUser(id: 'user-1', email: 'gilang@example.com'))
        .copyWith(
      displayName: displayName,
      avatarUrl: avatarUrl,
      clearAvatar: clearAvatar,
    );
    _controller.add(_user);
    return _user;
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    lastUpdatedPassword = newPassword;
  }

  @override
  Future<String?> uploadAvatar({
    required Uint8List bytes,
    required String fileExtension,
    String? workspaceId,
  }) async =>
      'https://example.com/avatar.$fileExtension';

  @override
  Future<void> resetPasswordForEmail(String email) async {
    lastResetEmail = email;
  }

  @override
  Future<void> signOut() async {
    _user = null;
    _controller.add(null);
  }
}

void main() {
  group('AuthService validation', () {
    late AuthService service;

    setUp(() {
      service = AuthService(_FakeAuthRepository());
    });

    test('rejects empty or invalid email', () {
      expect(service.validateEmail(''), isNotNull);
      expect(service.validateEmail('bukan-email'), isNotNull);
      expect(service.validateEmail('gilang@example.com'), isNull);
    });

    test('rejects short password', () {
      expect(service.validatePassword(''), isNotNull);
      expect(service.validatePassword('12345'), isNotNull);
      expect(service.validatePassword('123456'), isNull);
    });

    test('signIn and signUp delegate to repository', () async {
      final signedIn = await service.signIn(
        email: 'gilang@example.com',
        password: 'password123',
      );
      expect(signedIn?.email, 'gilang@example.com');

      final signedUp = await service.signUp(
        email: 'baru@example.com',
        password: 'password123',
        displayName: 'Baru',
      );
      expect(signedUp?.displayName, 'Baru');
    });

    test('maps duplicate email signUp error to friendly message', () async {
      await expectLater(
        service.signUp(
          email: 'existing@example.com',
          password: 'password123',
        ),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.message,
            'message',
            'Email ini sudah terdaftar. Silakan masuk.',
          ),
        ),
      );
    });

    test('validates displayName and password confirmation, and updates profile',
        () async {
      expect(service.validateDisplayName('  '), isNotNull);
      expect(service.validateDisplayName('Gilang R'), isNull);
      expect(service.validateConfirmPassword('abc', 'xyz'), isNotNull);
      expect(service.validateConfirmPassword('123456', '123456'), isNull);

      final updated = await service.updateProfile(displayName: 'Gilang Baru');
      expect(updated?.displayName, 'Gilang Baru');

      await expectLater(
        service.updatePassword(
          newPassword: 'password123',
          confirmPassword: 'berbeda123',
        ),
        throwsA(isA<AuthFailure>()),
      );

      await service.updatePassword(
        newPassword: 'passwordBaru1',
        confirmPassword: 'passwordBaru1',
      );

      expect(await service.signInWithGoogle(), isTrue);
    });
  });

  group('LoginScreen UI', () {
    testWidgets('navigates to login and toggles between sign in and register',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byIcon(Icons.login_outlined));
      await tester.pumpAndSettle();

      expect(find.text('Masuk ke Notify'), findsOneWidget);
      expect(find.text('Nama Tampilan'), findsNothing);

      final toggleButton = find.text('Belum punya akun? Daftar');
      await tester.ensureVisible(toggleButton);
      await tester.tap(toggleButton);
      await tester.pumpAndSettle();

      expect(find.text('Buat Akun Notify'), findsOneWidget);
      expect(find.text('Nama Tampilan'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets('shows inline validation errors when submitting empty form',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byIcon(Icons.login_outlined));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('Email wajib diisi.'), findsOneWidget);
      expect(find.text('Password wajib diisi.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets('Lupa Password dialog validates and sends reset email',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final fakeRepo = _FakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byIcon(Icons.login_outlined));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lupa Password?'));
      await tester.pumpAndSettle();
      expect(find.text('Reset Password'), findsOneWidget);

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'reset@example.com',
      );
      await tester.tap(find.text('Kirim Tautan'));
      await tester.pumpAndSettle();

      expect(fakeRepo.lastResetEmail, 'reset@example.com');
      expect(
        find.textContaining('Tautan reset password dikirim ke reset@example.com'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets('Google Sign-In button signs in via OAuth',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final fakeRepo = _FakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            preferencesGatewayProvider.overrideWithValue(
              InMemoryPreferencesGateway(),
            ),
            notificationGatewayProvider.overrideWithValue(
              InMemoryNotificationGateway(),
            ),
            connectivityGatewayProvider.overrideWithValue(
              InMemoryConnectivityGateway(),
            ),
            authRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byIcon(Icons.login_outlined));
      await tester.pumpAndSettle();

      final googleBtn = find.byKey(const ValueKey('auth_google_button'));
      await tester.ensureVisible(googleBtn);
      await tester.tap(googleBtn);
      await tester.pumpAndSettle();

      expect(fakeRepo.googleSignInCalled, isTrue);
      expect(fakeRepo.currentUser?.email, 'gilang.google@example.com');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets('Settings Edit Profil and Ubah Password update account',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final fakeRepo = _FakeAuthRepository()
        ..setInitialUser(
          const AppUser(
            id: 'user-1',
            email: 'gilang@example.com',
            displayName: 'Gilang Lama',
          ),
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            preferencesGatewayProvider.overrideWithValue(
              InMemoryPreferencesGateway(),
            ),
            notificationGatewayProvider.overrideWithValue(
              InMemoryNotificationGateway(),
            ),
            connectivityGatewayProvider.overrideWithValue(
              InMemoryConnectivityGateway(),
            ),
            authRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      // Buka tab Settings
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Gilang Lama'), findsOneWidget);

      // 1. Edit Profil lewat kartu akun di atas
      await tester.tap(find.text('Gilang Lama'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Profil'), findsWidgets);

      final nameField = find.byKey(const ValueKey('profile_display_name_field'));
      await tester.enterText(nameField, 'Gilang Ramadan');
      final saveBtn = find.byKey(const ValueKey('profile_save_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(fakeRepo.currentUser?.displayName, 'Gilang Ramadan');
      expect(find.text('Gilang Ramadan'), findsOneWidget);

      // 2. Ubah Password lewat menu AKUN
      final changePwdTile = find.text('Ubah Password');
      await tester.scrollUntilVisible(
        changePwdTile,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -140));
      await tester.pumpAndSettle();
      await tester.tap(changePwdTile);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('change_password_new_field')),
        'RahasiaBaru99',
      );
      await tester.enterText(
        find.byKey(const ValueKey('change_password_confirm_field')),
        'SalahKetik',
      );
      final submitPwd =
          find.byKey(const ValueKey('change_password_submit_button'));
      await tester.ensureVisible(submitPwd);
      await tester.tap(submitPwd);
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi password tidak cocok.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('change_password_confirm_field')),
        'RahasiaBaru99',
      );
      await tester.ensureVisible(submitPwd);
      await tester.tap(submitPwd);
      await tester.pumpAndSettle();

      expect(fakeRepo.lastUpdatedPassword, 'RahasiaBaru99');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
