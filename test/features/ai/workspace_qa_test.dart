import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/ai/application/workspace_qa_service.dart';
import 'package:notify/features/ai/data/ai_repository.dart';
import 'package:notify/features/ai/data/workspace_qa_repository.dart';
import 'package:notify/features/ai/domain/ai_models.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/main.dart';

class _FakeRagAiGateway implements AiGateway {
  String? lastContext;
  String? lastPrompt;
  String nextResponse = 'Berdasarkan halaman Rencana Rilis, deadline adalah 25 Mei.';

  @override
  bool get isConfigured => true;

  @override
  Future<String> generate({
    required AiAction action,
    required String contextText,
    String? customPrompt,
    String? targetLanguage,
  }) async {
    lastContext = contextText;
    lastPrompt = customPrompt;
    return nextResponse;
  }
}

PageNode _makePage(String id, String title, String text) {
  final now = DateTime.now().toUtc();
  return PageNode(
    id: id,
    workspaceId: 'ws-1',
    title: title,
    contentJson:
        '{"document":{"type":"page","children":[{"type":"paragraph","data":{"delta":[{"insert":"$text"}]}}]}}',
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('Workspace Q&A RAG Service & Retriever', () {
    test('ranks relevant pages and builds grounded context for AiGateway',
        () async {
      final pages = [
        _makePage('p1', 'Menu Kantin', 'Hari ini nasi goreng dan es teh'),
        _makePage('p2', 'Rencana Rilis', 'Deadline peluncuran produk adalah 25 Mei'),
        _makePage('p3', 'Inventaris', 'Laptop dan monitor kantor'),
      ];

      final ranked = rankRelevantPages(
        pages: pages,
        question: 'Kapan deadline peluncuran?',
      );
      expect(ranked.first.pageId, 'p2');
      expect(ranked.first.pageTitle, 'Rencana Rilis');

      final fakeAi = _FakeRagAiGateway();
      final qaService = WorkspaceQaService(
        WorkspaceQaRepository(LocalRagWorkspaceQaGateway(fakeAi)),
      );

      final result = await qaService.ask(
        workspaceId: 'ws-1',
        question: 'Kapan deadline peluncuran?',
        localPages: pages,
      );

      expect(fakeAi.lastContext, contains('Deadline peluncuran produk adalah 25 Mei'));
      expect(result.answer, contains('25 Mei'));
      expect(result.sources.first.pageId, 'p2');
    });

    test('rejects empty question with FormatException', () async {
      final qaService = WorkspaceQaService(
        WorkspaceQaRepository(LocalRagWorkspaceQaGateway(_FakeRagAiGateway())),
      );
      await expectLater(
        qaService.ask(workspaceId: 'ws-1', question: '   ', localPages: const []),
        throwsFormatException,
      );
    });
  });

  group('WorkspaceQaSheet UI', () {
    testWidgets('answers workspace question and navigates to cited source page',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final prefs = InMemoryPreferencesGateway();
      final sync = SyncService(db: db);
      final wsRepo = WorkspaceRepository(db: db, sync: sync);
      final fakeAi = _FakeRagAiGateway();

      final ws = await wsRepo.ensureDefaultWorkspace(guestOwnerId);
      await wsRepo.createPage(
        workspaceId: ws.id,
        title: 'Catatan Lain',
        contentJson:
            '{"document":{"type":"page","children":[{"type":"paragraph","data":{"delta":[{"insert":"Isi umum"}]}}]}}',
      );
      await wsRepo.createPage(
        workspaceId: ws.id,
        title: 'Rencana Rilis',
        contentJson:
            '{"document":{"type":"page","children":[{"type":"paragraph","data":{"delta":[{"insert":"Deadline rilis 25 Mei"}]}}]}}',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            preferencesGatewayProvider.overrideWithValue(prefs),
            aiGatewayProvider.overrideWithValue(fakeAi),
          ],
          child: const NotifyApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Halaman pertama yang terbuka adalah 'Catatan Lain'
      expect(find.text('Catatan Lain'), findsWidgets);

      // Buka Tanya Workspace Q&A
      await tester.tap(find.byTooltip('Tanya Workspace'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Tanya tentang catatan di workspace...',
        ),
        'Kapan deadline rilis?',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Tanya'));
      await tester.pumpAndSettle();

      expect(
        find.text('Berdasarkan halaman Rencana Rilis, deadline adalah 25 Mei.'),
        findsOneWidget,
      );
      expect(find.text('Sumber Catatan:'), findsOneWidget);
      expect(find.text('Rencana Rilis'), findsWidgets);

      // Ketuk sumber sitasi untuk langsung membuka halaman Rencana Rilis
      await tester.tap(find.text('Rencana Rilis').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Deadline rilis 25 Mei', findRichText: true),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
