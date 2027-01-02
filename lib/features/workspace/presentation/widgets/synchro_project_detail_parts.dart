import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_detail_shared_widgets.dart';

/// Quick action pill ramah jempol (>= 38dp) untuk Status, Tenggat, & Prioritas Proyek.
class ProjectQuickMetaPill extends StatelessWidget {
  const ProjectQuickMetaPill({
    super.key,
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    required this.borderColor,
    this.showChevron = false,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final Color borderColor;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 38),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (showChevron) ...[
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: fg),
          ],
        ],
      ),
    );
  }
}

/// Chip assignee berwarna pada Detail Proyek.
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
    final colors = synchroAssigneeChipColors(name, isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            style: TextStyle(
              color: colors.fg,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onRemove,
              child: Icon(Icons.close_rounded, size: 13, color: colors.fg),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pill tag pada Detail Proyek.
class ProjectDetailTagPill extends StatelessWidget {
  const ProjectDetailTagPill({
    super.key,
    required this.label,
    required this.bg,
    required this.fg,
    required this.borderColor,
    this.onRemove,
  });

  final String label;
  final Color bg;
  final Color fg;
  final Color borderColor;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w500,
              fontSize: 12,
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onRemove,
              child: Icon(Icons.close_rounded, size: 13, color: fg),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tombol tab segmen full-width dengan badge jumlah opsional.
class ProjectDetailSegmentButton extends StatelessWidget {
  const ProjectDetailSegmentButton({
    super.key,
    required this.label,
    this.count = 0,
    required this.selected,
    required this.cardBg,
    required this.primaryInk,
    required this.mutedInk,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final Color cardBg;
  final Color primaryInk;
  final Color mutedInk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? cardBg : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x0F000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : const [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? primaryInk : mutedInk,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5.5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? mutedInk.withValues(alpha: 0.14)
                        : cardBg.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      color: primaryInk,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Tab Ringkasan Proyek: Progres otomatis dari tugas, Deskripsi full-width, & daftar Tugas terkait.
class ProjectOverviewTabBody extends StatelessWidget {
  const ProjectOverviewTabBody({
    super.key,
    required this.controller,
    required this.canEdit,
    required this.isDark,
    required this.status,
    required this.projectTasks,
    required this.cardBg,
    required this.softFill,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
    required this.descDirty,
    required this.onDescriptionChanged,
    required this.onSaveDescription,
    required this.onTapTask,
  });

  final TextEditingController controller;
  final bool canEdit;
  final bool isDark;
  final SynchroTaskStatus status;
  final List<SynchroTaskModel> projectTasks;
  final Color cardBg;
  final Color softFill;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;
  final bool descDirty;
  final ValueChanged<String> onDescriptionChanged;
  final Future<void> Function() onSaveDescription;
  final ValueChanged<SynchroTaskModel> onTapTask;

  @override
  Widget build(BuildContext context) {
    final doneCount =
        projectTasks.where((t) => t.status == SynchroTaskStatus.done).length;
    final autoProgress = projectTasks.isEmpty
        ? (status == SynchroTaskStatus.done ? 100 : 0)
        : ((doneCount / projectTasks.length) * 100).round().clamp(0, 100);
    final progressColor = synchroProgressColor(
      autoProgress,
      status,
      isDark: isDark,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Progres Proyek Otomatis (read-only, dihitung dari tugas selesai)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.trending_up_rounded, size: 16, color: mutedInk),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Progres Proyek',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: primaryInk,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: progressColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      '$autoProgress%',
                      style: TextStyle(
                        color: progressColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: autoProgress / 100.0,
                  minHeight: 7,
                  backgroundColor: isDark
                      ? AppPalette.synchroBarTrackDark
                      : AppPalette.synchroBarTrackLight,
                  valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                projectTasks.isEmpty
                    ? 'Otomatis terhitung dari tugas di proyek ini'
                    : '$doneCount dari ${projectTasks.length} tugas selesai • otomatis',
                style: TextStyle(color: mutedInk, fontSize: 11.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Deskripsi Proyek Full-Width
        Row(
          children: [
            Expanded(
              child: Text(
                'Deskripsi',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: mutedInk,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (canEdit && descDirty) ...[
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppPalette.ctaBg(isDark),
                  foregroundColor: AppPalette.ctaFg(isDark),
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: onSaveDescription,
                child: const Text(
                  'Simpan',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          readOnly: !canEdit,
          minLines: 2,
          maxLines: 5,
          style: TextStyle(color: primaryInk, fontSize: 13.5, height: 1.45),
          decoration: InputDecoration(
            hintText: 'Tulis ringkasan tujuan atau ruang lingkup proyek...',
            hintStyle: TextStyle(color: mutedInk, fontSize: 13),
            filled: true,
            fillColor: softFill,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 11,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: primaryInk, width: 1.2),
            ),
          ),
          onChanged: canEdit ? onDescriptionChanged : null,
        ),
        const SizedBox(height: 14),

        // 3. Tugas di Proyek Ini (langsung bisa diketuk ke Detail Tugas)
        Row(
          children: [
            Icon(Icons.task_alt_rounded, size: 16, color: mutedInk),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Tugas di Proyek (${projectTasks.length})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: primaryInk,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (projectTasks.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                '$doneCount/${projectTasks.length} selesai',
                style: TextStyle(color: mutedInk, fontSize: 11.5),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        if (projectTasks.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              'Belum ada tugas yang terhubung ke proyek ini.',
              textAlign: TextAlign.center,
              style: TextStyle(color: mutedInk, fontSize: 12.5),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < projectTasks.length; i++) ...[
                  _ProjectLinkedTaskRow(
                    task: projectTasks[i],
                    isDark: isDark,
                    primaryInk: primaryInk,
                    mutedInk: mutedInk,
                    onTap: () => onTapTask(projectTasks[i]),
                  ),
                  if (i < projectTasks.length - 1)
                    Divider(height: 1, thickness: 1, color: borderColor),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _ProjectLinkedTaskRow extends StatelessWidget {
  const _ProjectLinkedTaskRow({
    required this.task,
    required this.isDark,
    required this.primaryInk,
    required this.mutedInk,
    required this.onTap,
  });

  final SynchroTaskModel task;
  final bool isDark;
  final Color primaryInk;
  final Color mutedInk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = synchroStatusStyle(task.status, isDark);
    final isDone = task.status == SynchroTaskStatus.done;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            Icon(style.icon, size: 17, color: style.fg),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDone ? mutedInk : primaryInk,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${task.status.label} • ${formatSynchroDueDate(task.dueDate)}',
                    style: TextStyle(color: mutedInk, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, size: 18, color: mutedInk),
          ],
        ),
      ),
    );
  }
}

/// Daftar komentar berantai pada Detail Proyek menggunakan helper bersama O(C).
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Text(
              'Belum ada komentar. Mulai diskusi, lampirkan file, atau @mention tim.',
              textAlign: TextAlign.center,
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
                radius: 14,
                backgroundColor: avatarColors.bg,
                child: Text(
                  c.authorName.isEmpty
                      ? 'U'
                      : c.authorName.substring(0, 1).toUpperCase(),
                  style: TextStyle(
                    color: avatarColors.fg,
                    fontSize: 11,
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
                        borderRadius: BorderRadius.circular(11),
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
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (canEdit) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => onReply(
                              threadRootId,
                              c.authorName,
                              handle,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                'Reply',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: mutedInk,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text('•', style: TextStyle(color: mutedInk)),
                          ),
                        ],
                        InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => onLike(c),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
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
                        ),
                        if (canEdit) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text('•', style: TextStyle(color: mutedInk)),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => onDelete(c.id),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                'Hapus',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: mutedInk,
                                  fontWeight: FontWeight.w600,
                                ),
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
                          const SizedBox(width: 13),
                          Container(width: 1.5, color: borderColor),
                          const SizedBox(width: 13),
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
