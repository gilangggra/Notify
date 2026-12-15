import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/presentation/widgets/global_search_sheet.dart';
import 'package:notify/main.dart';

void main() {
  group('Preferences & Plain Text Search Helpers', () {
    test('persists theme mode and favorite page IDs across containers',
        () async {
      final prefs = InMemoryPreferencesGateway();

      final c1 = ProviderContainer(
        overrides: [preferencesGatewayProvider.overrideWithValue(prefs)],
      );
      await c1.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
      await c1.read(favoritePageIdsProvider.notifier).toggle('page-1');
      await c1.read(favoritePageIdsProvider.notifier).toggle('page-2');
      await c1.read(favoritePageIdsProvider.notifier).toggle('page-1');
      c1.dispose();

      final c2 = ProviderContainer(
        overrides: [preferencesGatewayProvider.overrideWithValue(prefs)],
      );
      addTearDown(c2.dispose);
      c2.read(themeModeProvider);
      c2.read(favoritePageIdsProvider);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(c2.read(themeModeProvider), ThemeMode.dark);
      expect(c2.read(favoritePageIdsProvider), {'page-2'});
    });

    test('extractPlainTextFromContentJson extracts text and handles invalid JSON',
        () {
      const json =
          '{"document":{"type":"page","children":[{"type":"paragraph","data":{"delta":[{"insert":"Anggaran server Q1"}]}}]}}';
      expect(extractPlainTextFromContentJson(json), 'Anggaran server Q1');
      expect(extractPlainTextFromContentJson('{}'), '');
      expect(extractPlainTextFromContentJson('not-json'), '');
    });
  });

  group('Templates, Favorites, Global Search & Theme UI', () {
    testWidgets(
        'creates page from template, pins favorite, switches theme, and uses global search',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final prefs = InMemoryPreferencesGateway();
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final dbRepo = DatabaseRepository(db: db, sync: sync);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            preferencesGatewayProvider.overrideWithValue(prefs),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // 1. Buat halaman pertama dari Template (Catatan Rapat)
      await tester.tap(find.text('Dari Template'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Catatan Rapat'));
      await tester.pumpAndSettle();

      expect(find.text('Catatan Rapat'), findsWidgets);
      expect(find.text('Action Items', findRichText: true), findsOneWidget);

      // 2. Tandai sebagai Favorit & cek muncul di Drawer + ganti Tema ke Dark
      await tester.tap(find.byTooltip('Tambah ke favorit'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();

      expect(find.text('Favorit'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Tema Aplikasi'),
        120,
        scrollable: find.descendant(
          of: find.byType(Drawer),
          matching: find.byType(Scrollable),
        ).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tema Aplikasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gelap (Dark)'));
      await tester.pumpAndSettle();

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.dark);

      // Tutup drawer
      await tester.tapAt(const Offset(750, 300));
      await tester.pumpAndSettle();

      // 3. Tambahkan halaman kedua & database untuk uji Pencarian Global (judul + isi)
      final ws = await wsRepo.ensureDefaultWorkspace(guestOwnerId);
      await wsRepo.createPage(
        workspaceId: ws.id,
        title: 'Log Infrastruktur',
        contentJson:
            '{"document":{"type":"page","children":[{"type":"paragraph","data":{"delta":[{"insert":"Pembelian server baru"}]}}]}}',
      );
      await dbRepo.createDatabase(
        workspaceId: ws.id,
        title: 'Inventaris Kantor',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byTooltip('Pencarian cepat'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Cari halaman, isi catatan, atau database...',
        ),
        'server',
      );
      await tester.pumpAndSettle();

      expect(find.text('Log Infrastruktur'), findsWidgets);
      await tester.tap(find.text('Log Infrastruktur').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Pembelian server baru', findRichText: true),
        findsOneWidget,
      );

      // Pencarian cepat lagi untuk melompat ke Database
      await tester.tap(find.byTooltip('Pencarian cepat'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Cari halaman, isi catatan, atau database...',
        ),
        'Inventaris',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inventaris Kantor'));
      await tester.pumpAndSettle();

      expect(find.text('Inventaris Kantor'), findsWidgets);
      expect(find.text('Table'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
