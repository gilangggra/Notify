import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/database/presentation/widgets/database_cell_editor.dart';

/// Tampilan Table / Grid mobile-friendly untuk database dinamis.
class DatabaseTableView extends ConsumerWidget {
  const DatabaseTableView({
    super.key,
    required this.database,
    required this.fields,
    required this.rows,
    this.readOnly = false,
  });

  final DatabaseModel database;
  final List<DatabaseFieldModel> fields;
  final List<DatabaseRowModel> rows;
  final bool readOnly;

  static const double _columnWidth = 156;
  static const double _actionColumnWidth = 56;

  Future<void> _showAddFieldDialog(BuildContext context, WidgetRef ref) async {
    final databases =
        ref.read(workspaceDatabasesProvider).value ?? const <DatabaseModel>[];
    final result = await showDialog<_AddFieldInput>(
      context: context,
      builder: (_) => _AddFieldDialog(
        currentDatabaseId: database.id,
        databases: databases,
      ),
    );

    if (result == null) return;

    await ref.read(databaseControllerProvider.notifier).addField(
          databaseId: database.id,
          name: result.name,
          type: result.type,
          options: result.options,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outlineVariant.withValues(alpha: 0.6);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: (fields.length * _columnWidth) + _actionColumnWidth + 110,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      border: Border(
                        top: BorderSide(color: borderColor),
                        bottom: BorderSide(color: borderColor),
                      ),
                    ),
                    child: Row(
                      children: [
                        ...fields.map(
                          (field) => Container(
                            width: _columnWidth,
                            height: 48,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                            ),
                            decoration: BoxDecoration(
                              border: Border(
                                right: BorderSide(color: borderColor),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _fieldTypeIcon(field.type),
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    field.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (!readOnly)
                                  PopupMenuButton<String>(
                                    tooltip: 'Opsi kolom',
                                    onSelected: (value) {
                                      if (value == 'delete') {
                                        ref
                                            .read(databaseControllerProvider
                                                .notifier)
                                            .deleteField(field.id);
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Hapus kolom'),
                                      ),
                                    ],
                                    child: const Icon(
                                      Icons.more_vert,
                                      size: 16,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 110,
                          height: 48,
                          child: readOnly
                              ? null
                              : TextButton.icon(
                                  onPressed: () =>
                                      _showAddFieldDialog(context, ref),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('Kolom'),
                                ),
                        ),
                        const SizedBox(width: _actionColumnWidth),
                      ],
                    ),
                  ),
                  Expanded(
                    child: rows.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: Text(
                                'Belum ada baris data. Ketuk "+ Tambah Baris".',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          )
                        : ListView.builder(
                            itemCount: rows.length,
                            itemBuilder: (context, index) {
                              final row = rows[index];
                              return Container(
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(color: borderColor),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    ...fields.map(
                                      (field) => Container(
                                        width: _columnWidth,
                                        decoration: BoxDecoration(
                                          border: Border(
                                            right: BorderSide(
                                              color: borderColor,
                                            ),
                                          ),
                                        ),
                                        child: DatabaseCellEditor(
                                          field: field,
                                          value: row.cells[field.id],
                                          allFields: fields,
                                          row: row,
                                          readOnly: readOnly,
                                          onChanged: (nextValue) {
                                            ref
                                                .read(databaseControllerProvider
                                                    .notifier)
                                                .setCellValue(
                                                  row: row,
                                                  fieldId: field.id,
                                                  value: nextValue,
                                                );
                                          },
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 110),
                                    SizedBox(
                                      width: _actionColumnWidth,
                                      child: readOnly
                                          ? null
                                          : IconButton(
                                              tooltip: 'Hapus baris',
                                              onPressed: () {
                                                ref
                                                    .read(
                                                      databaseControllerProvider
                                                          .notifier,
                                                    )
                                                    .deleteRow(row.id);
                                              },
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                size: 18,
                                              ),
                                            ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!readOnly) ...[
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  ref
                      .read(databaseControllerProvider.notifier)
                      .addRow(databaseId: database.id);
                },
                icon: const Icon(Icons.add),
                label: const Text('Tambah Baris'),
              ),
            ),
          ),
        ],
      ],
    );
  }

  static IconData _fieldTypeIcon(DatabaseFieldType type) {
    return switch (type) {
      DatabaseFieldType.text => Icons.notes_outlined,
      DatabaseFieldType.number => Icons.tag,
      DatabaseFieldType.checkbox => Icons.check_box_outlined,
      DatabaseFieldType.date => Icons.calendar_today_outlined,
      DatabaseFieldType.url => Icons.link,
      DatabaseFieldType.select => Icons.arrow_drop_down_circle_outlined,
      DatabaseFieldType.multiSelect => Icons.checklist_outlined,
      DatabaseFieldType.relation => Icons.call_made_outlined,
      DatabaseFieldType.formula => Icons.functions_outlined,
    };
  }
}

class _AddFieldInput {
  const _AddFieldInput({
    required this.name,
    required this.type,
    required this.options,
  });

  final String name;
  final DatabaseFieldType type;
  final List<SelectOption> options;
}

class _AddFieldDialog extends StatefulWidget {
  const _AddFieldDialog({
    required this.currentDatabaseId,
    required this.databases,
  });

  final String currentDatabaseId;
  final List<DatabaseModel> databases;

  @override
  State<_AddFieldDialog> createState() => _AddFieldDialogState();
}

class _AddFieldDialogState extends State<_AddFieldDialog> {
  final _nameController = TextEditingController();
  final _extraController = TextEditingController();
  var _selectedType = DatabaseFieldType.text;
  String? _targetDatabaseId;

  @override
  void initState() {
    super.initState();
    for (final db in widget.databases) {
      if (db.id != widget.currentDatabaseId) {
        _targetDatabaseId = db.id;
        break;
      }
    }
    _targetDatabaseId ??= widget.databases.firstOrNull?.id;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _extraController.dispose();
    super.dispose();
  }

  List<SelectOption> _buildOptions() {
    if (_selectedType == DatabaseFieldType.relation) {
      final target = _targetDatabaseId ?? '';
      if (target.isEmpty) return const [];
      return [SelectOption(id: '__target__', name: target, colorHex: '#3B5BDB')];
    }
    if (_selectedType == DatabaseFieldType.formula) {
      return [
        SelectOption(
          id: '__formula__',
          name: _extraController.text.trim(),
          colorHex: '#64748B',
        ),
      ];
    }
    if (_selectedType == DatabaseFieldType.select ||
        _selectedType == DatabaseFieldType.multiSelect) {
      const palette = ['#64748B', '#3B82F6', '#22C55E', '#F59E0B', '#EF4444'];
      final parts = _extraController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      return [
        for (var i = 0; i < parts.length; i++)
          SelectOption(
            id: 'opt_${i}_${parts[i].toLowerCase().replaceAll(' ', '_')}',
            name: parts[i],
            colorHex: palette[i % palette.length],
          ),
      ];
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Kolom'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nama kolom',
                hintText: 'Contoh: Tenggat, Total, Proyek',
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<DatabaseFieldType>(
              initialValue: _selectedType,
              decoration: const InputDecoration(
                labelText: 'Tipe properti',
              ),
              items: DatabaseFieldType.values
                  .map(
                    (type) => DropdownMenuItem(
                      value: type,
                      child: Text(_fieldTypeLabel(type)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedType = value);
                }
              },
            ),
            if (_selectedType == DatabaseFieldType.select ||
                _selectedType == DatabaseFieldType.multiSelect) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _extraController,
                decoration: const InputDecoration(
                  labelText: 'Opsi (pisahkan dengan koma)',
                  hintText: 'Rendah, Sedang, Tinggi',
                ),
              ),
            ],
            if (_selectedType == DatabaseFieldType.formula) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _extraController,
                decoration: const InputDecoration(
                  labelText: 'Ekspresi formula',
                  hintText: '{Harga} * {Qty}',
                ),
              ),
            ],
            if (_selectedType == DatabaseFieldType.relation &&
                widget.databases.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _targetDatabaseId,
                decoration: const InputDecoration(
                  labelText: 'Database target',
                ),
                items: widget.databases
                    .map(
                      (db) => DropdownMenuItem(
                        value: db.id,
                        child: Text(db.title),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _targetDatabaseId = value);
                  }
                },
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            _AddFieldInput(
              name: _nameController.text,
              type: _selectedType,
              options: _buildOptions(),
            ),
          ),
          child: const Text('Tambah'),
        ),
      ],
    );
  }

  static String _fieldTypeLabel(DatabaseFieldType type) {
    return switch (type) {
      DatabaseFieldType.text => 'Text',
      DatabaseFieldType.number => 'Number',
      DatabaseFieldType.checkbox => 'Checkbox',
      DatabaseFieldType.date => 'Date',
      DatabaseFieldType.url => 'URL',
      DatabaseFieldType.select => 'Select',
      DatabaseFieldType.multiSelect => 'Multi-Select',
      DatabaseFieldType.relation => 'Relation',
      DatabaseFieldType.formula => 'Formula',
    };
  }
}
