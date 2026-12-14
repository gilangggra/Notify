import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';

/// Toolbar ringkas untuk mengaktifkan atau menghapus Filter & Sort pada database.
class DatabaseFilterSortBar extends ConsumerWidget {
  const DatabaseFilterSortBar({
    super.key,
    required this.fields,
  });

  final List<DatabaseFieldModel> fields;

  String _filterLabel(DatabaseFilter? filter) {
    if (filter == null) return 'Filter';
    final field = _findField(filter.fieldId);
    if (field == null) return 'Filter';

    if (field.type == DatabaseFieldType.select ||
        field.type == DatabaseFieldType.multiSelect) {
      for (final opt in field.options) {
        if (opt.id == filter.value) return '${field.name}: ${opt.name}';
      }
    }
    if (field.type == DatabaseFieldType.checkbox) {
      return '${field.name}: ${filter.value == true ? 'Ya' : 'Tidak'}';
    }
    return '${field.name}: ${filter.value}';
  }

  String _sortLabel(DatabaseSort? sort) {
    if (sort == null) return 'Sort';
    final field = _findField(sort.fieldId);
    if (field == null) return 'Sort';
    return '${field.name} ${sort.ascending ? '↑' : '↓'}';
  }

  DatabaseFieldModel? _findField(String id) {
    for (final f in fields) {
      if (f.id == id) return f;
    }
    return null;
  }

  Future<void> _showFilterSheet(BuildContext context, WidgetRef ref) async {
    final activeFilter = ref.read(databaseFilterProvider);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Filter Berdasarkan Kolom',
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                    ),
                    if (activeFilter != null)
                      TextButton(
                        onPressed: () {
                          ref.read(databaseFilterProvider.notifier).clear();
                          Navigator.of(sheetContext).pop();
                        },
                        child: const Text('Reset'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              ...fields.map(
                (field) => ListTile(
                  title: Text(field.name),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await _pickFilterValue(context, ref, field);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickFilterValue(
    BuildContext context,
    WidgetRef ref,
    DatabaseFieldModel field,
  ) async {
    if (field.type == DatabaseFieldType.checkbox) {
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text('${field.name}: Tercentang (Ya)'),
                onTap: () {
                  ref
                      .read(databaseFilterProvider.notifier)
                      .setFilter(DatabaseFilter(fieldId: field.id, value: true));
                  Navigator.of(ctx).pop();
                },
              ),
              ListTile(
                title: Text('${field.name}: Belum (Tidak)'),
                onTap: () {
                  ref.read(databaseFilterProvider.notifier).setFilter(
                        DatabaseFilter(fieldId: field.id, value: false),
                      );
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ),
      );
      return;
    }

    if ((field.type == DatabaseFieldType.select ||
            field.type == DatabaseFieldType.multiSelect) &&
        field.options.isNotEmpty) {
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: field.options
                .map(
                  (opt) => ListTile(
                    title: Text(opt.name),
                    onTap: () {
                      ref.read(databaseFilterProvider.notifier).setFilter(
                            DatabaseFilter(fieldId: field.id, value: opt.id),
                          );
                      Navigator.of(ctx).pop();
                    },
                  ),
                )
                .toList(),
          ),
        ),
      );
      return;
    }

    final query = await showTextPromptDialog(
      context: context,
      title: 'Filter ${field.name}',
      labelText: 'Kata kunci',
      hintText: 'Tampilkan yang mengandung...',
      confirmLabel: 'Terapkan',
    );
    if (query == null) return;

    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      ref.read(databaseFilterProvider.notifier).clear();
    } else {
      ref.read(databaseFilterProvider.notifier).setFilter(
            DatabaseFilter(fieldId: field.id, value: trimmed),
          );
    }
  }

  Future<void> _showSortSheet(BuildContext context, WidgetRef ref) async {
    final activeSort = ref.read(databaseSortProvider);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Urutkan Berdasarkan',
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                    ),
                    if (activeSort != null)
                      TextButton(
                        onPressed: () {
                          ref.read(databaseSortProvider.notifier).clear();
                          Navigator.of(sheetContext).pop();
                        },
                        child: const Text('Reset'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              ...fields.map(
                (field) => ListTile(
                  title: Text(field.name),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Urut naik (${field.name})',
                        onPressed: () {
                          ref.read(databaseSortProvider.notifier).setSort(
                                DatabaseSort(fieldId: field.id, ascending: true),
                              );
                          Navigator.of(sheetContext).pop();
                        },
                        icon: const Icon(Icons.arrow_upward),
                      ),
                      IconButton(
                        tooltip: 'Urut turun (${field.name})',
                        onPressed: () {
                          ref.read(databaseSortProvider.notifier).setSort(
                                DatabaseSort(
                                  fieldId: field.id,
                                  ascending: false,
                                ),
                              );
                          Navigator.of(sheetContext).pop();
                        },
                        icon: const Icon(Icons.arrow_downward),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(databaseFilterProvider);
    final sort = ref.watch(databaseSortProvider);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Row(
        children: [
          InputChip(
            avatar: const Icon(Icons.filter_list, size: 16),
            label: Text(_filterLabel(filter)),
            selected: filter != null,
            onPressed: fields.isEmpty ? null : () => _showFilterSheet(context, ref),
            onDeleted: filter != null
                ? () => ref.read(databaseFilterProvider.notifier).clear()
                : null,
          ),
          const SizedBox(width: AppSpacing.sm),
          InputChip(
            avatar: const Icon(Icons.sort, size: 16),
            label: Text(_sortLabel(sort)),
            selected: sort != null,
            onPressed: fields.isEmpty ? null : () => _showSortSheet(context, ref),
            onDeleted: sort != null
                ? () => ref.read(databaseSortProvider.notifier).clear()
                : null,
          ),
        ],
      ),
    );
  }
}
