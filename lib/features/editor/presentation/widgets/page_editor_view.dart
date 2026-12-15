import 'dart:async';

import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/sync/realtime_models.dart';
import 'package:notify/core/sync/realtime_sync_service.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/ai/presentation/widgets/ai_assistant_sheet.dart';
import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/editor/application/editor_service.dart';
import 'package:notify/features/editor/application/media_storage_service.dart';
import 'package:notify/features/editor/domain/editor_models.dart';
import 'package:notify/features/editor/presentation/controllers/editor_controller.dart';
import 'package:notify/features/editor/presentation/widgets/database_embed_block.dart';
import 'package:notify/features/editor/presentation/widgets/page_comments_sheet.dart';
import 'package:notify/features/editor/presentation/widgets/page_versions_sheet.dart';
import 'package:notify/features/workspace/application/today_activities_service.dart';
import 'package:notify/features/workspace/application/workspace_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';

/// Tampilan editor blok berbasis AppFlowyEditor dengan auto-save & mobile toolbar.
class PageEditorView extends ConsumerStatefulWidget {
  const PageEditorView({
    super.key,
    required this.page,
  });

  final PageNode page;

  @override
  ConsumerState<PageEditorView> createState() => _PageEditorViewState();
}

class _PageEditorViewState extends ConsumerState<PageEditorView>
    with WidgetsBindingObserver {
  late EditorState _editorState;
  late EditorScrollController _scrollController;
  late final EditorController _editorController;
  StreamSubscription<EditorTransactionValue>? _transactionSub;
  int _editorRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _editorController = ref.read(editorControllerProvider.notifier);
    _initEditorFromJson(widget.page.contentJson);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _editorController.setInitialStatus(
        isSynced: widget.page.isSynced,
      );
    });
  }

  void _initEditorFromJson(String contentJson) {
    final editorService = ref.read(editorServiceProvider);
    _editorState = editorService.createEditorState(contentJson);
    _scrollController = EditorScrollController(
      editorState: _editorState,
      shrinkWrap: false,
    );
    _transactionSub = _editorState.transactionStream.listen((event) {
      if (!ref.read(activeWorkspaceRoleProvider).canEdit) return;
      if (event.$1 == TransactionTime.after &&
          event.$2.operations.isNotEmpty) {
        _editorController.scheduleAutoSave(
          pageId: widget.page.id,
          editorState: _editorState,
        );
      }
    });
  }

  @override
  void didUpdateWidget(covariant PageEditorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.page.id == oldWidget.page.id &&
        widget.page.contentJson != oldWidget.page.contentJson &&
        !_editorController.hasPendingSaveFor(widget.page.id)) {
      final currentJson =
          ref.read(editorServiceProvider).serializeDocument(_editorState);
      if (currentJson != widget.page.contentJson) {
        _reloadFromContentJson(widget.page.contentJson);
      }
    }
  }

  void _reloadFromContentJson(String contentJson) {
    _transactionSub?.cancel();
    final oldScroll = _scrollController;
    final oldState = _editorState;
    setState(() {
      _editorRevision++;
      _initEditorFromJson(contentJson);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldScroll.dispose();
      oldState.dispose();
    });
  }

  void _reloadFromRestoredVersion(PageVersionModel version) {
    _reloadFromContentJson(version.contentJson);
  }

  void _showCommentsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => PageCommentsSheet(
        pageId: widget.page.id,
        pageTitle: widget.page.title,
      ),
    );
  }

  void _showVersionsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => PageVersionsSheet(
        pageId: widget.page.id,
        pageTitle: widget.page.title,
        editorState: _editorState,
        onRestored: _reloadFromRestoredVersion,
      ),
    );
  }

  void _showSharePageSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => Consumer(
        builder: (sheetContext, sheetRef, _) {
          final pages = sheetRef.watch(activePagesProvider).value ?? const [];
          var currentPage = widget.page;
          for (final p in pages) {
            if (p.id == widget.page.id) {
              currentPage = p;
              break;
            }
          }
          final shareToken = currentPage.shareToken;
          final shareUrl = shareToken == null
              ? null
              : sheetRef
                  .read(workspaceServiceProvider)
                  .buildShareLink(shareToken);

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Bagikan Halaman',
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Bagikan tautan publik (Read-only)'),
                    subtitle: const Text(
                      'Siapa pun yang memiliki tautan dapat membaca catatan ini.',
                    ),
                    value: currentPage.isPublic,
                    onChanged: (value) async {
                      await sheetRef
                          .read(workspaceControllerProvider.notifier)
                          .togglePageSharing(
                            pageId: currentPage.id,
                            isPublic: value,
                          );
                    },
                  ),
                  if (currentPage.isPublic &&
                      shareToken != null &&
                      shareUrl != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: Theme.of(sheetContext).colorScheme.outlineVariant,
                        ),
                      ),
                      child: SelectableText(
                        shareUrl,
                        style: Theme.of(sheetContext).textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: shareUrl),
                              );
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Tautan publik disalin'),
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy, size: 18),
                            label: const Text('Salin Tautan'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(sheetContext).pop();
                              context.push('/shared/$shareToken');
                            },
                            icon: const Icon(Icons.open_in_new, size: 18),
                            label: const Text('Pratinjau'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Simpan segera saat app tidak lagi aktif agar edit terakhir tidak hilang.
    if (state != AppLifecycleState.resumed) {
      unawaited(_editorController.flush());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _transactionSub?.cancel();
    // Flush dulu (serialisasi sinkron) sebelum editor di-dispose.
    unawaited(_editorController.flush());
    _scrollController.dispose();
    _editorState.dispose();
    super.dispose();
  }

  Future<void> _insertDatabaseEmbed(String databaseId) async {
    final insertPath = [
      _editorState.document.root.children.length,
    ];
    final tx = _editorState.transaction
      ..insertNode(insertPath, databaseEmbedNode(databaseId: databaseId));
    await _editorState.apply(tx);
  }

  Future<void> _insertImageUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    final insertPath = [
      _editorState.document.root.children.length,
    ];
    final tx = _editorState.transaction
      ..insertNode(insertPath, imageNode(url: trimmed));
    await _editorState.apply(tx);
  }

  Future<void> _insertAttachmentLink({
    required String fileName,
    required String url,
  }) async {
    final insertPath = [
      _editorState.document.root.children.length,
    ];
    final delta = Delta()
      ..insert(
        fileName,
        attributes: {AppFlowyRichTextKeys.href: url},
      );
    final tx = _editorState.transaction
      ..insertNode(insertPath, paragraphNode(delta: delta));
    await _editorState.apply(tx);
  }

  Future<void> _pickAndUploadMedia(FileType type) async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: type,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File kosong atau gagal dibaca')),
        );
        return;
      }

      final result = await ref.read(mediaStorageServiceProvider).uploadFile(
            workspaceId: widget.page.workspaceId,
            fileName: file.name,
            bytes: bytes,
          );
      if (result.isImage) {
        await _insertImageUrl(result.url);
      } else {
        await _insertAttachmentLink(
          fileName: result.fileName,
          url: result.url,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Berhasil menyisipkan ${result.fileName}')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengunggah media: $error')),
      );
    }
  }

  Future<void> _showInsertMediaSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Sisipkan Media & Lampiran',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Pilih Gambar'),
                subtitle: const Text('Unggah gambar dari galeri perangkat'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickAndUploadMedia(FileType.image);
                },
              ),
              ListTile(
                leading: const Icon(Icons.attach_file),
                title: const Text('Pilih File Lampiran'),
                subtitle: const Text('Unggah dokumen atau file lainnya'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickAndUploadMedia(FileType.any);
                },
              ),
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Masukkan URL Gambar'),
                subtitle: const Text('Sisipkan gambar langsung dari URL'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  final url = await showTextPromptDialog(
                    context: context,
                    title: 'Sisipkan URL Gambar',
                    labelText: 'URL Gambar',
                    hintText: 'https://example.com/image.png',
                    confirmLabel: 'Sisipkan',
                    keyboardType: TextInputType.url,
                  );
                  if (url != null && url.trim().isNotEmpty) {
                    await _insertImageUrl(url);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showEmbedDatabaseSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => Consumer(
        builder: (sheetContext, ref, _) {
          final databases =
              ref.watch(workspaceDatabasesProvider).value ?? const [];
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: Text(
                      'Sisipkan Database ke Halaman',
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  ListTile(
                    leading: const Icon(Icons.add_box_outlined),
                    title: const Text('Buat & sisipkan database baru'),
                    onTap: () async {
                      final activeDb =
                          await ref.read(activeWorkspaceProvider.future);
                      final created = await ref
                          .read(databaseServiceProvider)
                          .createDatabase(
                            workspaceId: activeDb.id,
                            pageId: widget.page.id,
                            title: 'Database ${widget.page.title}',
                          );
                      if (!sheetContext.mounted) return;
                      Navigator.of(sheetContext).pop();
                      await _insertDatabaseEmbed(created.id);
                    },
                  ),
                  if (databases.isNotEmpty) const Divider(height: 1),
                  ...databases.map(
                    (db) => ListTile(
                      leading: const Icon(Icons.table_chart_outlined),
                      title: Text(db.title),
                      onTap: () async {
                        Navigator.of(sheetContext).pop();
                        await _insertDatabaseEmbed(db.id);
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canEdit = ref.watch(activeWorkspaceRoleProvider).canEdit;
    final syncStatus = ref.watch(editorControllerProvider);
    final collaborators = ref.watch(pageCollaboratorsProvider(widget.page.id));
    final builders = <String, BlockComponentBuilder>{
      ...standardBlockComponentBuilderMap,
      DatabaseEmbedBlockKeys.type: DatabaseEmbedBlockComponentBuilder(
        editorState: _editorState,
        canEdit: canEdit,
      ),
    };
    final editorStyle = buildNotifyEditorStyle(theme);

    final isDark = theme.brightness == Brightness.dark;
    final iosBlue = isDark ? AppPalette.iosBlueDark : AppPalette.iosBlue;
    final secondaryLabel =
        isDark ? AppPalette.secondaryLabelDark : AppPalette.secondaryLabelLight;
    final separatorColor =
        isDark ? AppPalette.separatorDark : AppPalette.separatorLight;
    final canvasBg = isDark ? AppPalette.groupedBgDark : AppPalette.cardBgLight;
    final toolbarBg =
        isDark ? AppPalette.cardBgDark : AppPalette.groupedBgLight;

    final editorBody = ColoredBox(
      color: canvasBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.page.title,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                              height: 1.15,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Diperbarui ${formatShortIndonesianDate(widget.page.updatedAt)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: secondaryLabel,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    if (canEdit)
                      _SyncStatusChip(status: syncStatus)
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: toolbarBg,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.visibility_outlined,
                              size: 14,
                              color: secondaryLabel,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Read-only',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: secondaryLabel,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: toolbarBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        if (canEdit) ...[
                          Tooltip(
                            message: 'Notify AI',
                            child: Material(
                              color: iosBlue
                                  .withValues(alpha: isDark ? 0.24 : 0.12),
                              borderRadius: BorderRadius.circular(9),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(9),
                                onTap: () => showAiAssistantSheet(
                                  context: context,
                                  ref: ref,
                                  pageTitle: widget.page.title,
                                  editorState: _editorState,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.auto_awesome,
                                        size: 15,
                                        color: iosBlue,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Notify AI',
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                          color: iosBlue,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 0.8,
                            height: 18,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            color: separatorColor.withValues(alpha: 0.6),
                          ),
                        ],
                        IconButton(
                          tooltip: 'Komentar',
                          onPressed: _showCommentsSheet,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 34, minHeight: 34),
                          icon: Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 19,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Riwayat versi',
                          onPressed: _showVersionsSheet,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 34, minHeight: 34),
                          icon: Icon(
                            Icons.history_rounded,
                            size: 20,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (canEdit) ...[
                          IconButton(
                            tooltip: 'Bagikan',
                            onPressed: _showSharePageSheet,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            icon: Icon(
                              Icons.ios_share_rounded,
                              size: 19,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Sisipkan media',
                            onPressed: _showInsertMediaSheet,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            icon: Icon(
                              Icons.photo_outlined,
                              size: 20,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Sisipkan database',
                            onPressed: _showEmbedDatabaseSheet,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            icon: Icon(
                              Icons.table_chart_outlined,
                              size: 19,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (collaborators.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _PagePresenceBanner(collaborators: collaborators),
                ],
              ],
            ),
          ),
          Divider(
            height: 0.5,
            thickness: 0.5,
            color: separatorColor.withValues(alpha: 0.45),
          ),
          Expanded(
            child: AppFlowyEditor(
              key: ValueKey('editor_${widget.page.id}_$_editorRevision'),
              editorState: _editorState,
              editorScrollController: _scrollController,
              editorStyle: editorStyle,
              blockComponentBuilders: builders,
              editable: canEdit,
              showMagnifier: canEdit,
              footer: const SizedBox(height: 120),
            ),
          ),
        ],
      ),
    );

    if (!canEdit) return editorBody;

    return MobileToolbarV2(
      toolbarHeight: 48,
      toolbarItems: [
        textDecorationMobileToolbarItemV2,
        buildTextAndBackgroundColorMobileToolbarItem(),
        blocksMobileToolbarItem,
        linkMobileToolbarItem,
        dividerMobileToolbarItem,
      ],
      editorState: _editorState,
      child: editorBody,
    );
  }
}

class _PagePresenceBanner extends StatelessWidget {
  const _PagePresenceBanner({required this.collaborators});

  final List<OnlineMember> collaborators;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final iosBlue = isDark ? AppPalette.iosBlueDark : AppPalette.iosBlue;
    final names = collaborators.map((c) => c.displayName).join(', ');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: iosBlue.withValues(alpha: isDark ? 0.2 : 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          ...collaborators.take(3).map(
                (member) => Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: iosBlue,
                    child: Text(
                      member.initials,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'Online di halaman ini: $names',
              style: theme.textTheme.labelSmall?.copyWith(
                color: iosBlue,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncStatusChip extends StatelessWidget {
  const _SyncStatusChip({required this.status});

  final EditorSyncStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final (icon, label, tint) = switch (status) {
      EditorSyncStatus.saved => (
          Icons.cloud_done_outlined,
          'Saved',
          isDark ? AppPalette.iosGreenDark : AppPalette.iosGreen,
        ),
      EditorSyncStatus.saving => (
          Icons.sync_rounded,
          'Menyimpan...',
          isDark ? AppPalette.iosBlueDark : AppPalette.iosBlue,
        ),
      EditorSyncStatus.localOnly => (
          Icons.cloud_off_outlined,
          'Lokal',
          isDark ? AppPalette.secondaryLabelDark : AppPalette.secondaryLabelLight,
        ),
      EditorSyncStatus.error => (
          Icons.error_outline_rounded,
          'Gagal',
          isDark ? AppPalette.iosRedDark : AppPalette.iosRed,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: tint),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: tint,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Konfigurasi [EditorStyle] standar Notify untuk mode edit dan pratinjau publik.
EditorStyle buildNotifyEditorStyle(ThemeData theme) {
  return EditorStyle.mobile(
    cursorColor: theme.colorScheme.primary,
    dragHandleColor: theme.colorScheme.primary,
    selectionColor: theme.colorScheme.primary.withValues(alpha: 0.25),
    textStyleConfiguration: TextStyleConfiguration(
      text: TextStyle(
        fontFamily: AppTheme.fontFamily,
        fontSize: 15.5,
        height: 1.55,
        color: theme.colorScheme.onSurface,
      ),
      bold: const TextStyle(fontWeight: FontWeight.w700),
      italic: const TextStyle(fontStyle: FontStyle.italic),
      underline: const TextStyle(decoration: TextDecoration.underline),
      strikethrough: const TextStyle(decoration: TextDecoration.lineThrough),
      code: TextStyle(
        fontFamily: 'monospace',
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
      ),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
  );
}
