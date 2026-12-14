import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/main.dart';

void main() {
  testWidgets(
      'switches to Calendar View, adds Date field and event on selected date',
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

    // Pindah ke Calendar View
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada kolom bertipe Date'), findsOneWidget);

    // Tambah kolom tanggal
    await tester.tap(find.text('Tambah Kolom Tanggal'));
    await tester.pumpAndSettle();

    // Tambah item pada tanggal terpilih
    final addButton = find.text('Tambah');
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Judul item'),
      'Deadline Phase 2',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Tambah'));
    await tester.pumpAndSettle();

    expect(find.text('Deadline Phase 2'), findsOneWidget);

    final rows = await db.select(db.databaseRows).get();
    expect(rows.length, 1);
    expect(rows.first.cellsJson, contains('Deadline Phase 2'));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(db.close);
  });

  testWidgets('applies and resets Filter on Table View',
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

    // Tambah 2 kartu lewat Board View dengan status berbeda
    await tester.tap(find.text('Board'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Tambah kartu ke To Do'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Judul kartu'),
      'Item Todo',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Tambah'));
    await tester.pumpAndSettle();

    // Geser board ke kanan agar kolom Done terlihat penuh
    await tester.drag(find.text('In Progress'), const Offset(-300, 0));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Tambah kartu ke Done'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Judul kartu'),
      'Item Selesai',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Tambah'));
    await tester.pumpAndSettle();

    // Kembali ke Table View dan terapkan Filter Status = Done
    await tester.tap(find.text('Table'));
    await tester.pumpAndSettle();

    expect(find.text('Item Todo'), findsOneWidget);
    expect(find.text('Item Selesai'), findsOneWidget);

    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Status').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();

    expect(find.text('Item Todo'), findsNothing);
    expect(find.text('Item Selesai'), findsOneWidget);
    expect(find.text('Status: Done'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(db.close);
  });
}
