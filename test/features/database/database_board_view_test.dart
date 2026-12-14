import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/main.dart';

void main() {
  testWidgets(
      'switches to Board View, adds card to To Do, and moves it to Done',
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

    // Pindah ke Board View
    await tester.tap(find.text('Board'));
    await tester.pumpAndSettle();

    expect(find.text('To Do'), findsOneWidget);
    expect(find.text('In Progress'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);

    // Tambah kartu langsung di kolom To Do
    await tester.tap(find.byTooltip('Tambah kartu ke To Do'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Judul kartu'),
      'Buat Kanban Board',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Tambah'));
    await tester.pumpAndSettle();

    expect(find.text('Buat Kanban Board'), findsOneWidget);

    // Pindahkan kartu ke kolom Done lewat menu kartu
    await tester.tap(find.byTooltip('Opsi kartu'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pindah ke Done'));
    await tester.pumpAndSettle();

    final rows = await db.select(db.databaseRows).get();
    expect(rows.length, 1);
    expect(rows.first.cellsJson, contains('Buat Kanban Board'));
    expect(rows.first.cellsJson, contains('"done"'));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(db.close);
  });
}
