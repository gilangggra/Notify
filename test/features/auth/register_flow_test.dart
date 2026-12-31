import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/auth/domain/auth_model.dart';
import 'package:notify/main.dart';

class _CapturingAuthRepository implements AuthRepository {
  String? signUpEmail;
  String? signUpPassword;
  String? signUpDisplayName;
  String? signInEmail;
  String? signInPassword;

  @override
  AppUser? get currentUser => null;

  @override
  Stream<AppUser?> watchAuthState() => const Stream.empty();

  @override
  Future<AppUser?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    signInEmail = email;
    signInPassword = password;
    return AppUser(id: 'u1', email: email);
  }

  @override
  Future<AppUser?> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    signUpEmail = email;
    signUpPassword = password;
    signUpDisplayName = displayName;
    return AppUser(id: 'u1', email: email, displayName: displayName);
  }

  @override
  Future<bool> signInWithGoogle() async => true;

  @override
  Future<AppUser?> updateProfile({
    required String displayName,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async =>
      AppUser(id: 'u1', email: 'u1@example.com', displayName: displayName);

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<String?> uploadAvatar({
    required Uint8List bytes,
    required String fileExtension,
    String? workspaceId,
  }) async =>
      null;

  @override
  Future<void> resetPasswordForEmail(String email) async {}

  @override
  Future<void> signOut() async {}
}

Future<void> _openRegister(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.login_outlined));
  await tester.pumpAndSettle();
  final toggle = find.text('Belum punya akun? Daftar');
  await tester.ensureVisible(toggle);
  await tester.tap(toggle);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('register mengirim password dari kolom password (bukan nama)',
      (WidgetTester tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = _CapturingAuthRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authRepositoryProvider.overrideWithValue(repo),
        ],
        child: const NotifyApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await _openRegister(tester);

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(3));
    await tester.enterText(fields.at(0), 'Gilang');
    await tester.enterText(fields.at(1), 'gilang@example.com');
    await tester.enterText(fields.at(2), 'RahasiaBanget1');

    final submit = find.widgetWithText(FilledButton, 'Daftar');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(repo.signUpEmail, 'gilang@example.com');
    expect(repo.signUpDisplayName, 'Gilang');
    expect(repo.signUpPassword, 'RahasiaBanget1');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(db.close);
  });

  testWidgets('bolak-balik mode login/daftar tidak menukar isi kolom',
      (WidgetTester tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = _CapturingAuthRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authRepositoryProvider.overrideWithValue(repo),
        ],
        child: const NotifyApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byIcon(Icons.login_outlined));
    await tester.pumpAndSettle();

    // Isi dulu di mode login, lalu pindah ke daftar.
    var fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), 'salah@example.com');
    await tester.enterText(fields.at(1), 'passwordSalah');

    final toggle = find.text('Belum punya akun? Daftar');
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(3));
    await tester.enterText(fields.at(0), 'Gilang');
    await tester.enterText(fields.at(1), 'gilang@example.com');
    await tester.enterText(fields.at(2), 'RahasiaBanget1');

    final submit = find.widgetWithText(FilledButton, 'Daftar');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(repo.signUpPassword, 'RahasiaBanget1');
    expect(repo.signUpDisplayName, 'Gilang');
    expect(repo.signUpEmail, 'gilang@example.com');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(db.close);
  });
}
