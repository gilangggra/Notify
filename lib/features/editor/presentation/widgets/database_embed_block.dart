import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';

class DatabaseEmbedBlockKeys {
  const DatabaseEmbedBlockKeys._();

  static const String type = 'database_embed';
  static const String databaseId = 'database_id';
}

/// Membuat node blok `database_embed` untuk disisipkan ke dokumen AppFlowyEditor.
Node databaseEmbedNode({required String databaseId}) {
  return Node(
    type: DatabaseEmbedBlockKeys.type,
    attributes: {
      DatabaseEmbedBlockKeys.databaseId: databaseId,
    },
  );
}

class DatabaseEmbedBlockComponentBuilder extends BlockComponentBuilder {
  DatabaseEmbedBlockComponentBuilder({
    required this.editorState,
    this.canEdit = true,
    super.configuration,
  });

  final EditorState editorState;
  final bool canEdit;

  @override
  BlockComponentWidget build(BlockComponentContext blockComponentContext) {
    final node = blockComponentContext.node;
    return DatabaseEmbedBlockComponentWidget(
      key: node.key,
      node: node,
      editorState: editorState,
      canEdit: canEdit,
      configuration: configuration,
      showActions: showActions(node),
      actionBuilder: (context, state) => actionBuilder(
        blockComponentContext,
        state,
      ),
      actionTrailingBuilder: (context, state) => actionTrailingBuilder(
        blockComponentContext,
        state,
      ),
    );
  }

  @override
  BlockComponentValidate get validate =>
      (node) => node.attributes[DatabaseEmbedBlockKeys.databaseId] is String;
}

class DatabaseEmbedBlockComponentWidget extends BlockComponentStatefulWidget {
  const DatabaseEmbedBlockComponentWidget({
    super.key,
    required super.node,
    required this.editorState,
    this.canEdit = true,
    super.showActions,
    super.actionBuilder,
    super.actionTrailingBuilder,
    super.configuration = const BlockComponentConfiguration(),
  });

  final EditorState editorState;
  final bool canEdit;

  @override
  State<DatabaseEmbedBlockComponentWidget> createState() =>
      _DatabaseEmbedBlockComponentWidgetState();
}

class _DatabaseEmbedBlockComponentWidgetState
    extends State<DatabaseEmbedBlockComponentWidget>
    with SelectableMixin, BlockComponentConfigurable {
  @override
  BlockComponentConfiguration get configuration => widget.configuration;

  @override
  Node get node => widget.node;

  final _cardKey = GlobalKey();

  RenderBox? get _renderBox => context.findRenderObject() as RenderBox?;

  Future<void> _removeBlock() async {
    final tx = widget.editorState.transaction..deleteNode(node);
    await widget.editorState.apply(tx);
  }

  @override
  Widget build(BuildContext context) {
    final editorState = widget.editorState;
    final databaseId =
        node.attributes[DatabaseEmbedBlockKeys.databaseId] as String? ?? '';

    Widget child = Padding(
      key: _cardKey,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: _EmbeddedDatabaseCard(
        databaseId: databaseId,
        onRemoveBlock: widget.canEdit ? _removeBlock : null,
      ),
    );

    child = BlockSelectionContainer(
      node: node,
      delegate: this,
      listenable: editorState.selectionNotifier,
      remoteSelection: editorState.remoteSelections,
      blockColor: editorState.editorStyle.selectionColor,
      cursorColor: editorState.editorStyle.cursorColor,
      selectionColor: editorState.editorStyle.selectionColor,
      supportTypes: const [
        BlockSelectionType.block,
        BlockSelectionType.cursor,
        BlockSelectionType.selection,
      ],
      child: child,
    );

    if (widget.showActions && widget.actionBuilder != null) {
      child = BlockComponentActionWrapper(
        node: node,
        actionBuilder: widget.actionBuilder!,
        actionTrailingBuilder: widget.actionTrailingBuilder,
        child: child,
      );
    }

    return Padding(
      padding: margin,
      child: child,
    );
  }

  @override
  Position start() => Position(path: widget.node.path);

  @override
  Position end() => Position(path: widget.node.path, offset: 1);

  @override
  Position getPositionInOffset(Offset start) => end();

  @override
  bool get shouldCursorBlink => false;

  @override
  CursorStyle get cursorStyle => CursorStyle.cover;

  @override
  Rect getBlockRect({bool shiftWithBaseOffset = false}) {
    final rects = getRectsInSelection(Selection.invalid());
    return rects.isEmpty ? Rect.zero : rects.first;
  }

  @override
  Rect? getCursorRectInPosition(
    Position position, {
    bool shiftWithBaseOffset = false,
  }) {
    if (_renderBox == null) return null;
    return getRectsInSelection(
      Selection.collapsed(position),
      shiftWithBaseOffset: shiftWithBaseOffset,
    ).firstOrNull;
  }

  @override
  List<Rect> getRectsInSelection(
    Selection selection, {
    bool shiftWithBaseOffset = false,
  }) {
    if (_renderBox == null) return [];
    final parentBox = context.findRenderObject();
    final cardBox = _cardKey.currentContext?.findRenderObject();
    if (parentBox is RenderBox && cardBox is RenderBox) {
      return [
        (shiftWithBaseOffset
                ? cardBox.localToGlobal(Offset.zero, ancestor: parentBox)
                : Offset.zero) &
            cardBox.size,
      ];
    }
    return [Offset.zero & _renderBox!.size];
  }

  @override
  Selection getSelectionInRange(Offset start, Offset end) =>
      Selection.single(path: widget.node.path, startOffset: 0, endOffset: 1);

  @override
  Offset localToGlobal(Offset offset, {bool shiftWithBaseOffset = false}) =>
      _renderBox?.localToGlobal(offset) ?? offset;
}

class _EmbeddedDatabaseCard extends ConsumerWidget {
  const _EmbeddedDatabaseCard({
    required this.databaseId,
    required this.onRemoveBlock,
  });

  final String databaseId;
  final VoidCallback? onRemoveBlock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final databases = ref.watch(workspaceDatabasesProvider).value ?? const [];
    DatabaseModel? matched;
    for (final db in databases) {
      if (db.id == databaseId) {
        matched = db;
        break;
      }
    }

    if (matched == null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.table_chart_outlined),
          title: const Text('Database tidak ditemukan atau sudah dihapus'),
          trailing: onRemoveBlock == null
              ? null
              : IconButton(
                  tooltip: 'Hapus blok',
                  onPressed: onRemoveBlock,
                  icon: const Icon(Icons.close, size: 18),
                ),
        ),
      );
    }

    final fields =
        ref.watch(databaseFieldsProvider(matched.id)).value ?? const [];
    final rows = ref.watch(databaseRowsProvider(matched.id)).value ?? const [];
    final service = ref.watch(databaseServiceProvider);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.table_chart_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    matched.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${rows.length} baris',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (onRemoveBlock != null)
                  IconButton(
                    tooltip: 'Hapus blok database',
                    onPressed: onRemoveBlock,
                    icon: const Icon(Icons.close, size: 18),
                  ),
              ],
            ),
            if (rows.isNotEmpty) ...[
              const Divider(height: 12),
              ...rows.take(3).map(
                    (row) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          const Icon(Icons.circle, size: 6),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              service.resolveRowTitle(
                                fields: fields,
                                row: row,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                onPressed: () {
                  ref
                      .read(selectedDatabaseIdProvider.notifier)
                      .select(matched!.id);
                },
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Buka Penuh'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
