import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/features/ai/application/ai_service.dart';
import 'package:notify/features/ai/data/ai_repository.dart';
import 'package:notify/features/ai/domain/ai_models.dart';
import 'package:notify/features/ai/presentation/widgets/ai_assistant_sheet.dart';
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
    testWidgets('runs Gemini action and applies generated text',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final prefs = InMemoryPreferencesGateway();
      final fakeGateway = _FakeAiGateway();
      String? applied;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            preferencesGatewayProvider.overrideWithValue(prefs),
            aiGatewayProvider.overrideWithValue(fakeGateway),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => FilledButton(
                  onPressed: () => showAiAssistantSheet(
                    context: context,
                    ref: ref,
                    contextTitle: 'Catatan Rapat',
                    contextText: 'Agenda sprint planning minggu ini',
                    onApplyResult: (value) => applied = value,
                  ),
                  child: const Text('Buka AI'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Buka AI'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ringkas'));
      await tester.pumpAndSettle();

      expect(fakeGateway.lastAction, AiAction.summarize);
      expect(fakeGateway.lastContext, contains('Agenda'));
      // Dirender sebagai bullet visual rapi (tanpa simbol "- " mentah)
      expect(find.text('Poin ringkas dari Gemini'), findsOneWidget);

      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();

      expect(applied, '- Poin ringkas dari Gemini');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets('hides Create Task action and shows Read-only in viewer mode',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            activeWorkspaceRoleProvider.overrideWithValue(WorkspaceRole.viewer),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Read-only'), findsOneWidget);
      expect(find.text('Create Task'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
