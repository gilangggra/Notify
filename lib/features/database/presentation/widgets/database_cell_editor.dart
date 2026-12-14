import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/application/formula_evaluator.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';

/// Sel interaktif untuk menampilkan dan mengedit nilai satu properti pada baris database.
class DatabaseCellEditor extends ConsumerWidget {
  const DatabaseCellEditor({
    super.key,
    required this.field,
    required this.value,
    required this.onChanged,
    this.allFields = const [],
    this.row,
    this.readOnly = false,
  });

  final DatabaseFieldModel field;
  final Object? value;
  final ValueChanged<Object?> onChanged;
  final List<DatabaseFieldModel> allFields;
  final DatabaseRowModel? row;
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    if (field.type == DatabaseFieldType.checkbox) {
      final checked = value == true;
      return SizedBox(
        height: 48,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Checkbox(
            value: checked,
            onChanged: readOnly ? null : (next) => onChanged(next ?? false),
          ),
        ),
      );
    }

    if (field.type == DatabaseFieldType.formula) {
      final computed = row == null
          ? ''
          : FormulaEvaluator.evaluate(
              expression: field.formulaExpression,
              fields: allFields,
              row: row!,
            );
      final display = computed?.toString() ?? '';
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              display.isEmpty ? '-' : display,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
                color: display.startsWith('#')
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    return InkWell(
      onTap: readOnly ? null : () => _openEditor(context, ref),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: _buildDisplay(theme, ref),
          ),
        ),
      ),
    );
  }

  Widget _buildDisplay(ThemeData theme, WidgetRef ref) {
    switch (field.type) {
      case DatabaseFieldType.select:
        final selectedId = value as String?;
        final option = _findOption(selectedId);
        if (option == null) {
          return Text(
            'Pilih...',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          );
        }
        return _OptionTag(option: option);

      case DatabaseFieldType.multiSelect:
        final selectedIds = value is List
            ? (value as List).whereType<String>().toList()
            : const <String>[];
        if (selectedIds.isEmpty) {
          return Text(
            'Pilih...',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          );
        }
        return Wrap(
          spacing: 4,
          runSpacing: 4,
          children: selectedIds
              .map(_findOption)
              .whereType<SelectOption>()
              .map((o) => _OptionTag(option: o))
              .toList(),
        );

      case DatabaseFieldType.relation:
        final targetDbId = field.relationTargetDatabaseId;
        final linkedIds = value is List
            ? (value as List).whereType<String>().toList()
            : const <String>[];
        if (targetDbId == null || linkedIds.isEmpty) {
          return Text(
            'Tautkan...',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          );
        }
        final targetFields =
            ref.watch(databaseFieldsProvider(targetDbId)).value ?? const [];
        final targetRows =
            ref.watch(databaseRowsProvider(targetDbId)).value ?? const [];
        final service = ref.watch(databaseServiceProvider);
        final rowById = {for (final r in targetRows) r.id: r};

        return Wrap(
          spacing: 4,
          runSpacing: 4,
          children: linkedIds.map((id) {
            final linkedRow = rowById[id];
            final title = linkedRow == null
                ? 'Baris terhapus'
                : service.resolveRowTitle(fields: targetFields, row: linkedRow);
            return _OptionTag(
              option: SelectOption(
                id: id,
                name: title,
                colorHex: '#3B5BDB',
              ),
            );
          }).toList(),
        );

      case DatabaseFieldType.date:
        final raw = value as String?;
        final display = raw != null && raw.length >= 10
            ? raw.substring(0, 10)
            : 'Pilih tanggal';
        return Text(
          display,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: raw == null ? theme.colorScheme.onSurfaceVariant : null,
          ),
        );

      case DatabaseFieldType.text:
      case DatabaseFieldType.number:
      case DatabaseFieldType.url:
        final text = value?.toString() ?? '';
        return Text(
          text.isEmpty ? '-' : text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: text.isEmpty
                ? theme.colorScheme.onSurfaceVariant
                : (field.type == DatabaseFieldType.url
                    ? theme.colorScheme.primary
                    : null),
          ),
        );

      case DatabaseFieldType.checkbox:
      case DatabaseFieldType.formula:
        return const SizedBox.shrink();
    }
  }

  SelectOption? _findOption(String? id) {
    if (id == null) return null;
    for (final opt in field.options) {
      if (opt.id == id) return opt;
    }
    return null;
  }

  Future<void> _openEditor(BuildContext context, WidgetRef ref) async {
    switch (field.type) {
      case DatabaseFieldType.date:
        final current =
            value is String ? DateTime.tryParse(value as String) : null;
        final picked = await showDatePicker(
          context: context,
          initialDate: current ?? DateTime.now(),
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (picked != null) {
          onChanged(picked.toIso8601String().substring(0, 10));
        }
        return;

      case DatabaseFieldType.select:
        await _showSelectSheet(context);
        return;

      case DatabaseFieldType.multiSelect:
        await _showMultiSelectSheet(context);
        return;

      case DatabaseFieldType.relation:
        await _showRelationSheet(context);
        return;

      case DatabaseFieldType.text:
      case DatabaseFieldType.number:
      case DatabaseFieldType.url:
        await _showTextDialog(context);
        return;

      case DatabaseFieldType.checkbox:
      case DatabaseFieldType.formula:
        return;
    }
  }

  Future<void> _showTextDialog(BuildContext context) async {
    final keyboardType = switch (field.type) {
      DatabaseFieldType.number =>
        const TextInputType.numberWithOptions(decimal: true),
      DatabaseFieldType.url => TextInputType.url,
      _ => TextInputType.text,
    };

    final result = await showTextPromptDialog(
      context: context,
      title: field.name,
      labelText: field.name,
      hintText: 'Isi ${field.name}...',
      initialValue: value?.toString() ?? '',
      keyboardType: keyboardType,
    );

    if (result == null) return;
    final trimmed = result.trim();
    if (trimmed.isEmpty) {
      onChanged(null);
      return;
    }
    if (field.type == DatabaseFieldType.number) {
      final parsed = num.tryParse(trimmed);
      onChanged(parsed ?? trimmed);
      return;
    }
    onChanged(trimmed);
  }

  Future<void> _showSelectSheet(BuildContext context) async {
    final selectedId = value as String?;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Text(
                field.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (field.options.isEmpty)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Text('Belum ada opsi untuk kolom ini.'),
              )
            else
              ...field.options.map(
                (opt) => ListTile(
                  leading: _OptionTag(option: opt),
                  trailing:
                      opt.id == selectedId ? const Icon(Icons.check) : null,
                  onTap: () {
                    onChanged(opt.id);
                    Navigator.of(context).pop();
                  },
                ),
              ),
            if (selectedId != null)
              ListTile(
                leading: const Icon(Icons.clear),
                title: const Text('Kosongkan'),
                onTap: () {
                  onChanged(null);
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showMultiSelectSheet(BuildContext context) async {
    final current = value is List
        ? (value as List).whereType<String>().toSet()
        : <String>{};

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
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
                        field.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    FilledButton(
                      onPressed: () {
                        onChanged(current.toList());
                        Navigator.of(context).pop();
                      },
                      child: const Text('Selesai'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (field.options.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: Text('Belum ada opsi untuk kolom ini.'),
                )
              else
                ...field.options.map(
                  (opt) => CheckboxListTile(
                    value: current.contains(opt.id),
                    title: Align(
                      alignment: Alignment.centerLeft,
                      child: _OptionTag(option: opt),
                    ),
                    onChanged: (checked) {
                      setModalState(() {
                        if (checked == true) {
                          current.add(opt.id);
                        } else {
                          current.remove(opt.id);
                        }
                      });
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showRelationSheet(BuildContext context) async {
    final targetDbId = field.relationTargetDatabaseId;
    if (targetDbId == null) return;

    final current = value is List
        ? (value as List).whereType<String>().toSet()
        : <String>{};

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => Consumer(
        builder: (sheetContext, ref, _) {
          final targetFields =
              ref.watch(databaseFieldsProvider(targetDbId)).value ?? const [];
          final targetRows =
              ref.watch(databaseRowsProvider(targetDbId)).value ?? const [];
          final service = ref.watch(databaseServiceProvider);

          return StatefulBuilder(
            builder: (sheetContext, setModalState) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            field.name,
                            style: Theme.of(sheetContext).textTheme.titleLarge,
                          ),
                        ),
                        FilledButton(
                          onPressed: () {
                            onChanged(current.toList());
                            Navigator.of(sheetContext).pop();
                          },
                          child: const Text('Selesai'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (targetRows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(AppSpacing.md),
                      child: Text('Database target belum memiliki baris data.'),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: targetRows.length,
                        itemBuilder: (_, index) {
                          final targetRow = targetRows[index];
                          final title = service.resolveRowTitle(
                            fields: targetFields,
                            row: targetRow,
                          );
                          return CheckboxListTile(
                            value: current.contains(targetRow.id),
                            title: Text(title),
                            onChanged: (checked) {
                              setModalState(() {
                                if (checked == true) {
                                  current.add(targetRow.id);
                                } else {
                                  current.remove(targetRow.id);
                                }
                              });
                            },
                          );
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
}

class _OptionTag extends StatelessWidget {
  const _OptionTag({required this.option});

  final SelectOption option;

  @override
  Widget build(BuildContext context) {
    final baseColor = Color(parseHexColorValue(option.colorHex));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: baseColor.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: baseColor.withValues(alpha: 0.4)),
      ),
      child: Text(
        option.name,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
