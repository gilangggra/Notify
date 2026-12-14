import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/editor/application/editor_service.dart';
import 'package:notify/features/editor/presentation/widgets/database_embed_block.dart';
import 'package:notify/features/editor/presentation/widgets/page_editor_view.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

/// Layar read-only untuk membuka halaman yang dibagikan lewat tautan publik (`/shared/:token`).
class SharedPageScreen extends ConsumerWidget {
  const SharedPageScreen({
    super.key,
    required this.token,
  });

  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageAsync = ref.watch(sharedPageProvider(token));

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(pageAsync.value?.title ?? 'Halaman Publik'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: AppSpacing.sm),
            child: Chip(
              avatar: Icon(Icons.public, size: 16),
              label: Text('Publik • Read-only'),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ],
      ),
      body: pageAsync.when(
        data: (page) {
          if (page == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.link_off_outlined,
                      size: 56,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Tautan Tidak Tersedia',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    const Text(
                      'Halaman tidak ditemukan atau tautan berbagi telah dimatikan.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          return _SharedPageBody(page: page);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text('Gagal memuat halaman publik: $error'),
          ),
        ),
      ),
    );
  }
}

class _SharedPageBody extends ConsumerStatefulWidget {
  const _SharedPageBody({required this.page});

  final PageNode page;

  @override
  ConsumerState<_SharedPageBody> createState() => _SharedPageBodyState();
}

class _SharedPageBodyState extends ConsumerState<_SharedPageBody> {
  late final EditorState _editorState;
  late final EditorScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _editorState =
        ref.read(editorServiceProvider).createEditorState(widget.page.contentJson);
    _scrollController = EditorScrollController(
      editorState: _editorState,
      shrinkWrap: false,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _editorState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final builders = <String, BlockComponentBuilder>{
      ...standardBlockComponentBuilderMap,
      DatabaseEmbedBlockKeys.type: DatabaseEmbedBlockComponentBuilder(
        editorState: _editorState,
        canEdit: false,
      ),
    };
    final editorStyle = buildNotifyEditorStyle(theme);

    return AppFlowyEditor(
      editorState: _editorState,
      editorScrollController: _scrollController,
      editorStyle: editorStyle,
      blockComponentBuilders: builders,
      editable: false,
      showMagnifier: false,
      footer: const SizedBox(height: 80),
    );
  }
}
