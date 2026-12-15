import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/main.dart';

void main() {
  testWidgets('NotifyApp renders WorkspaceHomeScreen', (WidgetTester tester) async {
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

    expect(find.text('Kegiatan Hari Ini'), findsOneWidget);
    expect(find.text('AI mode'), findsOneWidget);
    expect(find.text('Quick Actions'), findsOneWidget);
    expect(find.text('Buat Halaman Pertama'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Pages'), findsWidgets);
    expect(find.text('Databases'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(db.close);
  });
}
