import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';

/// Menampilkan popup anggota workspace & undangan kolaborator (bukan bottom sheet).
Future<void> showWorkspaceMembersPopup({
  required BuildContext context,
  required WorkspaceModel workspace,
}) {
  return showSynchroPopupDialog<void>(
    context: context,
    barrierLabel: 'Anggota ${workspace.name}',
    maxWidth: 480,
    maxHeight: 620,
    builder: (dialogContext) => WorkspaceMembersSheet(
      workspace: workspace,
      isPopup: true,
      onClose: () => Navigator.of(dialogContext).pop(),
    ),
  );
}

/// Konten popup/panel untuk melihat anggota workspace, mengundang via email, dan
/// mengubah peran (Owner / Admin / Editor / Viewer).
class WorkspaceMembersSheet extends ConsumerStatefulWidget {
  const WorkspaceMembersSheet({
    super.key,
    required this.workspace,
    this.isPopup = false,
    this.onClose,
  });

  final WorkspaceModel workspace;
  final bool isPopup;
  final VoidCallback? onClose;

  @override
  ConsumerState<WorkspaceMembersSheet> createState() =>
      _WorkspaceMembersSheetState();
}

class _WorkspaceMembersSheetState extends ConsumerState<WorkspaceMembersSheet> {
  final _emailController = TextEditingController();
  var _selectedRole = WorkspaceRole.editor;
  String? _errorText;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _invite() async {
    setState(() => _errorText = null);
    try {
      await ref.read(workspaceControllerProvider.notifier).inviteMember(
            workspaceId: widget.workspace.id,
            email: _emailController.text,
            role: _selectedRole,
          );
      if (!mounted) return;
      final state = ref.read(workspaceControllerProvider);
      if (state.hasError) {
        setState(() => _errorText = state.error.toString());
        return;
      }
      _emailController.clear();
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorText = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final membersAsync = ref.watch(activeWorkspaceMembersProvider);
    final myRole = ref.watch(activeWorkspaceRoleProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isPopup)
          SynchroPopupHeader(
            title: 'Anggota ${widget.workspace.name}',
            trailing: Chip(
              label: Text(myRole.label),
              visualDensity: VisualDensity.compact,
            ),
            onClose: widget.onClose ?? () => Navigator.of(context).pop(),
          ),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              widget.isPopup ? AppSpacing.sm : AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.isPopup) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Anggota ${widget.workspace.name}',
                          style: theme.textTheme.titleLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Chip(
                        label: Text(myRole.label),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
              if (myRole.canManageMembers) ...[
                SynchroLabeledField(
                  label: 'Undang via email',
                  child: TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      hintText: 'rekan@email.com',
                      errorText: _errorText,
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: SynchroLabeledField(
                        label: 'Peran',
                        child: DropdownButtonFormField<WorkspaceRole>(
                          initialValue: _selectedRole,
                          dropdownColor: AppTheme.cardBackgroundOf(context),
                          decoration: const InputDecoration(isDense: true),
                          items: const [
                            WorkspaceRole.admin,
                            WorkspaceRole.editor,
                            WorkspaceRole.viewer,
                          ]
                              .map(
                                (role) => DropdownMenuItem(
                                  value: role,
                                  child: Text(role.label),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _selectedRole = value);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton.icon(
                      onPressed: _invite,
                      icon: const Icon(Icons.person_add_outlined, size: 18),
                      label: const Text('Undang'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                const Divider(height: 1),
              ],
              const SizedBox(height: AppSpacing.sm),
              membersAsync.when(
                data: (members) {
                  if (members.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                      child: Text('Belum ada anggota terdaftar.'),
                    );
                  }
                  return ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: members.length,
                    itemBuilder: (_, index) {
                      final member = members[index];
                      final canEditThisMember = myRole.canManageMembers &&
                          member.role != WorkspaceRole.owner;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline),
                        title: Text(member.email),
                        subtitle: Text(member.role.label),
                        trailing: canEditThisMember
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  PopupMenuButton<WorkspaceRole>(
                                    tooltip: 'Ubah peran',
                                    onSelected: (nextRole) {
                                      ref
                                          .read(workspaceControllerProvider
                                              .notifier)
                                          .updateMemberRole(
                                            memberId: member.id,
                                            role: nextRole,
                                          );
                                    },
                                    itemBuilder: (_) => const [
                                      WorkspaceRole.admin,
                                      WorkspaceRole.editor,
                                      WorkspaceRole.viewer,
                                    ]
                                        .map(
                                          (r) => PopupMenuItem(
                                            value: r,
                                            child: Text('Jadikan ${r.label}'),
                                          ),
                                        )
                                        .toList(),
                                    child: const Padding(
                                      padding: EdgeInsets.all(8),
                                      child: Icon(Icons.manage_accounts_outlined),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Hapus anggota',
                                    onPressed: () {
                                      ref
                                          .read(workspaceControllerProvider
                                              .notifier)
                                          .removeMember(member.id);
                                    },
                                    icon: const Icon(
                                      Icons.person_remove_outlined,
                                    ),
                                  ),
                                ],
                              )
                            : null,
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Text('Gagal memuat anggota: $error'),
              ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
