import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/core/utils/portability_file_gateway.dart';
import 'package:notify/features/database/application/csv_portability_service.dart';
import 'package:notify/features/database/application/database_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/editor/application/markdown_portability_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

class _FakePortabilityFileGateway implements PortabilityFileGateway {
  PickedTextFile? nextPick;
  String? savedFileName;
  String? savedContent;

  @override
  Future<PickedTextFile?> pickTextFile() async => nextPick;

  @override
  Future<String?> saveTextFile({
    required String dialogTitle,
    required String fileName,
    required String content,
  }) async {
    savedFileName = fileName;
    savedContent = content;
    return '/tmp/$fileName';
  }
}

void main() {
  group('MarkdownPortabilityService', () {
    const service = MarkdownPortabilityService();

    test('parses markdown heading as title and round-trips to markdown', () {
      final imported = service.parseMarkdown(
        '# Rencana Sprint\n\nIni **catatan** penting.\n\n- Tugas satu\n- Tugas dua',
      );

      expect(imported.title, 'Rencana Sprint');
      expect(imported.contentJson, contains('catatan'));
      expect(imported.contentJson, contains('Tugas satu'));

      final exported = service.exportContentJson(imported.contentJson);
      expect(exported, contains('catatan'));
      expect(exported, contains('Tugas satu'));
    });

    test('rejects empty markdown', () {
      expect(
        () => service.parseMarkdown('   \n  '),
        throwsFormatException,
      );
    });
  });

  group('CsvPortabilityService', () {
    late AppDatabase db;
    late DatabaseRepository dbRepo;
    late DatabaseService dbService;
    late CsvPortabilityService csvService;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      dbRepo = DatabaseRepository(db: db, sync: SyncService(db: db));
      dbService = DatabaseService(dbRepo);
      csvService = CsvPortabilityService(dbService);
    });

    tearDown(() async {
      await db.close();
    });

    test('parses RFC 4180 CSV with quoted commas, quotes, and CRLF', () {
      final parsed = csvService.parseCsv(
        '\uFEFFNama,Lokasi,Catatan\r\n"Budi ""Boss""","Jakarta, Selatan","Baris 1\nBaris 2"\r\n',
      );

      expect(parsed.length, 2);
      expect(parsed[0], ['Nama', 'Lokasi', 'Catatan']);
      expect(parsed[1], ['Budi "Boss"', 'Jakarta, Selatan', 'Baris 1\nBaris 2']);
    });

    test('exports database rows including select, checkbox, and formula fields',
        () async {
      final createdDb = await dbService.createDatabase(
        workspaceId: 'ws-1',
        title: 'Belanja',
      );
      final qty = await dbService.addField(
        databaseId: createdDb.id,
        name: 'Qty',
        type: DatabaseFieldType.number,
      );
      final price = await dbService.addField(
        databaseId: createdDb.id,
        name: 'Harga',
        type: DatabaseFieldType.number,
      );
      final total = await dbService.addField(
        databaseId: createdDb.id,
        name: 'Total',
        type: DatabaseFieldType.formula,
        options: const [
          SelectOption(id: 'formula', name: '{Qty} * {Harga}', colorHex: '#64748B'),
        ],
      );
      final done = await dbService.addField(
        databaseId: createdDb.id,
        name: 'Lunas',
        type: DatabaseFieldType.checkbox,
      );

      final fields = await dbRepo.watchFields(createdDb.id).first;
      final nameField = fields.firstWhere((f) => f.name == 'Nama');
      final statusField = fields.firstWhere((f) => f.name == 'Status');

      await dbService.addRow(
        databaseId: createdDb.id,
        cells: {
          nameField.id: 'Buku, Pulpen',
          statusField.id: 'done',
          qty.id: 2,
          price.id: 15000,
          done.id: true,
        },
      );
      final rows = await dbRepo.watchRows(createdDb.id).first;
      expect(total.formulaExpression, '{Qty} * {Harga}');

      final csv = csvService.exportToCsv(fields: fields, rows: rows);
      expect(
        csv,
        'Nama,Status,Qty,Harga,Total,Lunas\n"Buku, Pulpen",Done,2,15000,30000,true',
      );
    });

    test('imports CSV as new database with inferred column types and into existing db',
        () async {
      final wsRepo = WorkspaceRepository(db: db, sync: SyncService(db: db));
      final ws = await wsRepo.ensureDefaultWorkspace('user-1');

      final importedDb = await csvService.importAsNewDatabase(
        workspaceId: ws.id,
        title: 'Inventaris',
        rawCsv: 'Item,Stok,Aktif\nLaptop,5,true\nMouse,12,false',
      );

      final fields = await dbRepo.watchFields(importedDb.id).first;
      expect(fields.map((f) => f.name), ['Item', 'Stok', 'Aktif']);
      expect(fields.map((f) => f.type), [
        DatabaseFieldType.text,
        DatabaseFieldType.number,
        DatabaseFieldType.checkbox,
      ]);

      final rows = await dbRepo.watchRows(importedDb.id).first;
      expect(rows.length, 2);
      expect(rows.first.cells[fields[0].id], 'Laptop');
      expect(rows.first.cells[fields[1].id], 5);
      expect(rows.first.cells[fields[2].id], true);

      // Import baris tambahan + kolom baru ke database yang sama
      final addedCount = await csvService.importIntoDatabase(
        databaseId: importedDb.id,
        existingFields: fields,
        rawCsv: 'Item,Stok,Lokasi\nKeyboard,3,Gudang A',
      );
      expect(addedCount, 1);

      final updatedFields = await dbRepo.watchFields(importedDb.id).first;
      expect(updatedFields.map((f) => f.name), ['Item', 'Stok', 'Aktif', 'Lokasi']);
      final updatedRows = await dbRepo.watchRows(importedDb.id).first;
      expect(updatedRows.length, 3);
    });
  });

  group('Import & Export UI', () {
    testWidgets('imports Markdown via paste and exports Markdown to file',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final fakeFiles = _FakePortabilityFileGateway();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            portabilityFileGatewayProvider.overrideWithValue(fakeFiles),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Buka Import / Export saat workspace masih kosong & tempel Markdown
      await tester.tap(find.byTooltip('Import / Export'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tempel Teks Markdown'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Teks Markdown'),
        '# Catatan Impor\n\nParagraf dari Markdown',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await tester.pumpAndSettle();

      expect(find.text('Catatan Impor'), findsWidgets);
      expect(
        find.text('Paragraf dari Markdown', findRichText: true),
        findsOneWidget,
      );

      // Export halaman aktif ke .md
      await tester.tap(find.byTooltip('Import / Export'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export ke File (.md)'));
      await tester.pumpAndSettle();

      expect(fakeFiles.savedFileName, 'Catatan_Impor.md');
      expect(fakeFiles.savedContent, contains('Paragraf dari Markdown'));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets('imports CSV file from drawer as new database and exports CSV',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final fakeFiles = _FakePortabilityFileGateway()
        ..nextPick = const PickedTextFile(
          name: 'Proyek_Tim.csv',
          content: 'Tugas,Biaya,Selesai\n"Beli, Kertas",25000,true',
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            portabilityFileGatewayProvider.overrideWithValue(fakeFiles),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Import (.md / .csv)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Import File CSV (.csv)'));
      await tester.pumpAndSettle();

      expect(find.text('Proyek_Tim'), findsWidgets);
      expect(find.text('Beli, Kertas'), findsOneWidget);

      await tester.tap(find.byTooltip('Import / Export'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export ke File (.csv)'));
      await tester.pumpAndSettle();

      expect(fakeFiles.savedFileName, 'Proyek_Tim.csv');
      expect(
        fakeFiles.savedContent,
        'Tugas,Biaya,Selesai\n"Beli, Kertas",25000,true',
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
