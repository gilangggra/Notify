import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';
import 'package:notify/features/synchro/presentation/widgets/task_detail/synchro_detail_shared_widgets.dart';

/// Tab Comments mobile-first (threaded replies, @mention highlight, timestamp relatif, lampiran, & like).
class SynchroTaskCommentsTab extends ConsumerStatefulWidget {
  const SynchroTaskCommentsTab({
    super.key,
    required this.task,
    required this.comments,
    required this.attachments,
    required this.canEdit,
    required this.mentionCandidates,
    required this.actorName,
    required this.userEmail,
    required this.cardBg,
    required this.softFill,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
  });

  final SynchroTaskModel task;
  final List<SynchroCommentModel> comments;
  final List<SynchroAttachmentModel> attachments;
  final bool canEdit;
  final List<String> mentionCandidates;
  final String actorName;
  final String userEmail;
  final Color cardBg;
  final Color softFill;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;

  @override
  ConsumerState<SynchroTaskCommentsTab> createState() =>
      _SynchroTaskCommentsTabState();
}

class _SynchroTaskCommentsTabState
    extends ConsumerState<SynchroTaskCommentsTab> {
  final MentionHighlightController _commentCtrl = MentionHighlightController(
    mentionColor: AppPalette.synchroBlueFg,
  );
  bool _showMentionSuggestions = false;
  String? _replyParentId;
  String? _replyParentAuthor;
  String? _pendingAttachmentName;
  String? _pendingAttachmentSize;
  String? _pendingAttachmentPath;

  @override
  void initState() {
    super.initState();
    _commentCtrl.addListener(_onCommentChanged);
  }

  @override
  void didUpdateWidget(covariant SynchroTaskCommentsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.task.id != widget.task.id) {
      _commentCtrl.clear();
      _replyParentId = null;
      _replyParentAuthor = null;
      _pendingAttachmentName = null;
      _pendingAttachmentSize = null;
      _pendingAttachmentPath = null;
      _showMentionSuggestions = false;
    }
  }

  void _onCommentChanged() {
    final shouldShow = RegExp(r'@\w*$').hasMatch(_commentCtrl.text);
    if (shouldShow != _showMentionSuggestions) {
      setState(() => _showMentionSuggestions = shouldShow);
    }
  }

  @override
  void dispose() {
    _commentCtrl.removeListener(_onCommentChanged);
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCommentAttachment() async {
    final res = await FilePicker.platform.pickFiles(withData: true);
    if (res == null || res.files.isEmpty || !mounted) return;
    final file = res.files.first;
    final sizeKb = (file.size / 1024).clamp(1, 999999);
    final savedPath = await persistPickedAttachmentPath(
      file,
      workspaceId: widget.task.workspaceId,
    );
    if (!mounted) return;
    setState(() {
      _pendingAttachmentName = file.name;
      _pendingAttachmentSize = sizeKb >= 1024
          ? '${(sizeKb / 1024).toStringAsFixed(1)} MB'
          : '${sizeKb.round()} KB';
      _pendingAttachmentPath = savedPath;
    });
  }

  Future<void> _submitComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty && _pendingAttachmentName == null) return;
    await ref.read(synchroRepositoryProvider).addComment(
          workspaceId: widget.task.workspaceId,
          targetType: 'task',
          targetId: widget.task.id,
          targetTitle: widget.task.title,
          parentCommentId: _replyParentId,
          authorName: widget.actorName,
          authorEmail: widget.userEmail,
          content: text,
          attachmentName: _pendingAttachmentName,
          attachmentSize: _pendingAttachmentSize,
          attachmentPath: _pendingAttachmentPath,
        );
    if (!mounted) return;
    _commentCtrl.clear();
    setState(() {
      _replyParentId = null;
      _replyParentAuthor = null;
      _pendingAttachmentName = null;
      _pendingAttachmentSize = null;
      _pendingAttachmentPath = null;
    });
  }

  Widget _buildCommentCard(
    SynchroCommentModel c, {
    required Map<String, String?> attachmentPathByName,
    bool isReply = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: EdgeInsets.only(bottom: 10, left: isReply ? 22 : 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isReply ? widget.softFill : widget.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: widget.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SynchroAvatarStack(
                names: [c.authorName],
                size: 24,
                maxVisible: 1,
                showOverflowCount: false,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        c.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.primaryInk,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Text(
                        '•',
                        style: TextStyle(color: widget.mutedInk, fontSize: 11),
                      ),
                    ),
                    Text(
                      formatSynchroRelativeTime(c.createdAt),
                      style: TextStyle(color: widget.mutedInk, fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (widget.canEdit)
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => ref
                      .read(synchroRepositoryProvider)
                      .deleteComment(c.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Text(
                      'Hapus',
                      style: TextStyle(color: widget.mutedInk, fontSize: 11.5),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            c.content,
            style: TextStyle(
              color: widget.primaryInk,
              fontSize: 13,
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
                  filePath: attachmentPathByName[c.attachmentName!],
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: isReply ? widget.cardBg : widget.softFill,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: widget.borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SynchroFileExtensionBadge(fileName: c.attachmentName!),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${c.attachmentName!} (${c.attachmentSize ?? ""})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isDark
                              ? AppPalette.synchroBlueFgDark
                              : AppPalette.synchroBlueFg,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => ref
                    .read(synchroRepositoryProvider)
                    .toggleCommentLike(c),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(
                        c.isLiked
                            ? Icons.thumb_up_alt_rounded
                            : Icons.thumb_up_alt_outlined,
                        size: 14,
                        color: c.isLiked
                            ? AppPalette.synchroOrange
                            : widget.mutedInk,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        c.likesCount > 0 ? 'Liked (${c.likesCount})' : 'Like',
                        style: TextStyle(
                          color: c.isLiked
                              ? AppPalette.synchroOrange
                              : widget.mutedInk,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.canEdit) ...[
                const SizedBox(width: 16),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () {
                    setState(() {
                      _replyParentId = isReply ? c.parentCommentId : c.id;
                      _replyParentAuthor = c.authorName;
                    });
                    final handle =
                        c.authorName.toLowerCase().replaceAll(' ', '');
                    _commentCtrl.text = '@$handle ';
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      'Reply',
                      style: TextStyle(color: widget.mutedInk, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final threads = groupSynchroCommentThreads(widget.comments);
    final attachmentPathByName = <String, String?>{
      for (final a in widget.attachments) a.fileName: a.filePath,
    };

    return Column(
      key: const ValueKey('comments_tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (threads.roots.isEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: BoxDecoration(
              color: widget.softFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: widget.borderColor),
            ),
            child: Text(
              'Belum ada komentar. Ketik @mention untuk menyebut rekan tim.',
              textAlign: TextAlign.center,
              style: TextStyle(color: widget.mutedInk, fontSize: 12.5),
            ),
          )
        else
          for (final c in threads.roots) ...[
            _buildCommentCard(c, attachmentPathByName: attachmentPathByName),
            for (final reply in threads.repliesByParent[c.id] ??
                const <SynchroCommentModel>[])
              _buildCommentCard(
                reply,
                attachmentPathByName: attachmentPathByName,
                isReply: true,
              ),
          ],
        if (_replyParentAuthor != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: widget.softFill,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: widget.borderColor),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Membalas $_replyParentAuthor',
                    style: TextStyle(
                      color: widget.primaryInk,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => setState(() {
                    _replyParentId = null;
                    _replyParentAuthor = null;
                  }),
                  child: Icon(Icons.close, size: 15, color: widget.mutedInk),
                ),
              ],
            ),
          ),
        if (_pendingAttachmentName != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: widget.softFill,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: widget.borderColor),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showSynchroAttachmentPreviewPopup(
                context: context,
                fileName: _pendingAttachmentName!,
                fileSize: _pendingAttachmentSize ?? '1 KB',
                filePath: _pendingAttachmentPath,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Icon(
                      synchroFileIcon(_pendingAttachmentName!),
                      size: 14,
                      color: synchroFileAccentColor(
                        _pendingAttachmentName!,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '$_pendingAttachmentName ($_pendingAttachmentSize)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.primaryInk,
                          fontSize: 12,
                          decoration: TextDecoration.underline,
                          decorationColor: widget.mutedInk,
                        ),
                      ),
                    ),
                    Text(
                      'Preview',
                      style: TextStyle(
                        color: isDark
                            ? AppPalette.synchroBlueFgDark
                            : AppPalette.synchroBlueFg,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => setState(() {
                        _pendingAttachmentName = null;
                        _pendingAttachmentSize = null;
                        _pendingAttachmentPath = null;
                      }),
                      child: Icon(
                        Icons.close,
                        size: 15,
                        color: widget.mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_showMentionSuggestions)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: widget.softFill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: widget.borderColor),
            ),
            child: Wrap(
              spacing: 6,
              children: [
                for (final handle in widget.mentionCandidates)
                  ActionChip(
                    label: Text(
                      '@$handle',
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: () {
                      final replaced = _commentCtrl.text.replaceFirst(
                        RegExp(r'@\w*$'),
                        '@$handle ',
                      );
                      _commentCtrl.value = TextEditingValue(
                        text: replaced,
                        selection: TextSelection.collapsed(
                          offset: replaced.length,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        if (widget.canEdit)
          Row(
            children: [
              IconButton(
                tooltip: 'Lampirkan file ke komentar',
                onPressed: _pickCommentAttachment,
                icon: Icon(
                  Icons.attach_file_rounded,
                  size: 20,
                  color: widget.mutedInk,
                ),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(40, 40),
                  padding: EdgeInsets.zero,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: TextField(
                  controller: _commentCtrl,
                  decoration: InputDecoration(
                    hintText: 'Add a comment... (ketik @mention)',
                    isDense: true,
                    filled: true,
                    fillColor: widget.softFill,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppPalette.ctaBg(isDark),
                  foregroundColor: AppPalette.ctaFg(isDark),
                  minimumSize: const Size(0, 42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                onPressed: _submitComment,
                child: const Text('Save'),
              ),
            ],
          ),
      ],
    );
  }
}
