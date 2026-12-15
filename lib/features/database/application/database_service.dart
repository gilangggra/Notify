import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/database/application/formula_evaluator.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';

/// Service / UseCase untuk operasi database dinamis dan manipulasi sel.
class DatabaseService {
  const DatabaseService(this._repository);

  final DatabaseRepository _repository;

  Future<DatabaseModel> createDatabase({
    required String workspaceId,
    String? pageId,
    String title = 'Untitled Database',
    String? icon,
    bool createDefaultFields = true,
  }) {
    return _repository.createDatabase(
      workspaceId: workspaceId,
      pageId: pageId,
      title: title,
      icon: icon,
      createDefaultFields: createDefaultFields,
    );
  }

  Future<DatabaseFieldModel> addField({
    required String databaseId,
    required String name,
    required DatabaseFieldType type,
    List<SelectOption> options = const [],
  }) {
    return _repository.addField(
      databaseId: databaseId,
      name: name,
      type: type,
      options: options,
    );
  }

  Future<void> deleteField(String fieldId) {
    return _repository.deleteField(fieldId);
  }

  Future<DatabaseRowModel> addRow({
    required String databaseId,
    Map<String, Object?> cells = const {},
  }) {
    return _repository.addRow(databaseId: databaseId, cells: cells);
  }

  Future<void> setCellValue({
    required DatabaseRowModel row,
    required String fieldId,
    required Object? value,
  }) {
    final updated = Map<String, Object?>.from(row.cells);
    if (value == null) {
      updated.remove(fieldId);
    } else {
      updated[fieldId] = value;
    }
    return _repository.updateRowCells(rowId: row.id, cells: updated);
  }

  Future<void> deleteRow(String rowId) {
    return _repository.deleteRow(rowId);
  }

  Future<void> deleteDatabase(String databaseId) {
    return _repository.deleteDatabase(databaseId);
  }

  Future<void> renameDatabase({
    required String databaseId,
    required String title,
  }) {
    return _repository.renameDatabase(databaseId: databaseId, title: title);
  }

  /// Menghitung nilai sel untuk kolom bertipe [DatabaseFieldType.formula].
  Object? evaluateFormula({
    required DatabaseFieldModel field,
    required List<DatabaseFieldModel> allFields,
    required DatabaseRowModel row,
  }) {
    return FormulaEvaluator.evaluate(
      expression: field.formulaExpression,
      fields: allFields,
      row: row,
    );
  }

  /// Mencari kolom [DatabaseFieldType.select] pertama untuk pengelompokan Kanban Board.
  DatabaseFieldModel? findBoardGroupField(List<DatabaseFieldModel> fields) {
    for (final field in fields) {
      if (field.type == DatabaseFieldType.select) return field;
    }
    return null;
  }

  /// Mencari kolom teks utama sebagai judul kartu di Kanban Board.
  DatabaseFieldModel? findPrimaryTextField(List<DatabaseFieldModel> fields) {
    for (final field in fields) {
      if (field.type == DatabaseFieldType.text) return field;
    }
    return null;
  }

  /// Mengambil judul tampilan sebuah baris dari kolom teks utama.
  String resolveRowTitle({
    required List<DatabaseFieldModel> fields,
    required DatabaseRowModel row,
  }) {
    final primary = findPrimaryTextField(fields);
    if (primary == null) return 'Untitled';
    final raw = row.cells[primary.id]?.toString().trim() ?? '';
    return raw.isEmpty ? 'Untitled' : raw;
  }

  /// Mengelompokkan baris berdasarkan opsi pada [groupField].
  List<BoardGroup> groupRowsBySelect({
    required DatabaseFieldModel groupField,
    required List<DatabaseRowModel> rows,
  }) {
    final buckets = <String, List<DatabaseRowModel>>{
      for (final opt in groupField.options) opt.id: [],
    };
    final uncategorized = <DatabaseRowModel>[];

    for (final row in rows) {
      final selectedId = row.cells[groupField.id] as String?;
      final bucket = selectedId != null ? buckets[selectedId] : null;
      if (bucket != null) {
        bucket.add(row);
      } else {
        uncategorized.add(row);
      }
    }

    return [
      if (uncategorized.isNotEmpty)
        BoardGroup(option: null, rows: uncategorized),
      ...groupField.options.map(
        (opt) => BoardGroup(option: opt, rows: buckets[opt.id] ?? const []),
      ),
    ];
  }

  /// Mencari kolom [DatabaseFieldType.date] pertama untuk tampilan Calendar.
  DatabaseFieldModel? findDateField(List<DatabaseFieldModel> fields) {
    for (final field in fields) {
      if (field.type == DatabaseFieldType.date) return field;
    }
    return null;
  }

  /// Mengelompokkan baris berdasarkan tanggal (`YYYY-MM-DD`) pada [dateField].
  Map<String, List<DatabaseRowModel>> groupRowsByDate({
    required DatabaseFieldModel dateField,
    required List<DatabaseRowModel> rows,
  }) {
    final grouped = <String, List<DatabaseRowModel>>{};
    for (final row in rows) {
      final raw = row.cells[dateField.id];
      if (raw is! String || raw.trim().length < 10) continue;
      final key = raw.trim().substring(0, 10);
      if (DateTime.tryParse(key) == null) continue;
      grouped.putIfAbsent(key, () => []).add(row);
    }
    return grouped;
  }

  /// Menerapkan [filter] dan [sort] secara seragam untuk Table, Board, dan Calendar.
  List<DatabaseRowModel> applyFilterAndSort({
    required List<DatabaseFieldModel> fields,
    required List<DatabaseRowModel> rows,
    DatabaseFilter? filter,
    DatabaseSort? sort,
  }) {
    final fieldById = {for (final f in fields) f.id: f};
    var result = List<DatabaseRowModel>.from(rows);

    if (filter != null) {
      final field = fieldById[filter.fieldId];
      if (field != null) {
        result = result
            .where((row) => _matchesFilter(field, row.cells[field.id], filter.value))
            .toList();
      }
    }

    if (sort != null) {
      final field = fieldById[sort.fieldId];
      if (field != null) {
        result.sort((a, b) {
          final cmp = _compareCellValues(
            field.type,
            a.cells[field.id],
            b.cells[field.id],
          );
          return sort.ascending ? cmp : -cmp;
        });
      }
    }

    return result;
  }

  bool _matchesFilter(
    DatabaseFieldModel field,
    Object? cellValue,
    Object filterValue,
  ) {
    switch (field.type) {
      case DatabaseFieldType.checkbox:
        return (cellValue == true) == (filterValue == true);
      case DatabaseFieldType.select:
        return cellValue == filterValue;
      case DatabaseFieldType.multiSelect:
        return cellValue is List && cellValue.contains(filterValue);
      case DatabaseFieldType.text:
      case DatabaseFieldType.number:
      case DatabaseFieldType.url:
      case DatabaseFieldType.date:
      case DatabaseFieldType.relation:
      case DatabaseFieldType.formula:
        final query = filterValue.toString().trim().toLowerCase();
        if (query.isEmpty) return true;
        final text = (cellValue?.toString() ?? '').toLowerCase();
        return text.contains(query);
    }
  }

  int _compareCellValues(DatabaseFieldType type, Object? a, Object? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;

    switch (type) {
      case DatabaseFieldType.number:
        final numA = a is num ? a : num.tryParse(a.toString());
        final numB = b is num ? b : num.tryParse(b.toString());
        if (numA != null && numB != null) return numA.compareTo(numB);
        return a.toString().compareTo(b.toString());
      case DatabaseFieldType.checkbox:
        final boolA = a == true ? 1 : 0;
        final boolB = b == true ? 1 : 0;
        return boolA.compareTo(boolB);
      case DatabaseFieldType.text:
      case DatabaseFieldType.url:
      case DatabaseFieldType.date:
      case DatabaseFieldType.select:
      case DatabaseFieldType.multiSelect:
      case DatabaseFieldType.relation:
      case DatabaseFieldType.formula:
        return a.toString().toLowerCase().compareTo(b.toString().toLowerCase());
    }
  }
}

final databaseServiceProvider = Provider<DatabaseService>((ref) {
  return DatabaseService(ref.watch(databaseRepositoryProvider));
});
