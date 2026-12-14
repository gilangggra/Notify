import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/database/domain/database_models.dart';

/// Sel interaktif untuk menampilkan dan mengedit nilai satu properti pada baris database.
class DatabaseCellEditor extends StatelessWidget {
  const DatabaseCellEditor({
    super.key,
    required this.field,
    required this.value,
    required this.onChanged,
  });

  final DatabaseFieldModel field;
  final Object? value;
  final ValueChanged<Object?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (field.type == DatabaseFieldType.checkbox) {
      final checked = value == true;
      return SizedBox(
        height: 48,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Checkbox(
            value: checked,
            onChanged: (next) => onChanged(next ?? false),
          ),
        ),
      );
    }

    return InkWell(
      onTap: () => _openEditor(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: _buildDisplay(theme),
          ),
        ),
      ),
    );
  }

  Widget _buildDisplay(ThemeData theme) {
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

  Future<void> _openEditor(BuildContext context) async {
    switch (field.type) {
      case DatabaseFieldType.date:
        final current = value is String ? DateTime.tryParse(value as String) : null;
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

      case DatabaseFieldType.text:
      case DatabaseFieldType.number:
      case DatabaseFieldType.url:
        await _showTextDialog(context);
        return;

      case DatabaseFieldType.checkbox:
        return;
    }
  }

  Future<void> _showTextDialog(BuildContext context) async {
    final controller = TextEditingController(text: value?.toString() ?? '');
    final keyboardType = switch (field.type) {
      DatabaseFieldType.number =>
        const TextInputType.numberWithOptions(decimal: true),
      DatabaseFieldType.url => TextInputType.url,
      _ => TextInputType.text,
    };

    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(field.name),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: keyboardType,
          decoration: InputDecoration(
            hintText: 'Isi ${field.name}...',
          ),
          onSubmitted: (val) => Navigator.of(context).pop(val),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();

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
                  trailing: opt.id == selectedId
                      ? const Icon(Icons.check)
                      : null,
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
}

class _OptionTag extends StatelessWidget {
  const _OptionTag({required this.option});

  final SelectOption option;

  @override
  Widget build(BuildContext context) {
    final baseColor = _parseHex(option.colorHex);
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

  Color _parseHex(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    if (cleaned.length == 6) {
      final parsed = int.tryParse('FF$cleaned', radix: 16);
      if (parsed != null) return Color(parsed);
    }
    return const Color(0xFF64748B);
  }
}
