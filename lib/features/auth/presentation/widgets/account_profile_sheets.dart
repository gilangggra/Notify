import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/auth/application/auth_service.dart';
import 'package:notify/features/auth/domain/auth_model.dart';
import 'package:notify/features/auth/presentation/controllers/auth_controller.dart';
import 'package:notify/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Avatar lingkaran akun yang mendukung foto jaringan (`http/https`), file lokal,
/// atau fallback inisial huruf pertama secara aman.
class UserAvatarBadge extends StatelessWidget {
  const UserAvatarBadge({
    super.key,
    required this.initials,
    this.avatarUrl,
    this.size = 44,
    this.fontSize = 17,
  });

  final String initials;
  final String? avatarUrl;
  final double size;
  final double fontSize;

  ImageProvider<Object>? _resolveImage() {
    final raw = avatarUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return NetworkImage(raw);
    }
    if (!kIsWeb) {
      final file = File(raw);
      if (file.existsSync()) {
        return FileImage(file);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final image = _resolveImage();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: primaryInk,
        image: image != null
            ? DecorationImage(
                image: image,
                fit: BoxFit.cover,
              )
            : null,
      ),
      alignment: Alignment.center,
      child: image == null
          ? Text(
              initials,
              style: TextStyle(
                color: isDark ? AppPalette.synchroBlack : Colors.white,
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
              ),
            )
          : null,
    );
  }
}

/// Membuka popup Edit Profil (nama tampilan & foto avatar) untuk akun yang sedang login.
Future<void> showEditProfileDialog(
  BuildContext context,
  WidgetRef ref,
  AppUser user,
) {
  return showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: 'Edit Profil',
    maxWidth: 440,
    maxHeight: 540,
    builder: (dialogContext) => _EditProfileDialogBody(
      user: user,
      hostContext: context,
      onClose: () => Navigator.of(dialogContext).pop(),
    ),
  );
}

class _EditProfileDialogBody extends ConsumerStatefulWidget {
  const _EditProfileDialogBody({
    required this.user,
    required this.hostContext,
    required this.onClose,
  });

  final AppUser user;
  final BuildContext hostContext;
  final VoidCallback onClose;

  @override
  ConsumerState<_EditProfileDialogBody> createState() =>
      _EditProfileDialogBodyState();
}

class _EditProfileDialogBodyState
    extends ConsumerState<_EditProfileDialogBody> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  String? _avatarUrl;
  bool _clearAvatar = false;
  bool _uploadingAvatar = false;
  bool _saving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final initialName = widget.user.displayName?.trim().isNotEmpty == true
        ? widget.user.displayName!.trim()
        : (widget.user.email.contains('@')
            ? widget.user.email.split('@').first
            : widget.user.email);
    _nameCtrl = TextEditingController(text: initialName);
    _avatarUrl = widget.user.avatarUrl;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    setState(() {
      _errorText = null;
      _uploadingAvatar = true;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (!mounted || result == null || result.files.isEmpty) {
        return;
      }
      final picked = result.files.first;
      final ext = (picked.extension ?? 'jpg').toLowerCase();
      final bytes = picked.bytes ??
          (!kIsWeb && picked.path != null
              ? await File(picked.path!).readAsBytes()
              : null);

      String? resolvedUrl;
      if (bytes != null && bytes.isNotEmpty) {
        final workspaceId = ref.read(activeWorkspaceProvider).value?.id;
        resolvedUrl = await ref.read(authServiceProvider).uploadAvatar(
              bytes: bytes,
              fileExtension: ext,
              workspaceId: workspaceId,
            );
      }
      resolvedUrl ??= picked.path;

      if (!mounted) return;
      if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
        setState(() {
          _avatarUrl = resolvedUrl;
          _clearAvatar = false;
        });
      } else {
        setState(() {
          _errorText = 'Gagal membaca berkas gambar yang dipilih.';
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorText = 'Gagal mengunggah foto: $error');
    } finally {
      if (mounted) {
        setState(() => _uploadingAvatar = false);
      }
    }
  }

  Future<void> _save() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    setState(() {
      _saving = true;
      _errorText = null;
    });

    final ok = await ref.read(authControllerProvider.notifier).updateProfile(
          displayName: _nameCtrl.text.trim(),
          avatarUrl: _clearAvatar ? null : _avatarUrl,
          clearAvatar: _clearAvatar,
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (!ok) {
      final err = ref.read(authControllerProvider).error;
      setState(() => _errorText = err?.toString() ?? 'Gagal memperbarui profil.');
      return;
    }

    widget.onClose();
    if (widget.hostContext.mounted) {
      ScaffoldMessenger.of(widget.hostContext).showSnackBar(
        const SnackBar(content: Text('Profil berhasil diperbarui.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
    final authService = ref.watch(authServiceProvider);
    final currentText = _nameCtrl.text.trim();
    final initials = currentText.isNotEmpty
        ? currentText.substring(0, 1).toUpperCase()
        : (widget.user.email.isNotEmpty
            ? widget.user.email.substring(0, 1).toUpperCase()
            : 'N');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SynchroPopupHeader(
          title: 'Edit Profil',
          onClose: widget.onClose,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Column(
                      children: [
                        UserAvatarBadge(
                          initials: initials,
                          avatarUrl: _clearAvatar ? null : _avatarUrl,
                          size: 72,
                          fontSize: 28,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: (_uploadingAvatar || _saving)
                                  ? null
                                  : _pickAvatar,
                              icon: _uploadingAvatar
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.photo_camera_outlined,
                                      size: 16,
                                    ),
                              label: const Text('Pilih Foto'),
                            ),
                            if (!_clearAvatar &&
                                _avatarUrl != null &&
                                _avatarUrl!.isNotEmpty)
                              TextButton.icon(
                                onPressed: (_uploadingAvatar || _saving)
                                    ? null
                                    : () => setState(() {
                                          _avatarUrl = null;
                                          _clearAvatar = true;
                                        }),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 16,
                                ),
                                label: const Text('Hapus'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (_errorText != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        _errorText!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                  AuthTextField(
                    key: const ValueKey('profile_display_name_field'),
                    controller: _nameCtrl,
                    label: 'Nama Tampilan',
                    hintText: 'Masukkan nama Anda',
                    enabled: !_saving,
                    validator: authService.validateDisplayName,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Email akun: ${widget.user.email}',
                    style: theme.textTheme.bodySmall?.copyWith(color: mutedInk),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    key: const ValueKey('profile_save_button'),
                    onPressed: (_saving || _uploadingAvatar) ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Simpan Perubahan'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Membuka popup Ubah Password untuk akun yang sedang login.
Future<void> showChangePasswordDialog(
  BuildContext context,
  WidgetRef ref,
) {
  return showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: 'Ubah Password',
    maxWidth: 440,
    maxHeight: 460,
    builder: (dialogContext) => _ChangePasswordDialogBody(
      hostContext: context,
      onClose: () => Navigator.of(dialogContext).pop(),
    ),
  );
}

class _ChangePasswordDialogBody extends ConsumerStatefulWidget {
  const _ChangePasswordDialogBody({
    required this.hostContext,
    required this.onClose,
  });

  final BuildContext hostContext;
  final VoidCallback onClose;

  @override
  ConsumerState<_ChangePasswordDialogBody> createState() =>
      _ChangePasswordDialogBodyState();
}

class _ChangePasswordDialogBodyState
    extends ConsumerState<_ChangePasswordDialogBody> {
  final _formKey = GlobalKey<FormState>();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  bool _saving = false;
  String? _errorText;

  @override
  void dispose() {
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    setState(() {
      _saving = true;
      _errorText = null;
    });

    final ok = await ref.read(authControllerProvider.notifier).updatePassword(
          newPassword: _newPasswordCtrl.text,
          confirmPassword: _confirmPasswordCtrl.text,
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (!ok) {
      final err = ref.read(authControllerProvider).error;
      setState(() => _errorText = err?.toString() ?? 'Gagal mengubah password.');
      return;
    }

    widget.onClose();
    if (widget.hostContext.mounted) {
      ScaffoldMessenger.of(widget.hostContext).showSnackBar(
        const SnackBar(content: Text('Password berhasil diperbarui.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authService = ref.watch(authServiceProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SynchroPopupHeader(
          title: 'Ubah Password',
          onClose: widget.onClose,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorText != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        _errorText!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                  AuthTextField(
                    key: const ValueKey('change_password_new_field'),
                    controller: _newPasswordCtrl,
                    label: 'Password Baru',
                    hintText: 'Minimal 6 karakter',
                    isPassword: true,
                    enabled: !_saving,
                    validator: authService.validatePassword,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AuthTextField(
                    key: const ValueKey('change_password_confirm_field'),
                    controller: _confirmPasswordCtrl,
                    label: 'Konfirmasi Password Baru',
                    hintText: 'Ulangi password baru',
                    isPassword: true,
                    textInputAction: TextInputAction.done,
                    enabled: !_saving,
                    validator: (v) => authService.validateConfirmPassword(
                      v,
                      _newPasswordCtrl.text,
                    ),
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    key: const ValueKey('change_password_submit_button'),
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Simpan Password'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
