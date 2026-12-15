import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';

/// Tampilan Calendar bulanan mobile-friendly berdasarkan kolom bertipe `Date`.
class DatabaseCalendarView extends ConsumerStatefulWidget {
  const DatabaseCalendarView({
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

  @override
  ConsumerState<DatabaseCalendarView> createState() =>
      _DatabaseCalendarViewState();
}

class _DatabaseCalendarViewState extends ConsumerState<DatabaseCalendarView> {
  static const _monthNames = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];
  static const _weekdayLabels = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

  late DateTime _focusedMonth;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month);
    _selectedDay = DateTime(now.year, now.month, now.day);
  }

  String _dateKey(DateTime date) {
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '${date.year}-$m-$d';
  }

  void _changeMonth(int delta) {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + delta);
    });
  }

  void _jumpToToday() {
    final now = DateTime.now();
    setState(() {
      _focusedMonth = DateTime(now.year, now.month);
      _selectedDay = DateTime(now.year, now.month, now.day);
    });
  }

  Future<void> _addDateField() async {
    await ref.read(databaseControllerProvider.notifier).addField(
          databaseId: widget.database.id,
          name: 'Tanggal',
          type: DatabaseFieldType.date,
        );
  }

  Future<void> _addRowOnSelectedDay(
    DatabaseFieldModel dateField,
    DatabaseFieldModel? primaryField,
  ) async {
    final dateStr = _dateKey(_selectedDay);
    final title = await showTextPromptDialog(
      context: context,
      title: 'Tambah Item ($dateStr)',
      labelText: 'Judul item',
      hintText: 'Contoh: Rilis versi beta',
      confirmLabel: 'Tambah',
    );
    if (title == null) return;

    final cleanTitle = title.trim().isEmpty ? 'Untitled' : title.trim();
    await ref.read(databaseControllerProvider.notifier).addRow(
      databaseId: widget.database.id,
      cells: {
        if (primaryField != null) primaryField.id: cleanTitle,
        dateField.id: dateStr,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final service = ref.watch(databaseServiceProvider);
    final dateField = service.findDateField(widget.fields);

    if (dateField == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.calendar_month_outlined,
                size: 48,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Belum ada kolom bertipe Date',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Calendar View menampilkan item berdasarkan kolom Tanggal.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              if (!widget.readOnly)
                FilledButton.icon(
                  onPressed: _addDateField,
                  icon: const Icon(Icons.add),
                  label: const Text('Tambah Kolom Tanggal'),
                ),
            ],
          ),
        ),
      );
    }

    final primaryField = service.findPrimaryTextField(widget.fields);
    final grouped = service.groupRowsByDate(
      dateField: dateField,
      rows: widget.rows,
    );
    final selectedKey = _dateKey(_selectedDay);
    final selectedRows = grouped[selectedKey] ?? const <DatabaseRowModel>[];

    final daysInMonth =
        DateUtils.getDaysInMonth(_focusedMonth.year, _focusedMonth.month);
    final firstWeekday =
        DateTime(_focusedMonth.year, _focusedMonth.month, 1).weekday; // 1=Mon
    final leadingEmpty = firstWeekday - 1;
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Bulan sebelumnya',
                onPressed: () => _changeMonth(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${_monthNames[_focusedMonth.month - 1]} ${_focusedMonth.year}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: _jumpToToday,
                child: const Text('Hari Ini'),
              ),
              IconButton(
                tooltip: 'Bulan berikutnya',
                onPressed: () => _changeMonth(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Row(
            children: _weekdayLabels
                .map(
                  (label) => Expanded(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: totalCells,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 48,
            ),
            itemBuilder: (context, index) {
              final dayNum = index - leadingEmpty + 1;
              if (dayNum < 1 || dayNum > daysInMonth) {
                return const SizedBox.shrink();
              }

              final cellDate =
                  DateTime(_focusedMonth.year, _focusedMonth.month, dayNum);
              final key = _dateKey(cellDate);
              final count = grouped[key]?.length ?? 0;
              final isSelected = key == selectedKey;

              return InkWell(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                onTap: () => setState(() => _selectedDay = cellDate),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? theme.colorScheme.primaryContainer
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: isSelected
                        ? Border.all(color: theme.colorScheme.primary)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNum',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      if (count > 0)
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$count',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onPrimary,
                              fontSize: 10,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.sm,
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Item pada $selectedKey (${selectedRows.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (!widget.readOnly)
                TextButton.icon(
                  onPressed: () => _addRowOnSelectedDay(dateField, primaryField),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Tambah'),
                ),
            ],
          ),
        ),
        if (selectedRows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Center(
              child: Text(
                'Tidak ada item pada tanggal ini.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          ...selectedRows.map((row) {
            final title = service.resolveRowTitle(
              fields: widget.fields,
              row: row,
            );
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Card(
                child: ListTile(
                  leading: const Icon(Icons.event_note_outlined),
                  title: Text(title),
                  trailing: widget.readOnly
                      ? null
                      : IconButton(
                          tooltip: 'Hapus baris',
                          onPressed: () {
                            ref
                                .read(databaseControllerProvider.notifier)
                                .deleteRow(row.id);
                          },
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
