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

    final isDark = theme.brightness == Brightness.dark;
    final iosOrange = isDark ? AppPalette.iosOrangeDark : AppPalette.iosOrange;
    final secondaryLabel =
        isDark ? AppPalette.secondaryLabelDark : AppPalette.secondaryLabelLight;
    final segmentTrackBg =
        isDark ? AppPalette.searchFillDark : AppPalette.searchFillLight;
    final segmentSelectedBg =
        isDark ? const Color(0xFF3A3A3C) : AppPalette.cardBgLight;
    final separatorColor =
        isDark ? AppPalette.separatorDark : AppPalette.separatorLight;

    Widget buildSegment(
      DatabaseViewType type,
      IconData icon,
      String label,
    ) {
      final selected = viewType == type;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => ref.read(databaseViewTypeProvider.notifier).setView(type),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: selected ? segmentSelectedBg : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              boxShadow: selected && !isDark
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: selected
                      ? theme.colorScheme.onSurface
                      : secondaryLabel,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected
                        ? theme.colorScheme.onSurface
                        : secondaryLabel,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            6,
            AppSpacing.md,
            8,
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: iosOrange,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  switch (viewType) {
                    DatabaseViewType.table => Icons.table_chart_rounded,
                    DatabaseViewType.board => Icons.view_kanban_rounded,
                    DatabaseViewType.calendar => Icons.calendar_month_rounded,
                  },
                  color: Colors.white,
                  size: 17,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  database.title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (readOnly)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: segmentTrackBg,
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
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: segmentTrackBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                buildSegment(
                  DatabaseViewType.table,
                  Icons.grid_on_rounded,
                  'Table',
                ),
                buildSegment(
                  DatabaseViewType.board,
                  Icons.view_kanban_outlined,
                  'Board',
                ),
                buildSegment(
                  DatabaseViewType.calendar,
                  Icons.calendar_month_outlined,
                  'Calendar',
                ),
              ],
            ),
          ),
        ),
        fieldsAsync.when(
          data: (fields) => DatabaseFilterSortBar(fields: fields),
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
        ),
        Divider(
          height: 0.5,
          thickness: 0.5,
          color: separatorColor.withValues(alpha: 0.55),
        ),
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
