import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/auth/application/auth_service.dart';
import 'package:notify/features/auth/presentation/controllers/auth_controller.dart';
import 'package:notify/features/auth/presentation/widgets/auth_text_field.dart';

/// Layar Login dan Register untuk Notify.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isRegisterMode = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    final controller = ref.read(authControllerProvider.notifier);
    final success = _isRegisterMode
        ? await controller.signUp(
            email: _emailController.text,
            password: _passwordController.text,
            displayName: _nameController.text,
          )
        : await controller.signIn(
            email: _emailController.text,
            password: _passwordController.text,
          );

    if (!mounted || !success) return;

    if (_isRegisterMode) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Akun berhasil dibuat. Selamat datang di Notify!'),
        ),
      );
    }
    context.go('/');
  }

  void _toggleMode() {
    setState(() {
      _isRegisterMode = !_isRegisterMode;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authState = ref.watch(authControllerProvider);
    final authService = ref.watch(authServiceProvider);
    final isLoading = authState.isLoading;
    final errorMessage = authState.hasError ? authState.error.toString() : null;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  onDisposeAction: _isRegisterMode
                      ? AutofillContextAction.cancel
                      : AutofillContextAction.commit,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.edit_note_rounded,
                        size: 48,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        _isRegisterMode
                            ? 'Buat Akun Notify'
                            : 'Masuk ke Notify',
                        style: theme.textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _isRegisterMode
                            ? 'Mulai workspace catatan dan dokumen Anda.'
                            : 'Sinkronkan catatan Anda lintas perangkat.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      if (!SupabaseConfig.isConfigured) ...[
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  color: theme.colorScheme.secondary,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    'Supabase belum dikonfigurasi. Tambahkan '
                                    'SUPABASE_URL & SUPABASE_ANON_KEY via '
                                    '--dart-define untuk login cloud.',
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      if (errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.error_outline,
                                color: theme.colorScheme.onErrorContainer,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  errorMessage,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      if (_isRegisterMode) ...[
                        AuthTextField(
                          key: const ValueKey('auth_name_field'),
                          controller: _nameController,
                          label: 'Nama Tampilan',
                          hintText: 'Contoh: Gilang',
                          enabled: !isLoading,
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      AuthTextField(
                        key: const ValueKey('auth_email_field'),
                        controller: _emailController,
                        label: 'Email',
                        hintText: 'nama@email.com',
                        enabled: !isLoading,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: _isRegisterMode
                            ? null
                            : const [AutofillHints.email],
                        validator: authService.validateEmail,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AuthTextField(
                        key: const ValueKey('auth_password_field'),
                        controller: _passwordController,
                        label: 'Password',
                        hintText: 'Minimal 6 karakter',
                        enabled: !isLoading,
                        isPassword: true,
                        textInputAction: TextInputAction.done,
                        autofillHints: _isRegisterMode
                            ? null
                            : const [AutofillHints.password],
                        validator: authService.validatePassword,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      FilledButton(
                        onPressed: isLoading ? null : _submit,
                        child: isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _isRegisterMode ? 'Daftar' : 'Masuk',
                              ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextButton(
                        onPressed: isLoading ? null : _toggleMode,
                        child: Text(
                          _isRegisterMode
                              ? 'Sudah punya akun? Masuk'
                              : 'Belum punya akun? Daftar',
                        ),
                      ),
                      if (!SupabaseConfig.isConfigured)
                        TextButton(
                          onPressed: () => context.go('/'),
                          child: const Text('Lanjut tanpa login (Mode Lokal)'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
