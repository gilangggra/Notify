import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

/// Repositori local-first (Drift) untuk database dinamis, kolom, dan baris.
class DatabaseRepository {
  DatabaseRepository({
    required this._db,
    required this._sync,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final SyncService _sync;
  final Uuid _uuid;

  Stream<List<DatabaseModel>> watchDatabases(String workspaceId) {
    final query = _db.select(_db.databases)
      ..where((t) => t.workspaceId.equals(workspaceId))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);

    return query.watch().map((rows) => rows.map(_mapDatabase).toList());
  }

  Stream<List<DatabaseFieldModel>> watchFields(String databaseId) {
    final query = _db.select(_db.databaseFields)
      ..where((t) => t.databaseId.equals(databaseId))
      ..orderBy([
        (t) => OrderingTerm.asc(t.position),
        (t) => OrderingTerm.asc(t.createdAt),
      ]);

    return query.watch().map((rows) => rows.map(_mapField).toList());
  }

  Stream<List<DatabaseRowModel>> watchRows(String databaseId) {
    final query = _db.select(_db.databaseRows)
      ..where((t) => t.databaseId.equals(databaseId))
      ..orderBy([
        (t) => OrderingTerm.asc(t.position),
        (t) => OrderingTerm.asc(t.createdAt),
      ]);

    return query.watch().map((rows) => rows.map(_mapRow).toList());
  }

  /// Membuat database baru beserta kolom bawaan (`Nama` & `Status`) agar siap
  /// dipakai langsung untuk Table View maupun Kanban Board.
  Future<DatabaseModel> createDatabase({
    required String workspaceId,
    String? pageId,
    String title = 'Untitled Database',
    String? icon,
    bool createDefaultFields = true,
  }) async {
    final now = DateTime.now().toUtc();
    final dbId = _uuid.v4();
    final cleanTitle =
        title.trim().isEmpty ? 'Untitled Database' : title.trim();

    final titleFieldId = _uuid.v4();
    final statusFieldId = _uuid.v4();
    final statusOptions = const [
      SelectOption(id: 'todo', name: 'To Do', colorHex: '#64748B'),
      SelectOption(id: 'in_progress', name: 'In Progress', colorHex: '#3B82F6'),
      SelectOption(id: 'done', name: 'Done', colorHex: '#22C55E'),
    ];

    await _db.transaction(() async {
      await _db.into(_db.databases).insert(
            DatabasesCompanion.insert(
              id: dbId,
              workspaceId: workspaceId,
              pageId: Value(pageId),
              title: Value(cleanTitle),
              icon: Value(icon),
              createdAt: now,
              updatedAt: now,
            ),
          );

      if (createDefaultFields) {
        await _db.into(_db.databaseFields).insert(
              DatabaseFieldsCompanion.insert(
                id: titleFieldId,
                databaseId: dbId,
                name: 'Nama',
                fieldType: DatabaseFieldType.text.value,
                position: const Value(0),
                createdAt: now,
                updatedAt: now,
              ),
            );

        await _db.into(_db.databaseFields).insert(
              DatabaseFieldsCompanion.insert(
                id: statusFieldId,
                databaseId: dbId,
                name: 'Status',
                fieldType: DatabaseFieldType.select.value,
                optionsJson: Value(
                  jsonEncode(statusOptions.map((o) => o.toJson()).toList()),
                ),
                position: const Value(1),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
    });

    _pushInBackground();
    return DatabaseModel(
      id: dbId,
      workspaceId: workspaceId,
      pageId: pageId,
      title: cleanTitle,
      icon: icon,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> renameDatabase({
    required String databaseId,
    required String title,
  }) async {
    final cleanTitle =
        title.trim().isEmpty ? 'Untitled Database' : title.trim();
    await (_db.update(_db.databases)..where((t) => t.id.equals(databaseId)))
        .write(
      DatabasesCompanion(
        title: Value(cleanTitle),
        updatedAt: Value(DateTime.now().toUtc()),
        isSynced: const Value(false),
      ),
    );
    _pushInBackground();
  }

  Future<DatabaseFieldModel> addField({
    required String databaseId,
    required String name,
    required DatabaseFieldType type,
    List<SelectOption> options = const [],
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final existingCount = await (_db.select(_db.databaseFields)
          ..where((t) => t.databaseId.equals(databaseId)))
        .get()
        .then((rows) => rows.length);

    final cleanName = name.trim().isEmpty ? 'Kolom' : name.trim();
    final optionsJson = jsonEncode(options.map((o) => o.toJson()).toList());

    await _db.into(_db.databaseFields).insert(
          DatabaseFieldsCompanion.insert(
            id: id,
            databaseId: databaseId,
            name: cleanName,
            fieldType: type.value,
            optionsJson: Value(optionsJson),
            position: Value(existingCount),
            createdAt: now,
            updatedAt: now,
          ),
        );

    _pushInBackground();
    return DatabaseFieldModel(
      id: id,
      databaseId: databaseId,
      name: cleanName,
      type: type,
      options: options,
      position: existingCount,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> updateField({
    required String fieldId,
    String? name,
    DatabaseFieldType? type,
    List<SelectOption>? options,
  }) async {
    await (_db.update(_db.databaseFields)..where((t) => t.id.equals(fieldId)))
        .write(
      DatabaseFieldsCompanion(
        name: name != null ? Value(name.trim()) : const Value.absent(),
        fieldType: type != null ? Value(type.value) : const Value.absent(),
        optionsJson: options != null
            ? Value(jsonEncode(options.map((o) => o.toJson()).toList()))
            : const Value.absent(),
        updatedAt: Value(DateTime.now().toUtc()),
        isSynced: const Value(false),
      ),
    );
    _pushInBackground();
  }

  Future<void> deleteField(String fieldId) async {
    await _sync.deleteDatabaseFieldRemote(fieldId);
    await (_db.delete(_db.databaseFields)..where((t) => t.id.equals(fieldId)))
        .go();
    _pushInBackground();
  }

  Future<DatabaseRowModel> addRow({
    required String databaseId,
    Map<String, Object?> cells = const {},
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final existingCount = await (_db.select(_db.databaseRows)
          ..where((t) => t.databaseId.equals(databaseId)))
        .get()
        .then((rows) => rows.length);

    await _db.into(_db.databaseRows).insert(
          DatabaseRowsCompanion.insert(
            id: id,
            databaseId: databaseId,
            cellsJson: Value(jsonEncode(cells)),
            position: Value(existingCount),
            createdAt: now,
            updatedAt: now,
          ),
        );

    _pushInBackground();
    return DatabaseRowModel(
      id: id,
      databaseId: databaseId,
      cells: cells,
      position: existingCount,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> updateRowCells({
    required String rowId,
    required Map<String, Object?> cells,
  }) async {
    await (_db.update(_db.databaseRows)..where((t) => t.id.equals(rowId)))
        .write(
      DatabaseRowsCompanion(
        cellsJson: Value(jsonEncode(cells)),
        updatedAt: Value(DateTime.now().toUtc()),
        isSynced: const Value(false),
      ),
    );
    _pushInBackground();
  }

  Future<void> deleteRow(String rowId) async {
    await _sync.deleteDatabaseRowRemote(rowId);
    await (_db.delete(_db.databaseRows)..where((t) => t.id.equals(rowId))).go();
    _pushInBackground();
  }

  Future<void> deleteDatabase(String databaseId) async {
    await _sync.deleteDatabaseRemote(databaseId);
    await _db.transaction(() async {
      await (_db.delete(_db.databaseRows)
            ..where((t) => t.databaseId.equals(databaseId)))
          .go();
      await (_db.delete(_db.databaseFields)
            ..where((t) => t.databaseId.equals(databaseId)))
          .go();
      await (_db.delete(_db.databases)..where((t) => t.id.equals(databaseId)))
          .go();
    });
    _pushInBackground();
  }

  void _pushInBackground() {
    unawaited(_sync.pushPending().catchError((Object _) => false));
  }

  DatabaseModel _mapDatabase(Database row) {
    return DatabaseModel(
      id: row.id,
      workspaceId: row.workspaceId,
      pageId: row.pageId,
      title: row.title,
      icon: row.icon,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      isSynced: row.isSynced,
    );
  }

  DatabaseFieldModel _mapField(DatabaseField row) {
    final decoded = jsonDecode(row.optionsJson);
    final options = decoded is List
        ? decoded
            .whereType<Map<String, dynamic>>()
            .map(SelectOption.fromJson)
            .toList()
        : const <SelectOption>[];

    return DatabaseFieldModel(
      id: row.id,
      databaseId: row.databaseId,
      name: row.name,
      type: DatabaseFieldType.fromValue(row.fieldType),
      options: options,
      position: row.position,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      isSynced: row.isSynced,
    );
  }

  DatabaseRowModel _mapRow(DatabaseRow row) {
    final decoded = jsonDecode(row.cellsJson);
    final cells = decoded is Map<String, dynamic>
        ? Map<String, Object?>.from(decoded)
        : <String, Object?>{};

    return DatabaseRowModel(
      id: row.id,
      databaseId: row.databaseId,
      cells: cells,
      position: row.position,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      isSynced: row.isSynced,
    );
  }
}

final databaseRepositoryProvider = Provider<DatabaseRepository>((ref) {
  return DatabaseRepository(
    db: ref.watch(appDatabaseProvider),
    sync: ref.watch(syncServiceProvider),
  );
});

final workspaceDatabasesProvider = StreamProvider<List<DatabaseModel>>((ref) {
  final workspaceAsync = ref.watch(activeWorkspaceProvider);
  return workspaceAsync.when(
    data: (workspace) =>
        ref.watch(databaseRepositoryProvider).watchDatabases(workspace.id),
    loading: () => const Stream.empty(),
    error: (_, _) => const Stream.empty(),
  );
});

final databaseFieldsProvider =
    StreamProvider.family<List<DatabaseFieldModel>, String>((ref, databaseId) {
  return ref.watch(databaseRepositoryProvider).watchFields(databaseId);
});

final databaseRowsProvider =
    StreamProvider.family<List<DatabaseRowModel>, String>((ref, databaseId) {
  return ref.watch(databaseRepositoryProvider).watchRows(databaseId);
});
