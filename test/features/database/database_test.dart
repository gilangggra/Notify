import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';

void main() {
  group('DatabaseService & Repository', () {
    late AppDatabase db;
    late WorkspaceRepository workspaceRepo;
    late DatabaseRepository databaseRepo;
    late DatabaseService databaseService;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      final sync = SyncService(db: db);
      workspaceRepo = WorkspaceRepository(db: db, sync: sync);
      databaseRepo = DatabaseRepository(db: db, sync: sync);
      databaseService = DatabaseService(databaseRepo);
    });

    tearDown(() async {
      await db.close();
    });

    test('creates database with default Nama and Status fields', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final created = await databaseService.createDatabase(
        workspaceId: ws.id,
        title: 'Task Tracker',
      );

      final databases = await databaseRepo.watchDatabases(ws.id).first;
      final fields = await databaseRepo.watchFields(created.id).first;

      expect(databases.length, 1);
      expect(databases.first.title, 'Task Tracker');
      expect(fields.length, 2);
      expect(fields[0].name, 'Nama');
      expect(fields[0].type, DatabaseFieldType.text);
      expect(fields[1].name, 'Status');
      expect(fields[1].type, DatabaseFieldType.select);
      expect(fields[1].options.map((o) => o.name), ['To Do', 'In Progress', 'Done']);
    });

    test('adds custom field, creates row, updates cell, and deletes row',
        () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final database = await databaseService.createDatabase(
        workspaceId: ws.id,
        title: 'Sprint',
      );

      final priorityField = await databaseService.addField(
        databaseId: database.id,
        name: 'Prioritas',
        type: DatabaseFieldType.number,
      );

      final row = await databaseService.addRow(databaseId: database.id);
      await databaseService.setCellValue(
        row: row,
        fieldId: priorityField.id,
        value: 1,
      );

      var rows = await databaseRepo.watchRows(database.id).first;
      expect(rows.length, 1);
      expect(rows.first.cells[priorityField.id], 1);

      await databaseService.deleteRow(row.id);
      rows = await databaseRepo.watchRows(database.id).first;
      expect(rows, isEmpty);
    });
  });
}
