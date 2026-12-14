import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/database/presentation/widgets/database_board_view.dart';
import 'package:notify/features/database/presentation/widgets/database_calendar_view.dart';
import 'package:notify/features/database/presentation/widgets/database_filter_sort_bar.dart';
import 'package:notify/features/database/presentation/widgets/database_table_view.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Layar utama untuk menampilkan satu database (Table, Board, dan Calendar)
/// lengkap dengan Filter & Sort.
class DatabaseViewScreen extends ConsumerWidget {
  const DatabaseViewScreen({
    super.key,
    required this.database,
  });

  final DatabaseModel database;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final readOnly = !ref.watch(activeWorkspaceRoleProvider).canEdit;
    final viewType = ref.watch(databaseViewTypeProvider);
    final filter = ref.watch(databaseFilterProvider);
    final sort = ref.watch(databaseSortProvider);
    final service = ref.watch(databaseServiceProvider);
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
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              Icon(
                switch (viewType) {
                  DatabaseViewType.table => Icons.table_chart_outlined,
                  DatabaseViewType.board => Icons.view_kanban_outlined,
                  DatabaseViewType.calendar => Icons.calendar_month_outlined,
                },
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
              if (readOnly)
                const Chip(
                  avatar: Icon(Icons.visibility_outlined, size: 16),
                  label: Text('Read-only'),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: SegmentedButton<DatabaseViewType>(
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
              ButtonSegment(
                value: DatabaseViewType.calendar,
                icon: Icon(Icons.calendar_month_outlined, size: 16),
                label: Text('Calendar'),
              ),
            ],
            selected: {viewType},
            onSelectionChanged: (selection) {
              ref
                  .read(databaseViewTypeProvider.notifier)
                  .setView(selection.first);
            },
          ),
        ),
        fieldsAsync.when(
          data: (fields) => DatabaseFilterSortBar(fields: fields),
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
        ),
        const Divider(height: 1),
        Expanded(
          child: fieldsAsync.when(
            data: (fields) => rowsAsync.when(
              data: (rows) {
                final visibleRows = service.applyFilterAndSort(
                  fields: fields,
                  rows: rows,
                  filter: filter,
                  sort: sort,
                );
                return switch (viewType) {
                  DatabaseViewType.table => DatabaseTableView(
                      database: database,
                      fields: fields,
                      rows: visibleRows,
                      readOnly: readOnly,
                    ),
                  DatabaseViewType.board => DatabaseBoardView(
                      database: database,
                      fields: fields,
                      rows: visibleRows,
                      readOnly: readOnly,
                    ),
                  DatabaseViewType.calendar => DatabaseCalendarView(
                      database: database,
                      fields: fields,
                      rows: visibleRows,
                      readOnly: readOnly,
                    ),
                };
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
