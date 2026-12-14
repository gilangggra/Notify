import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/features/database/presentation/screens/database_view_screen.dart';
import 'package:notify/main.dart';

void main() {
  testWidgets(
      'embeds a new database inside PageEditorView and opens it full-screen',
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

    // Buat halaman pertama
    await tester.tap(find.text('Buat Halaman Pertama'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Sisipkan database ke dalam halaman editor
    await tester.tap(find.byTooltip('Sisipkan database'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Buat & sisipkan database baru'));
    await tester.pumpAndSettle();

    expect(find.text('Database Untitled'), findsOneWidget);
    expect(find.text('Buka Penuh'), findsOneWidget);

    // Buka tampilan penuh database dari blok embed
    await tester.tap(find.text('Buka Penuh'));
    await tester.pumpAndSettle();

    expect(find.byType(DatabaseViewScreen), findsOneWidget);
    expect(find.text('Nama'), findsOneWidget);
    expect(find.text('Status'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(db.close);
  });
}
