import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/main.dart';

void main() {
  testWidgets(
      'creates database from drawer, adds row and checkbox column in Table View',
      (WidgetTester tester) async {
    final db = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const NotifyApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Buka drawer dan buat database baru
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Database baru'));
    await tester.pumpAndSettle();

    // DatabaseViewScreen tampil dengan kolom bawaan Nama & Status
    expect(find.text('Untitled Database'), findsAtLeastNWidgets(1));
    expect(find.text('Nama'), findsOneWidget);
    expect(find.text('Status'), findsOneWidget);

    // Tambah baris baru
    await tester.tap(find.text('Tambah Baris'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Pilih...'), findsOneWidget);

    // Tambah kolom baru bertipe Checkbox
    await tester.tap(find.text('Kolom'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama kolom'),
      'Selesai',
    );
    await tester.tap(find.byType(DropdownButtonFormField<DatabaseFieldType>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkbox').last);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Tambah'));
    await tester.pumpAndSettle();

    expect(find.text('Selesai'), findsOneWidget);
    expect(find.byType(Checkbox), findsOneWidget);

    // Toggle checkbox dan verifikasi tersimpan di database
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final rows = await db.select(db.databaseRows).get();
    expect(rows.length, 1);
    expect(rows.first.cellsJson, contains('true'));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(db.close);
  });
}
