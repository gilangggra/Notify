import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/workspace/application/workspace_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

import '../../core/sync/sync_service_test.dart';

void main() {
  group('Public Page Sharing Service & Repository', () {
    late AppDatabase db;
    late FakeGateway gateway;
    late SyncService sync;
    late WorkspaceRepository repo;
    late WorkspaceService service;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      gateway = FakeGateway();
      sync = SyncService(db: db, gateway: gateway);
      repo = WorkspaceRepository(db: db, sync: sync);
      service = WorkspaceService(repo);
    });

    tearDown(() async {
      await db.close();
    });

    test('enables/disables public share token locally and resolves shared page',
        () async {
      final ws = await repo.ensureDefaultWorkspace('user-1');
      final page = await service.createPage(
        workspaceId: ws.id,
        title: 'Catatan Publik',
      );

      final shared = await service.setPagePublicSharing(
        pageId: page.id,
        isPublic: true,
      );
      expect(shared.isPublic, isTrue);
      expect(shared.shareToken, isNotNull);
      expect(
        service.buildShareLink(shared.shareToken!),
        'https://notify.app/shared/${shared.shareToken}',
      );

      final fetched = await service.fetchSharedPageByToken(shared.shareToken!);
      expect(fetched, isNotNull);
      expect(fetched!.id, page.id);
      expect(fetched.title, 'Catatan Publik');

      final disabled = await service.setPagePublicSharing(
        pageId: page.id,
        isPublic: false,
      );
      expect(disabled.isPublic, isFalse);
      expect(disabled.shareToken, shared.shareToken);
      expect(await service.fetchSharedPageByToken(shared.shareToken!), isNull);
    });

    test('fetches remote shared page even when user is anonymous', () async {
      gateway.userId = null;
      gateway.pages['remote-page-1'] = {
        'id': 'remote-page-1',
        'workspace_id': 'remote-ws-1',
        'title': 'Panduan Publik',
        'content': {
          'document': {
            'type': 'page',
            'children': [
              {
                'type': 'paragraph',
                'data': {
                  'delta': [
                    {'insert': 'Dibaca tanpa login'},
                  ],
                },
              },
            ],
          },
        },
        'is_public': true,
        'share_token': 'tok-anon-123',
        'is_archived': false,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      final fetched = await service.fetchSharedPageByToken('tok-anon-123');
      expect(fetched, isNotNull);
      expect(fetched!.title, 'Panduan Publik');
      expect(fetched.contentJson, contains('Dibaca tanpa login'));
      expect(fetched.isPublic, isTrue);
    });
  });

  group('Public Share Link UI', () {
    testWidgets('toggles public link and previews read-only SharedPageScreen',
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

      await tester.tap(find.text('Buat Halaman Pertama'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Buka Share Sheet dan aktifkan tautan publik
      await tester.tap(find.byTooltip('Bagikan'));
      await tester.pumpAndSettle();

      expect(find.text('Bagikan Halaman'), findsOneWidget);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(find.textContaining('https://notify.app/shared/'), findsOneWidget);
      expect(find.text('Salin Tautan'), findsOneWidget);
      expect(find.text('Pratinjau'), findsOneWidget);

      // Buka pratinjau halaman publik
      await tester.tap(find.text('Pratinjau'));
      await tester.pumpAndSettle();

      expect(find.text('Publik • Read-only'), findsOneWidget);
      final editor = tester.widget<AppFlowyEditor>(find.byType(AppFlowyEditor));
      expect(editor.editable, isFalse);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
