import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';

/// TextEditingController yang otomatis menyoroti token `@mention` dengan warna aksen.
class MentionHighlightController extends TextEditingController {
  MentionHighlightController({required this.mentionColor, super.text});

  final Color mentionColor;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final value = text;
    if (value.isEmpty) {
      return TextSpan(style: style, text: '');
    }
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'@[A-Za-z0-9_.-]+');
    var lastEnd = 0;
    for (final match in pattern.allMatches(value)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: value.substring(lastEnd, match.start)));
      }
      final effectiveMentionColor =
          Theme.of(context).brightness == Brightness.dark
              ? AppPalette.synchroBlueFgDark
              : mentionColor;
      spans.add(
        TextSpan(
          text: value.substring(match.start, match.end),
          style: TextStyle(
            color: effectiveMentionColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      lastEnd = match.end;
    }
    if (lastEnd < value.length) {
      spans.add(TextSpan(text: value.substring(lastEnd)));
    }
    return TextSpan(style: style, children: spans);
  }
}

/// Hasil pengelompokan komentar berantai O(C) menjadi root comments & map balasan.
typedef SynchroCommentThreads = ({
  List<SynchroCommentModel> roots,
  Map<String, List<SynchroCommentModel>> repliesByParent,
});

/// Mengelompokkan komentar menjadi daftar root + peta balasan dalam 1 pass O(C).
SynchroCommentThreads groupSynchroCommentThreads(
  List<SynchroCommentModel> comments,
) {
  final commentIds = {for (final c in comments) c.id};
  final roots = <SynchroCommentModel>[];
  final repliesByParent = <String, List<SynchroCommentModel>>{};
  for (final c in comments) {
    final parentId = c.parentCommentId;
    if (parentId == null || !commentIds.contains(parentId)) {
      roots.add(c);
    } else {
      repliesByParent.putIfAbsent(parentId, () => []).add(c);
    }
  }
  return (roots: roots, repliesByParent: repliesByParent);
}

/// Format waktu relatif ringkas untuk komentar & aktivitas Synchro.
String formatSynchroRelativeTime(DateTime createdAt) {
  final diff = DateTime.now().toUtc().difference(createdAt.toUtc());
  if (diff.inMinutes < 1) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} mnt lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  return formatSynchroDayMonth(createdAt);
}

/// Baris key-value properti pada halaman Detail Tugas.
class SynchroDetailPropertyRow extends StatelessWidget {
  const SynchroDetailPropertyRow({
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: mutedInk),
          const SizedBox(width: 8),
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: TextStyle(
                color: mutedInk,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(child: Align(alignment: Alignment.centerLeft, child: child)),
        ],
      ),
    );
  }
}

/// Kartu file lampiran dengan badge ekstensi, pratinjau, unduh, dan hapus.
class SynchroAttachmentFileCard extends StatelessWidget {
  const SynchroAttachmentFileCard({
    super.key,
    required this.fileName,
    required this.fileSize,
    required this.cardBg,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
    this.onTap,
    this.onDownload,
    this.onDelete,
  });

  final String fileName;
  final String fileSize;
  final Color cardBg;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;
  final VoidCallback? onTap;
  final VoidCallback? onDownload;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeFg = synchroFileAccentColor(fileName, isDark: isDark);
    final badgeBg = synchroFileAccentBg(fileName, isDark: isDark);
    final extLabel = synchroFileExtensionLabel(fileName);
    final linkColor =
        isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg;

    return Container(
      width: 244,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap ?? onDownload,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Text(
                  extLabel,
                  style: TextStyle(
                    color: badgeFg,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: primaryInk,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          fileSize,
                          style: TextStyle(color: mutedInk, fontSize: 11),
                        ),
                        InkWell(
                          onTap: onDownload,
                          child: Text(
                            'Download file',
                            style: TextStyle(
                              color: linkColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                              decorationColor: linkColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Hapus lampiran',
                  icon: Icon(Icons.close, size: 15, color: mutedInk),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 26,
                    minHeight: 26,
                  ),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol tab pill tersegmentasi untuk Subtasks / Comments / Activities.
class SynchroSegmentedDetailTabButton extends StatelessWidget {
  const SynchroSegmentedDetailTabButton({
    super.key,
    required this.label,
    required this.count,
    required this.isActive,
    required this.cardBg,
    required this.primaryInk,
    required this.mutedInk,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool isActive;
  final Color cardBg;
  final Color primaryInk;
  final Color mutedInk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? cardBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isActive
              ? const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ]
              : const [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isActive ? primaryInk : mutedInk,
                fontSize: 12.5,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: isActive
                      ? mutedInk.withValues(alpha: 0.12)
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
    );
  }
}

/// Chip aksi ringkas untuk composer subtask inline.
class SynchroInlineComposerActionChip extends StatelessWidget {
  const SynchroInlineComposerActionChip({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.softFill,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color softFill;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: active ? primaryInk.withValues(alpha: 0.09) : softFill,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: active ? primaryInk : borderColor,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13.5,
            color: active ? primaryInk : mutedInk,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: active ? primaryInk : mutedInk,
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: content,
    );
  }
}

/// Badge ikon kecil berbasis ekstensi file pada lampiran komentar.
class SynchroFileExtensionBadge extends StatelessWidget {
  const SynchroFileExtensionBadge({super.key, required this.fileName});

  final String fileName;

  @override
  Widget build(BuildContext context) {
    final lower = fileName.toLowerCase();
    final (Color color, IconData icon) = switch (true) {
      _ when lower.endsWith('.fig') => (
          const Color(0xFF9333EA),
          Icons.design_services_rounded,
        ),
      _ when lower.endsWith('.doc') || lower.endsWith('.docx') => (
          const Color(0xFF2563EB),
          Icons.description_rounded,
        ),
      _ when lower.endsWith('.pdf') => (
          const Color(0xFFDC2626),
          Icons.picture_as_pdf_rounded,
        ),
      _ => (AppPalette.synchroBlueFg, Icons.insert_drive_file_outlined),
    };
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 13, color: color),
    );
  }
}
