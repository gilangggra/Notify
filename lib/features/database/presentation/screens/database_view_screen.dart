import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/widgets/database_table_view.dart';

/// Layar utama untuk menampilkan satu database (Table View di Step 2.2, siap
/// ditambah Board & Calendar di Step 2.3/2.4).
class DatabaseViewScreen extends ConsumerWidget {
  const DatabaseViewScreen({
    super.key,
    required this.database,
  });

  final DatabaseModel database;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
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
                Icons.table_chart_outlined,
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
              const Chip(
                avatar: Icon(Icons.grid_on, size: 16),
                label: Text('Table'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: fieldsAsync.when(
            data: (fields) => rowsAsync.when(
              data: (rows) => DatabaseTableView(
                database: database,
                fields: fields,
                rows: rows,
              ),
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
