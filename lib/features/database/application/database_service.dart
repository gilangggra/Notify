import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  }) {
    return _repository.createDatabase(
      workspaceId: workspaceId,
      pageId: pageId,
      title: title,
      icon: icon,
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
}

final databaseServiceProvider = Provider<DatabaseService>((ref) {
  return DatabaseService(ref.watch(databaseRepositoryProvider));
});
