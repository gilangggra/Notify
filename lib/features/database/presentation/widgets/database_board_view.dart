import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';

/// Tampilan Kanban Board mobile-friendly dengan drag-and-drop & menu pindah status.
class DatabaseBoardView extends ConsumerWidget {
  const DatabaseBoardView({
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

  static const double _columnWidth = 280;

  Future<void> _showAddStatusField(WidgetRef ref) async {
    await ref.read(databaseControllerProvider.notifier).addField(
      databaseId: database.id,
      name: 'Status',
      type: DatabaseFieldType.select,
      options: const [
        SelectOption(id: 'todo', name: 'To Do', colorHex: '#64748B'),
        SelectOption(
          id: 'in_progress',
          name: 'In Progress',
          colorHex: '#3B82F6',
        ),
        SelectOption(id: 'done', name: 'Done', colorHex: '#22C55E'),
      ],
    );
  }

  Future<void> _showAddCardDialog(
    BuildContext context,
    WidgetRef ref, {
    required DatabaseFieldModel groupField,
    required DatabaseFieldModel? primaryField,
    required SelectOption? option,
  }) async {
    final title = await showTextPromptDialog(
      context: context,
      title: 'Tambah Kartu (${option?.name ?? 'Tanpa Status'})',
      labelText: 'Judul kartu',
      hintText: 'Contoh: Desain halaman login',
      confirmLabel: 'Tambah',
    );

    if (title == null) return;
    final cleanTitle = title.trim().isEmpty ? 'Untitled' : title.trim();
    final cells = <String, Object?>{
      if (primaryField != null) primaryField.id: cleanTitle,
      if (option != null) groupField.id: option.id,
    };

    await ref.read(databaseControllerProvider.notifier).addRow(
          databaseId: database.id,
          cells: cells,
        );
  }

  Future<void> _showEditTitleDialog(
    BuildContext context,
    WidgetRef ref, {
    required DatabaseFieldModel primaryField,
    required DatabaseRowModel row,
    required String currentTitle,
  }) async {
    final updated = await showTextPromptDialog(
      context: context,
      title: 'Ubah Judul Kartu',
      labelText: primaryField.name,
      initialValue: currentTitle == 'Untitled' ? '' : currentTitle,
    );

    if (updated == null) return;
    final clean = updated.trim();
    await ref.read(databaseControllerProvider.notifier).setCellValue(
          row: row,
          fieldId: primaryField.id,
          value: clean.isEmpty ? null : clean,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final service = ref.watch(databaseServiceProvider);
    final groupField = service.findBoardGroupField(fields);

    if (groupField == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.view_kanban_outlined,
                size: 48,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Belum ada kolom bertipe Select',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Kanban Board mengelompokkan kartu berdasarkan kolom Select '
                '(seperti Status).',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              if (!readOnly)
                FilledButton.icon(
                  onPressed: () => _showAddStatusField(ref),
                  icon: const Icon(Icons.add),
                  label: const Text('Tambah Kolom Status'),
                ),
            ],
          ),
        ),
      );
    }

    final primaryField = service.findPrimaryTextField(fields);
    final groups = service.groupRowsBySelect(
      groupField: groupField,
      rows: rows,
    );

    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: groups.length,
      separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
      itemBuilder: (context, index) {
        final group = groups[index];
        return _BoardColumn(
          width: _columnWidth,
          group: group,
          groupField: groupField,
          primaryField: primaryField,
          allFields: fields,
          readOnly: readOnly,
          onAddCard: () => _showAddCardDialog(
            context,
            ref,
            groupField: groupField,
            primaryField: primaryField,
            option: group.option,
          ),
          onMoveRow: (row, targetOptionId) {
            ref.read(databaseControllerProvider.notifier).setCellValue(
                  row: row,
                  fieldId: groupField.id,
                  value: targetOptionId,
                );
          },
          onEditRowTitle: (row, currentTitle) {
            if (primaryField == null) return;
            _showEditTitleDialog(
              context,
              ref,
              primaryField: primaryField,
              row: row,
              currentTitle: currentTitle,
            );
          },
          onDeleteRow: (row) {
            ref.read(databaseControllerProvider.notifier).deleteRow(row.id);
          },
        );
      },
    );
  }
}

class _BoardColumn extends ConsumerWidget {
  const _BoardColumn({
    required this.width,
    required this.group,
    required this.groupField,
    required this.primaryField,
    required this.allFields,
    required this.readOnly,
    required this.onAddCard,
    required this.onMoveRow,
    required this.onEditRowTitle,
    required this.onDeleteRow,
  });

  final double width;
  final BoardGroup group;
  final DatabaseFieldModel groupField;
  final DatabaseFieldModel? primaryField;
  final List<DatabaseFieldModel> allFields;
  final bool readOnly;
  final VoidCallback onAddCard;
  final void Function(DatabaseRowModel row, String? targetOptionId) onMoveRow;
  final void Function(DatabaseRowModel row, String currentTitle) onEditRowTitle;
  final ValueChanged<DatabaseRowModel> onDeleteRow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final service = ref.watch(databaseServiceProvider);
    final option = group.option;
    final accentColor = option != null
        ? Color(parseHexColorValue(option.colorHex))
        : theme.colorScheme.outline;

    return DragTarget<DatabaseRowModel>(
      onWillAcceptWithDetails: (details) =>
          !readOnly && details.data.cells[groupField.id] != option?.id,
      onAcceptWithDetails: (details) => onMoveRow(details.data, option?.id),
      builder: (context, candidateData, _) {
        final isHighlighted = candidateData.isNotEmpty;
        return Container(
          width: width,
          decoration: BoxDecoration(
            color: isHighlighted
                ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: isHighlighted
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.xs,
                  AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: accentColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        option?.name ?? 'Tanpa Status',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${group.rows.length}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (!readOnly)
                      IconButton(
                        tooltip:
                            'Tambah kartu ke ${option?.name ?? 'Tanpa Status'}',
                        onPressed: onAddCard,
                        icon: const Icon(Icons.add, size: 18),
                      )
                    else
                      const SizedBox(width: 8),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: group.rows.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Text(
                            'Belum ada kartu',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        itemCount: group.rows.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final row = group.rows[index];
                          final title = service.resolveRowTitle(
                            fields: allFields,
                            row: row,
                          );
                          return _BoardCard(
                            width: width - 16,
                            row: row,
                            title: title,
                            groupField: groupField,
                            primaryField: primaryField,
                            readOnly: readOnly,
                            otherFields: allFields
                                .where(
                                  (f) =>
                                      f.id != groupField.id &&
                                      f.id != primaryField?.id,
                                )
                                .toList(),
                            onTapTitle: () => onEditRowTitle(row, title),
                            onMoveToOption: (optId) => onMoveRow(row, optId),
                            onDelete: () => onDeleteRow(row),
                          );
                        },
                      ),
              ),
              if (!readOnly) ...[
                const Divider(height: 1),
                TextButton.icon(
                  onPressed: onAddCard,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Tambah Kartu'),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({
    required this.width,
    required this.row,
    required this.title,
    required this.groupField,
    required this.primaryField,
    required this.readOnly,
    required this.otherFields,
    required this.onTapTitle,
    required this.onMoveToOption,
    required this.onDelete,
  });

  final double width;
  final DatabaseRowModel row;
  final String title;
  final DatabaseFieldModel groupField;
  final DatabaseFieldModel? primaryField;
  final bool readOnly;
  final List<DatabaseFieldModel> otherFields;
  final VoidCallback onTapTitle;
  final ValueChanged<String?> onMoveToOption;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardContent = Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: (!readOnly && primaryField != null) ? onTapTitle : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (!readOnly)
                    PopupMenuButton<String>(
                    tooltip: 'Opsi kartu',
                    onSelected: (value) {
                      if (value == '__delete__') {
                        onDelete();
                      } else if (value == '__clear__') {
                        onMoveToOption(null);
                      } else if (value.startsWith('move:')) {
                        onMoveToOption(value.substring(5));
                      }
                    },
                    itemBuilder: (_) => [
                      ...groupField.options.map(
                        (opt) => PopupMenuItem(
                          value: 'move:${opt.id}',
                          child: Text('Pindah ke ${opt.name}'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: '__clear__',
                        child: Text('Pindah ke Tanpa Status'),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: '__delete__',
                        child: Text('Hapus kartu'),
                      ),
                    ],
                  ),
                ],
              ),
              ..._buildSummaryChips(theme),
            ],
          ),
        ),
      ),
    );

    return LongPressDraggable<DatabaseRowModel>(
      data: row,
      maxSimultaneousDrags: readOnly ? 0 : 1,
      feedback: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: SizedBox(width: width, child: cardContent),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: cardContent),
      child: cardContent,
    );
  }

  List<Widget> _buildSummaryChips(ThemeData theme) {
    final items = <Widget>[];
    for (final field in otherFields) {
      final raw = row.cells[field.id];
      if (raw == null || (raw is String && raw.trim().isEmpty)) continue;

      final label = switch (field.type) {
        DatabaseFieldType.checkbox =>
          '${field.name}: ${raw == true ? 'Ya' : 'Tidak'}',
        DatabaseFieldType.date =>
          '${field.name}: ${raw.toString().substring(0, raw.toString().length.clamp(0, 10))}',
        _ => '${field.name}: $raw',
      };

      items.add(
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
      if (items.length >= 2) break;
    }
    return items;
  }
}
