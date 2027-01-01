import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/notifications/notification_service.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/sync/connectivity_sync_service.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/ai/application/synchro_ai_actions.dart';
import 'package:notify/features/ai/data/ai_repository.dart';
import 'package:notify/features/ai/domain/ai_models.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/screens/synchro_task_detail_screen.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/main.dart';

class _ScriptedAiGateway implements AiGateway {
  _ScriptedAiGateway(this.handler);

  final String Function({
    required AiAction action,
    required String contextText,
    String? customPrompt,
  }) handler;

  final List<String> receivedPrompts = [];
  final List<String> receivedContexts = [];

  @override
  bool get isConfigured => true;

  @override
  Future<String> generate({
    required AiAction action,
    required String contextText,
    String? customPrompt,
    String? targetLanguage,
  }) async {
    receivedContexts.add(contextText);
    receivedPrompts.add(customPrompt ?? '');
    return handler(
      action: action,
      contextText: contextText,
      customPrompt: customPrompt,
    );
  }
}

void main() {
  group('Synchro AI Action helpers', () {
    test('parseAiSubtaskLines cleans bullets/numbers and skips duplicates', () {
      const raw = '''
Berikut langkah subtask:
1. **Riset kompetitor** dan kebutuhan user
- [ ] Buat wireframe halaman beranda
* Uji prototipe dengan 5 pengguna
• Buat wireframe halaman beranda
2) Dokumentasikan temuan uji
''';

      final items = parseAiSubtaskLines(
        raw,
        existingTitles: const ['Riset kompetitor dan kebutuhan user'],
      );
      expect(items, [
        'Buat wireframe halaman beranda',
        'Uji prototipe dengan 5 pengguna',
        'Dokumentasikan temuan uji',
      ]);
    });

    test('buildWeeklyProgressContext reports completion %, overdue, and urgent',
        () {
      final now = DateTime(2026, 12, 31, 10);
      final tasks = [
        SynchroTaskModel(
          id: 't1',
          workspaceId: 'ws-1',
          title: 'Deploy Production',
          description: '',
          status: SynchroTaskStatus.inProgress,
          priority: SynchroPriority.urgent,
          progress: 60,
          tags: const ['Ops'],
          assignees: const ['Gilang'],
          dueDate: DateTime(2026, 12, 29),
          createdAt: now,
          updatedAt: now,
        ),
        SynchroTaskModel(
          id: 't2',
          workspaceId: 'ws-1',
          title: 'Setup CI',
          description: '',
          status: SynchroTaskStatus.done,
          priority: SynchroPriority.normal,
          progress: 100,
          tags: const ['Ops'],
          assignees: const ['Gilang'],
          dueDate: DateTime(2026, 12, 30),
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final ctx = buildWeeklyProgressContext(
        projects: const [],
        tasks: tasks,
        meetings: const [],
        now: now,
      );
      expect(ctx, contains('Total Tugas: 2 | Selesai: 1 (50%)'));
      expect(ctx, contains('Terlambat (Overdue): 1'));
      expect(ctx, contains('Deploy Production'));
    });

    test('buildMultiTurnQuestionPrompt includes prior history for follow-ups',
        () {
      expect(
        buildMultiTurnQuestionPrompt(
          question: 'Pertanyaan pertama',
          history: const [],
        ),
        'Pertanyaan pertama',
      );

      final followUp = buildMultiTurnQuestionPrompt(
        question: 'Mana yang paling urgent?',
        history: const [
          WorkspaceChatMessage(isUser: true, text: 'Ada tugas apa saja?'),
          WorkspaceChatMessage(
            isUser: false,
            text: 'Ada Deploy Production dan Setup CI.',
          ),
        ],
      );
      expect(followUp, contains('Riwayat percakapan sebelumnya:'));
      expect(followUp, contains('Deploy Production'));
      expect(followUp, contains('Pertanyaan lanjutan pengguna: Mana yang paling urgent?'));
    });
  });

  group('Actionable AI UI Integration', () {
    testWidgets(
      'WorkspaceQaSheet supports multi-turn chat, weekly summary, and chat reset',
      (WidgetTester tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        final wsRepo = WorkspaceRepository(db: db, sync: SyncService(db: db));
        final synchroRepo = SynchroRepository(db: db);
        final ws = await wsRepo.ensureDefaultWorkspace(guestOwnerId);

        await synchroRepo.createTask(
          workspaceId: ws.id,
          title: 'Audit Keamanan API',
          priority: SynchroPriority.urgent,
          dueDate: DateTime.now().subtract(const Duration(days: 1)),
          actorName: 'Gilang',
        );

        var callIndex = 0;
        final scriptedAi = _ScriptedAiGateway(({
          required action,
          required contextText,
          customPrompt,
        }) {
          callIndex++;
          if ((customPrompt ?? '').contains('Ringkasan Progress Mingguan')) {
            return 'Ringkasan Minggu Ini: 1 tugas terlambat (Audit Keamanan API).';
          }
          if (callIndex == 1) {
            return 'Terdapat tugas Audit Keamanan API berprioritas Urgent.';
          }
          return 'Fokus pertama adalah menyelesaikan Audit Keamanan API hari ini.';
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              preferencesGatewayProvider.overrideWithValue(
                InMemoryPreferencesGateway(),
              ),
              notificationGatewayProvider.overrideWithValue(
                InMemoryNotificationGateway(),
              ),
              connectivityGatewayProvider.overrideWithValue(
                InMemoryConnectivityGateway(),
              ),
              aiGatewayProvider.overrideWithValue(scriptedAi),
            ],
            child: const NotifyApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));

        await tester.tap(find.text('AI mode'));
        await tester.pumpAndSettle();

        // Turn 1
        await tester.enterText(
          find.byType(TextField).last,
          'Tugas apa yang urgent?',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Tanya'));
        await tester.pumpAndSettle();
        expect(
          find.text('Terdapat tugas Audit Keamanan API berprioritas Urgent.'),
          findsOneWidget,
        );

        // Turn 2 (multi-turn follow-up membawa konteks percakapan sebelumnya)
        await tester.enterText(
          find.byType(TextField).last,
          'Apa fokus pertama?',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Tanya'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Fokus pertama adalah menyelesaikan Audit Keamanan API hari ini.',
          ),
          findsOneWidget,
        );
        expect(
          scriptedAi.receivedPrompts[1],
          contains('Riwayat percakapan sebelumnya:'),
        );

        // Ringkasan Mingguan chip
        final weeklyChip = find.text('Ringkasan Mingguan');
        await tester.ensureVisible(weeklyChip);
        await tester.tap(weeklyChip);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Ringkasan Minggu Ini: 1 tugas terlambat (Audit Keamanan API).',
          ),
          findsOneWidget,
        );

        // Reset Percakapan
        await tester.tap(find.byTooltip('Reset Percakapan'));
        await tester.pumpAndSettle();
        expect(
          find.text('Terdapat tugas Audit Keamanan API berprioritas Urgent.'),
          findsNothing,
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(db.close);
      },
    );

    testWidgets('Task Detail AI Subtask generator inserts selected subtasks',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final wsRepo = WorkspaceRepository(db: db, sync: SyncService(db: db));
      final synchroRepo = SynchroRepository(db: db);
      final ws = await wsRepo.ensureDefaultWorkspace(guestOwnerId);

      final task = await synchroRepo.createTask(
        workspaceId: ws.id,
        title: 'Peluncuran Aplikasi v2',
        description: 'Persiapan rilis Play Store',
        dueDate: DateTime.now().add(const Duration(days: 3)),
        actorName: 'Gilang',
      );

      final scriptedAi = _ScriptedAiGateway(({
        required action,
        required contextText,
        customPrompt,
      }) {
        return '''
1. Siapkan screenshot Play Store
2. Uji regresi build release APK
3. Publikasikan catatan rilis
''';
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            preferencesGatewayProvider.overrideWithValue(
              InMemoryPreferencesGateway(),
            ),
            notificationGatewayProvider.overrideWithValue(
              InMemoryNotificationGateway(),
            ),
            connectivityGatewayProvider.overrideWithValue(
              InMemoryConnectivityGateway(),
            ),
            aiGatewayProvider.overrideWithValue(scriptedAi),
          ],
          child: MaterialApp(
            home: SynchroTaskDetailScreen(
              taskId: task.id,
              initialTask: task,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      // Ketuk tombol AI Subtask
      final aiBtn = find.byKey(const ValueKey('task_detail_ai_subtasks_button'));
      await tester.ensureVisible(aiBtn);
      await tester.tap(aiBtn);
      await tester.pumpAndSettle();

      expect(find.text('Siapkan screenshot Play Store'), findsOneWidget);
      expect(find.text('Uji regresi build release APK'), findsOneWidget);
      expect(find.text('Publikasikan catatan rilis'), findsOneWidget);

      // Batalkan pilihan item ke-3 sehingga tersisa 2 subtask
      await tester.tap(find.text('Publikasikan catatan rilis'));
      await tester.pumpAndSettle();
      expect(find.text('Tambahkan (2)'), findsOneWidget);

      // Simpan subtask pilihan ke Drift
      final applyBtn = find.byKey(const ValueKey('ai_subtasks_apply_button'));
      await tester.ensureVisible(applyBtn);
      await tester.tap(applyBtn);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final saved = await tester.runAsync(
        () => synchroRepo.watchSubtasks(task.id).first,
      );
      expect(saved?.length, 2);
      expect(
        saved?.map((s) => s.title).toList(),
        ['Siapkan screenshot Play Store', 'Uji regresi build release APK'],
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
