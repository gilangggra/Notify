import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_detail_shared_widgets.dart';

/// Baris metadata label + kontrol pada Modal Detail Proyek.
class ProjectDetailMetadataRow extends StatelessWidget {
  const ProjectDetailMetadataRow({
    super.key,
    required this.icon,
    required this.label,
    required this.mutedInk,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Color mutedInk;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 100,
          child: Row(
            children: [
              Icon(icon, size: 15, color: mutedInk),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: mutedInk,
                        fontSize: 12.5,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

/// Chip assignee berwarna pada Modal Detail Proyek.
class ProjectDetailAssigneeChip extends StatelessWidget {
  const ProjectDetailAssigneeChip({
    super.key,
    required this.name,
    required this.index,
    required this.isDark,
    this.onRemove,
  });

  final String name;
  final int index;
  final bool isDark;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (index % 3) {
      0 => (
          isDark ? AppPalette.synchroBlueBgDark : AppPalette.synchroBlueBg,
          isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg,
        ),
      1 => (
          isDark ? AppPalette.synchroGreenBgDark : AppPalette.synchroGreenBg,
          isDark ? AppPalette.synchroGreenFgDark : AppPalette.synchroGreenFg,
        ),
      _ => (
          isDark ? AppPalette.synchroPeachBgDark : AppPalette.synchroAmberBg,
          isDark ? AppPalette.synchroPeachFgDark : AppPalette.synchroAmberFg,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onRemove,
              child: Icon(Icons.close_rounded, size: 12, color: fg),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pill tag pada Modal Detail Proyek.
class ProjectDetailTagPill extends StatelessWidget {
  const ProjectDetailTagPill({
    super.key,
    required this.label,
    required this.bg,
    required this.fg,
    this.onRemove,
  });

  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w500,
                  fontSize: 11,
                ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onRemove,
              child: Icon(Icons.close_rounded, size: 12, color: fg),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tombol ikon persegi pada header Modal Detail Proyek.
class ProjectDetailHeaderIconButton extends StatelessWidget {
  const ProjectDetailHeaderIconButton({
    super.key,
    required this.tooltip,
    required this.borderColor,
    required this.onPressed,
    required this.icon,
    required this.iconColor,
  });

  final String tooltip;
  final Color borderColor;
  final VoidCallback onPressed;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 16, color: iconColor),
        ),
      ),
    );
  }
}

/// Tombol tab segmen pada Modal Detail Proyek.
class ProjectDetailSegmentButton extends StatelessWidget {
  const ProjectDetailSegmentButton({
    super.key,
    required this.label,
    required this.selected,
    required this.cardBg,
    required this.primaryInk,
    required this.mutedInk,
    required this.borderColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color cardBg;
  final Color primaryInk;
  final Color mutedInk;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: selected ? cardBg : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: selected ? Border.all(color: borderColor) : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected ? primaryInk : mutedInk,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}

/// Tab Description + Progress slider pada Modal Detail Proyek.
class ProjectDescriptionEditorBody extends StatelessWidget {
  const ProjectDescriptionEditorBody({
    super.key,
    required this.controller,
    required this.canEdit,
    required this.progress,
    required this.onProgressChanged,
    required this.onSaveDescription,
  });

  final TextEditingController controller;
  final bool canEdit;
  final int progress;
  final ValueChanged<int> onProgressChanged;
  final Future<void> Function() onSaveDescription;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SynchroLabeledField(
          label: 'Deskripsi',
          child: TextField(
            controller: controller,
            enabled: canEdit,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: 'Tulis ringkasan atau instruksi...',
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Text(
              'Progress: $progress%',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            Expanded(
              child: Slider(
                value: progress.toDouble(),
                min: 0,
                max: 100,
                divisions: 20,
                onChanged: canEdit ? (v) => onProgressChanged(v.round()) : null,
              ),
            ),
          ],
        ),
        if (canEdit)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onSaveDescription,
              child: const Text('Simpan Deskripsi'),
            ),
          ),
      ],
    );
  }
}

/// Daftar komentar berantai pada Modal Detail Proyek menggunakan helper bersama O(C).
class ProjectCommentsListBody extends StatelessWidget {
  const ProjectCommentsListBody({
    super.key,
    required this.commentsAsync,
    required this.attachments,
    required this.canEdit,
    required this.isDark,
    required this.cardBg,
    required this.softFill,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
    required this.onReply,
    required this.onLike,
    required this.onDelete,
  });

  final AsyncValue<List<SynchroCommentModel>> commentsAsync;
  final List<SynchroAttachmentModel> attachments;
  final bool canEdit;
  final bool isDark;
  final Color cardBg;
  final Color softFill;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;
  final void Function(String parentId, String authorName, String handle) onReply;
  final ValueChanged<SynchroCommentModel> onLike;
  final ValueChanged<String> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mentionColor =
        isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg;

    return commentsAsync.when(
      data: (comments) {
        if (comments.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              'Belum ada komentar. Mulai diskusi, lampirkan file, atau @mention tim.',
              style: theme.textTheme.bodySmall?.copyWith(color: mutedInk),
            ),
          );
        }

        final threads = groupSynchroCommentThreads(comments);
        final attachmentPathByName = <String, String?>{
          for (final a in attachments) a.fileName: a.filePath,
        };

        Widget buildCommentNode(
          SynchroCommentModel c, {
          required String threadRootId,
        }) {
          final handle = c.authorName.toLowerCase().replaceAll(' ', '');
          final words = c.content.split(' ');
          final avatarColors = synchroAssigneeChipColors(c.authorName, isDark);

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: avatarColors.bg,
                child: Text(
                  c.authorName.isEmpty
                      ? 'U'
                      : c.authorName.substring(0, 1).toUpperCase(),
                  style: TextStyle(
                    color: avatarColors.fg,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            c.authorName,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Text(
                            '•',
                            style: TextStyle(color: mutedInk, fontSize: 11),
                          ),
                        ),
                        Text(
                          formatSynchroRelativeTime(c.createdAt),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: mutedInk,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: softFill,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: borderColor.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                for (var i = 0; i < words.length; i++) ...[
                                  TextSpan(
                                    text: words[i],
                                    style: words[i].startsWith('@')
                                        ? TextStyle(
                                            color: mentionColor,
                                            fontWeight: FontWeight.w600,
                                          )
                                        : null,
                                  ),
                                  if (i < words.length - 1)
                                    const TextSpan(text: ' '),
                                ],
                              ],
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: primaryInk,
                              height: 1.4,
                            ),
                          ),
                          if (c.attachmentName != null) ...[
                            const SizedBox(height: 8),
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () {
                                showSynchroAttachmentPreviewPopup(
                                  context: context,
                                  fileName: c.attachmentName!,
                                  fileSize: c.attachmentSize ?? '',
                                  filePath:
                                      attachmentPathByName[c.attachmentName!],
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SynchroFileExtensionBadge(
                                      fileName: c.attachmentName!,
                                    ),
                                    const SizedBox(width: 7),
                                    Flexible(
                                      child: Text(
                                        c.attachmentName!,
                                        style:
                                            theme.textTheme.labelSmall?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: primaryInk,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (c.attachmentSize != null &&
                                        c.attachmentSize!.isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      Text(
                                        c.attachmentSize!,
                                        style:
                                            theme.textTheme.labelSmall?.copyWith(
                                          color: mutedInk,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        if (canEdit) ...[
                          InkWell(
                            onTap: () => onReply(
                              threadRootId,
                              c.authorName,
                              handle,
                            ),
                            child: Text(
                              'Reply',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: mutedInk,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text('•', style: TextStyle(color: mutedInk)),
                          ),
                        ],
                        InkWell(
                          onTap: () => onLike(c),
                          child: Text(
                            c.likesCount > 0
                                ? (c.isLiked
                                    ? 'Liked (${c.likesCount})'
                                    : 'Like (${c.likesCount})')
                                : (c.isLiked ? 'Liked' : 'Like'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: c.isLiked
                                  ? AppPalette.synchroOrange
                                  : mutedInk,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (canEdit) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text('•', style: TextStyle(color: mutedInk)),
                          ),
                          InkWell(
                            onTap: () => onDelete(c.id),
                            child: Text(
                              'Hapus',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: mutedInk,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        return Column(
          children: threads.roots.map((root) {
            final replies = threads.repliesByParent[root.id] ?? const [];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  buildCommentNode(root, threadRootId: root.id),
                  if (replies.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(width: 12),
                          Container(width: 1.5, color: borderColor),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              children: [
                                for (var r = 0; r < replies.length; r++) ...[
                                  buildCommentNode(
                                    replies[r],
                                    threadRootId: root.id,
                                  ),
                                  if (r < replies.length - 1)
                                    const SizedBox(height: 10),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          }).toList(),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Text('Gagal memuat komentar: $err'),
    );
  }
}

/// Tab Setting (Favorit + Hapus Proyek) pada Modal Detail Proyek.
class ProjectSettingTabBody extends StatelessWidget {
  const ProjectSettingTabBody({
    super.key,
    required this.isFav,
    required this.canEdit,
    required this.isDark,
    required this.borderColor,
    required this.onToggleFav,
    required this.onDeleteProject,
  });

  final bool isFav;
  final bool canEdit;
  final bool isDark;
  final Color borderColor;
  final VoidCallback onToggleFav;
  final VoidCallback onDeleteProject;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          SwitchListTile(
            dense: true,
            title: const Text('Pin ke Favorit'),
            value: isFav,
            onChanged: canEdit ? (_) => onToggleFav() : null,
          ),
          if (canEdit) ...[
            Divider(height: 1, thickness: 1, color: borderColor),
            ListTile(
              dense: true,
              leading: Icon(
                Icons.delete_outline_rounded,
                color: isDark
                    ? AppPalette.synchroRedFgDark
                    : AppPalette.synchroRedFg,
              ),
              title: Text(
                'Hapus',
                style: TextStyle(
                  color: isDark
                      ? AppPalette.synchroRedFgDark
                      : AppPalette.synchroRedFg,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: onDeleteProject,
            ),
          ],
        ],
      ),
    );
  }
}
