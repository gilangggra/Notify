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
}

final databaseServiceProvider = Provider<DatabaseService>((ref) {
  return DatabaseService(ref.watch(databaseRepositoryProvider));
});
