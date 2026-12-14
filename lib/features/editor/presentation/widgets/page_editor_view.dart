import 'dart:async';

import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/editor/application/editor_service.dart';
import 'package:notify/features/editor/domain/editor_models.dart';
import 'package:notify/features/editor/presentation/controllers/editor_controller.dart';
import 'package:notify/features/editor/presentation/widgets/database_embed_block.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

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
  late final EditorState _editorState;
  late final EditorScrollController _scrollController;
  late final EditorController _editorController;
  StreamSubscription<EditorTransactionValue>? _transactionSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _editorController = ref.read(editorControllerProvider.notifier);
    final editorService = ref.read(editorServiceProvider);
    _editorState = editorService.createEditorState(widget.page.contentJson);
    _scrollController = EditorScrollController(
      editorState: _editorState,
      shrinkWrap: false,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(editorControllerProvider.notifier).setInitialStatus(
            isSynced: widget.page.isSynced,
          );
    });

    _transactionSub = _editorState.transactionStream.listen((event) {
      if (!ref.read(activeWorkspaceRoleProvider).canEdit) return;
      if (event.$1 == TransactionTime.after &&
          event.$2.operations.isNotEmpty) {
        ref.read(editorControllerProvider.notifier).scheduleAutoSave(
              pageId: widget.page.id,
              editorState: _editorState,
            );
      }
    });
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
    final builders = <String, BlockComponentBuilder>{
      ...standardBlockComponentBuilderMap,
      DatabaseEmbedBlockKeys.type: DatabaseEmbedBlockComponentBuilder(
        editorState: _editorState,
        canEdit: canEdit,
      ),
    };
    final editorStyle = EditorStyle.mobile(
      cursorColor: theme.colorScheme.primary,
      dragHandleColor: theme.colorScheme.primary,
      selectionColor: theme.colorScheme.primary.withValues(alpha: 0.25),
      textStyleConfiguration: TextStyleConfiguration(
        text: TextStyle(
          fontSize: 16,
          height: 1.5,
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
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    );

    final editorBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.page.title,
                  style: theme.textTheme.headlineSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              if (canEdit) ...[
                IconButton(
                  tooltip: 'Sisipkan database',
                  onPressed: _showEmbedDatabaseSheet,
                  icon: const Icon(Icons.table_chart_outlined, size: 20),
                ),
                _SyncStatusChip(status: syncStatus),
              ] else
                const Chip(
                  avatar: Icon(Icons.visibility_outlined, size: 16),
                  label: Text('Read-only'),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: AppFlowyEditor(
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

class _SyncStatusChip extends StatelessWidget {
  const _SyncStatusChip({required this.status});

  final EditorSyncStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (status) {
      EditorSyncStatus.saved => (Icons.cloud_done_outlined, 'Saved'),
      EditorSyncStatus.saving => (Icons.sync, 'Menyimpan...'),
      EditorSyncStatus.localOnly => (Icons.cloud_off_outlined, 'Lokal'),
      EditorSyncStatus.error => (Icons.error_outline, 'Gagal'),
    };

    return Chip(
      avatar: Icon(icon, size: 16),
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }
}
