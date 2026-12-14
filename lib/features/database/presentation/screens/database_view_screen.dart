import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/database/presentation/widgets/database_board_view.dart';
import 'package:notify/features/database/presentation/widgets/database_table_view.dart';

/// Layar utama untuk menampilkan satu database dengan switcher Table & Board.
class DatabaseViewScreen extends ConsumerWidget {
  const DatabaseViewScreen({
    super.key,
    required this.database,
  });

  final DatabaseModel database;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final viewType = ref.watch(databaseViewTypeProvider);
    final fieldsAsync = ref.watch(databaseFieldsProvider(database.id));
    final rowsAsync = ref.watch(databaseRowsProvider(database.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Icon(
                viewType == DatabaseViewType.board
                    ? Icons.view_kanban_outlined
                    : Icons.table_chart_outlined,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  database.title,
                  style: theme.textTheme.headlineSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              SegmentedButton<DatabaseViewType>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: DatabaseViewType.table,
                    icon: Icon(Icons.grid_on, size: 16),
                    label: Text('Table'),
                  ),
                  ButtonSegment(
                    value: DatabaseViewType.board,
                    icon: Icon(Icons.view_kanban_outlined, size: 16),
                    label: Text('Board'),
                  ),
                ],
                selected: {viewType},
                onSelectionChanged: (selection) {
                  ref
                      .read(databaseViewTypeProvider.notifier)
                      .setView(selection.first);
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: fieldsAsync.when(
            data: (fields) => rowsAsync.when(
              data: (rows) => switch (viewType) {
                DatabaseViewType.table => DatabaseTableView(
                    database: database,
                    fields: fields,
                    rows: rows,
                  ),
                DatabaseViewType.board => DatabaseBoardView(
                    database: database,
                    fields: fields,
                    rows: rows,
                  ),
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Text('Gagal memuat baris: $error'),
              ),
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Text('Gagal memuat kolom: $error'),
            ),
          ),
        ),
      ],
    );
  }
}
