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

    test('groups rows by select field options and resolves row titles',
        () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final database = await databaseService.createDatabase(
        workspaceId: ws.id,
        title: 'Kanban Test',
      );
      final fields = await databaseRepo.watchFields(database.id).first;
      final nameField = databaseService.findPrimaryTextField(fields)!;
      final statusField = databaseService.findBoardGroupField(fields)!;

      await databaseService.addRow(
        databaseId: database.id,
        cells: {nameField.id: 'Task A', statusField.id: 'todo'},
      );
      await databaseService.addRow(
        databaseId: database.id,
        cells: {nameField.id: 'Task B', statusField.id: 'done'},
      );
      await databaseService.addRow(
        databaseId: database.id,
        cells: const {},
      );

      final rows = await databaseRepo.watchRows(database.id).first;
      final groups = databaseService.groupRowsBySelect(
        groupField: statusField,
        rows: rows,
      );

      expect(groups.length, 4); // Tanpa Status + To Do + In Progress + Done
      expect(groups[0].option, isNull);
      expect(
        databaseService.resolveRowTitle(
          fields: fields,
          row: groups[0].rows.first,
        ),
        'Untitled',
      );
      expect(groups[1].option?.name, 'To Do');
      expect(groups[1].rows.length, 1);
      expect(
        databaseService.resolveRowTitle(
          fields: fields,
          row: groups[1].rows.first,
        ),
        'Task A',
      );
      expect(groups[2].option?.name, 'In Progress');
      expect(groups[2].rows, isEmpty);
      expect(groups[3].option?.name, 'Done');
      expect(groups[3].rows.length, 1);
    });

    test('filters, sorts, and groups rows by date', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final database = await databaseService.createDatabase(
        workspaceId: ws.id,
        title: 'Release',
      );
      final dateField = await databaseService.addField(
        databaseId: database.id,
        name: 'Tanggal',
        type: DatabaseFieldType.date,
      );
      final fields = await databaseRepo.watchFields(database.id).first;
      final nameField = databaseService.findPrimaryTextField(fields)!;
      final statusField = databaseService.findBoardGroupField(fields)!;

      await databaseService.addRow(
        databaseId: database.id,
        cells: {
          nameField.id: 'Beta',
          statusField.id: 'todo',
          dateField.id: '2026-12-14',
        },
      );
      await databaseService.addRow(
        databaseId: database.id,
        cells: {
          nameField.id: 'Alpha',
          statusField.id: 'done',
          dateField.id: '2026-12-14',
        },
      );

      final rows = await databaseRepo.watchRows(database.id).first;

      final sorted = databaseService.applyFilterAndSort(
        fields: fields,
        rows: rows,
        sort: DatabaseSort(fieldId: nameField.id, ascending: true),
      );
      expect(
        sorted.map((r) => r.cells[nameField.id]),
        ['Alpha', 'Beta'],
      );

      final filtered = databaseService.applyFilterAndSort(
        fields: fields,
        rows: rows,
        filter: DatabaseFilter(fieldId: statusField.id, value: 'done'),
      );
      expect(filtered.length, 1);
      expect(filtered.first.cells[nameField.id], 'Alpha');

      final byDate = databaseService.groupRowsByDate(
        dateField: dateField,
        rows: rows,
      );
      expect(byDate['2026-12-14']?.length, 2);
    });

    test('renames database and supports relation & formula metadata', () async {
      final ws = await workspaceRepo.ensureDefaultWorkspace('user-1');
      final targetDb = await databaseService.createDatabase(
        workspaceId: ws.id,
        title: 'Proyek',
      );
      final mainDb = await databaseService.createDatabase(
        workspaceId: ws.id,
        title: 'Tugas',
      );

      await databaseService.renameDatabase(
        databaseId: mainDb.id,
        title: 'Daftar Tugas',
      );
      final dbs = await databaseRepo.watchDatabases(ws.id).first;
      expect(
        dbs.firstWhere((d) => d.id == mainDb.id).title,
        'Daftar Tugas',
      );

      final relField = await databaseService.addField(
        databaseId: mainDb.id,
        name: 'Proyek Terkait',
        type: DatabaseFieldType.relation,
        options: [
          SelectOption(
            id: '__target__',
            name: targetDb.id,
            colorHex: '#3B5BDB',
          ),
        ],
      );
      expect(relField.relationTargetDatabaseId, targetDb.id);

      final numField = await databaseService.addField(
        databaseId: mainDb.id,
        name: 'Jam',
        type: DatabaseFieldType.number,
      );
      final formulaField = await databaseService.addField(
        databaseId: mainDb.id,
        name: 'Biaya',
        type: DatabaseFieldType.formula,
        options: const [
          SelectOption(
            id: '__formula__',
            name: '{Jam} * 100',
            colorHex: '#64748B',
          ),
        ],
      );

      final fields = await databaseRepo.watchFields(mainDb.id).first;
      final row = await databaseService.addRow(
        databaseId: mainDb.id,
        cells: {numField.id: 4},
      );
      expect(
        databaseService.evaluateFormula(
          field: formulaField,
          allFields: fields,
          row: row,
        ),
        400,
      );
    });
  });
}
