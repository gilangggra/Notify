import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// State ID database yang sedang dibuka di WorkspaceHomeScreen.
class _SelectedDatabaseIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? databaseId) => state = databaseId;
}

final selectedDatabaseIdProvider =
    NotifierProvider<_SelectedDatabaseIdNotifier, String?>(
  _SelectedDatabaseIdNotifier.new,
);

/// State tipe view aktif (Table / Board) untuk layar database.
class _DatabaseViewTypeNotifier extends Notifier<DatabaseViewType> {
  @override
  DatabaseViewType build() => DatabaseViewType.table;

  void setView(DatabaseViewType viewType) => state = viewType;
}

final databaseViewTypeProvider =
    NotifierProvider<_DatabaseViewTypeNotifier, DatabaseViewType>(
  _DatabaseViewTypeNotifier.new,
);

/// State filter aktif pada tampilan database.
class _DatabaseFilterNotifier extends Notifier<DatabaseFilter?> {
  @override
  DatabaseFilter? build() => null;

  void setFilter(DatabaseFilter? filter) => state = filter;
  void clear() => state = null;
}

final databaseFilterProvider =
    NotifierProvider<_DatabaseFilterNotifier, DatabaseFilter?>(
  _DatabaseFilterNotifier.new,
);

/// State sort aktif pada tampilan database.
class _DatabaseSortNotifier extends Notifier<DatabaseSort?> {
  @override
  DatabaseSort? build() => null;

  void setSort(DatabaseSort? sort) => state = sort;
  void clear() => state = null;
}

final databaseSortProvider =
    NotifierProvider<_DatabaseSortNotifier, DatabaseSort?>(
  _DatabaseSortNotifier.new,
);

/// Database yang sedang aktif berdasarkan [selectedDatabaseIdProvider].
final selectedDatabaseProvider = Provider<DatabaseModel?>((ref) {
  final selectedId = ref.watch(selectedDatabaseIdProvider);
  if (selectedId == null) return null;

  final databases = ref.watch(workspaceDatabasesProvider).value;
  if (databases == null) return null;

  for (final db in databases) {
    if (db.id == selectedId) return db;
  }
  return null;
});

/// Controller Riverpod untuk aksi CRUD database, kolom, dan baris.
class DatabaseController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<DatabaseModel?> createDatabase({String title = 'Untitled Database'}) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final workspace = await ref.read(activeWorkspaceProvider.future);
      return ref.read(databaseServiceProvider).createDatabase(
            workspaceId: workspace.id,
            title: title,
          );
    });
    if (!ref.mounted) return null;
    state = result.whenData((_) {});
    final created = result.value;
    if (created != null) {
      ref.read(selectedDatabaseIdProvider.notifier).select(created.id);
    }
    return created;
  }

  Future<void> addField({
    required String databaseId,
    required String name,
    required DatabaseFieldType type,
    List<SelectOption> options = const [],
  }) async {
    await _runAction(
      () => ref.read(databaseServiceProvider).addField(
            databaseId: databaseId,
            name: name,
            type: type,
            options: options,
          ),
    );
  }

  Future<void> deleteField(String fieldId) async {
    await _runAction(
      () => ref.read(databaseServiceProvider).deleteField(fieldId),
    );
  }

  Future<void> addRow({
    required String databaseId,
    Map<String, Object?> cells = const {},
  }) async {
    await _runAction(
      () => ref.read(databaseServiceProvider).addRow(
            databaseId: databaseId,
            cells: cells,
          ),
    );
  }

  Future<void> setCellValue({
    required DatabaseRowModel row,
    required String fieldId,
    required Object? value,
  }) async {
    await _runAction(
      () => ref.read(databaseServiceProvider).setCellValue(
            row: row,
            fieldId: fieldId,
            value: value,
          ),
    );
  }

  Future<void> deleteRow(String rowId) async {
    await _runAction(
      () => ref.read(databaseServiceProvider).deleteRow(rowId),
    );
  }

  Future<void> deleteDatabase(String databaseId) async {
    await _runAction(
      () => ref.read(databaseServiceProvider).deleteDatabase(databaseId),
    );
    if (ref.mounted && ref.read(selectedDatabaseIdProvider) == databaseId) {
      ref.read(selectedDatabaseIdProvider.notifier).select(null);
    }
  }

  Future<void> renameDatabase({
    required String databaseId,
    required String title,
  }) async {
    await _runAction(
      () => ref.read(databaseServiceProvider).renameDatabase(
            databaseId: databaseId,
            title: title,
          ),
    );
  }

  Future<void> _runAction(Future<Object?> Function() action) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(action);
    if (!ref.mounted) return;
    state = result.whenData((_) {});
  }
}

final databaseControllerProvider =
    AsyncNotifierProvider<DatabaseController, void>(
  DatabaseController.new,
);
