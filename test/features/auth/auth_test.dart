import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import 'package:notify/core/database/app_database.dart';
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
  });
}
