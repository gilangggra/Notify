import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/ai/application/ai_service.dart';
import 'package:notify/features/ai/data/ai_repository.dart';
import 'package:notify/features/ai/domain/ai_models.dart';
import 'package:notify/features/editor/presentation/widgets/page_editor_view.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/main.dart';

class _FakeAiGateway implements AiGateway {
  AiAction? lastAction;
  String? lastContext;
  String? lastPrompt;
  String responseText = '- Poin ringkas dari Gemini';

  @override
  bool get isConfigured => true;

  @override
  Future<String> generate({
    required AiAction action,
    required String contextText,
    String? customPrompt,
    String? targetLanguage,
  }) async {
    lastAction = action;
    lastContext = contextText;
    lastPrompt = customPrompt;
    return responseText;
  }
}

void main() {
  group('GeminiDirectAiGateway & AiService', () {
    test('calls Gemini generateContent endpoint and parses candidate text',
        () async {
      late Uri capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Ringkasan sukses'},
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final gateway = GeminiDirectAiGateway(
        apiKey: 'AIzaTestKey',
        client: client,
      );
      final service = AiService(AiRepository(gateway));

      final result = await service.runAction(
        action: AiAction.summarize,
        contextText: 'Catatan panjang proyek',
      );

      expect(capturedUri.host, 'generativelanguage.googleapis.com');
      expect(capturedUri.queryParameters['key'], 'AIzaTestKey');
      expect(result.text, 'Ringkasan sukses');
    });

    test('surfaces Gemini API error messages clearly', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'error': {'message': 'API key not valid.'},
          }),
          400,
        );
      });

      final gateway = GeminiDirectAiGateway(apiKey: 'bad', client: client);
      final service = AiService(AiRepository(gateway));

      await expectLater(
        service.runAction(
          action: AiAction.rewrite,
          contextText: 'Teks contoh',
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('API key not valid.'),
          ),
        ),
      );
    });

    test('validates empty content vs custom prompt rules', () async {
      final fake = _FakeAiGateway();
      final service = AiService(AiRepository(fake));

      await expectLater(
        service.runAction(action: AiAction.summarize, contextText: '   '),
        throwsFormatException,
      );
      await expectLater(
        service.runAction(
          action: AiAction.custom,
          contextText: 'Ada teks',
          customPrompt: '  ',
        ),
        throwsFormatException,
      );

      final res = await service.runAction(
        action: AiAction.custom,
        contextText: '',
        customPrompt: 'Buatkan ide judul blog',
      );
      expect(res.text, '- Poin ringkas dari Gemini');
    });
  });

  group('AiAssistantSheet UI', () {
    testWidgets('runs Gemini action and inserts generated blocks into editor',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final prefs = InMemoryPreferencesGateway();
      final fakeGateway = _FakeAiGateway();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            preferencesGatewayProvider.overrideWithValue(prefs),
            aiGatewayProvider.overrideWithValue(fakeGateway),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Buat halaman dari template agar sudah ada teks konteks
      await tester.tap(find.text('Dari Template'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Catatan Rapat'));
      await tester.pumpAndSettle();

      // Buka Notify AI & jalankan Ringkas
      await tester.tap(find.text('Notify AI'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ringkas'));
      await tester.pumpAndSettle();

      expect(fakeGateway.lastAction, AiAction.summarize);
      expect(fakeGateway.lastContext, contains('Agenda'));
      expect(find.text('- Poin ringkas dari Gemini'), findsOneWidget);

      // Sisipkan hasil ke halaman & verifikasi masuk ke editor + Drift
      await tester.tap(find.text('Sisipkan ke Halaman'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.text('Poin ringkas dari Gemini', findRichText: true),
        findsOneWidget,
      );
      final pages = await db.select(db.pages).get();
      expect(pages.first.contentJson, contains('Poin ringkas dari Gemini'));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets('hides Notify AI button in viewer mode',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final repo = WorkspaceRepository(db: db, sync: SyncService(db: db));
      final ws = await repo.createWorkspace(ownerId: 'owner-1', name: 'WS');
      final page = await repo.createPage(workspaceId: ws.id, title: 'View');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            activeWorkspaceRoleProvider.overrideWithValue(WorkspaceRole.viewer),
          ],
          child: MaterialApp(
            home: Scaffold(body: PageEditorView(page: page)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Read-only'), findsOneWidget);
      expect(find.text('Notify AI'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
