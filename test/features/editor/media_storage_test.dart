import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/editor/application/media_storage_service.dart';
import 'package:notify/features/editor/data/media_storage_repository.dart';
import 'package:notify/features/editor/presentation/widgets/page_editor_view.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/main.dart';

class _FakeMediaStorageGateway implements MediaStorageGateway {
  String? lastPath;
  String? lastContentType;
  Uint8List? lastBytes;

  @override
  Future<String> uploadBytes({
    required String path,
    required Uint8List bytes,
    required String contentType,
  }) async {
    lastPath = path;
    lastContentType = contentType;
    lastBytes = bytes;
    return 'https://cdn.example.com/$path';
  }
}

void main() {
  group('MediaStorageService', () {
    late _FakeMediaStorageGateway gateway;
    late MediaStorageService service;

    setUp(() {
      gateway = _FakeMediaStorageGateway();
      service = MediaStorageService(MediaStorageRepository(gateway));
    });

    test('uploads image bytes with resolved image MIME type', () async {
      final result = await service.uploadFile(
        workspaceId: 'ws-123',
        fileName: 'diagram.PNG',
        bytes: Uint8List.fromList([1, 2, 3, 4]),
      );

      expect(result.isImage, isTrue);
      expect(result.fileName, 'diagram.PNG');
      expect(gateway.lastContentType, 'image/png');
      expect(gateway.lastPath, startsWith('ws-123/'));
      expect(gateway.lastPath, endsWith('.png'));
      expect(result.url, 'https://cdn.example.com/${gateway.lastPath}');
    });

    test('uploads non-image attachment with resolved MIME type', () async {
      final result = await service.uploadFile(
        workspaceId: 'ws-456',
        fileName: 'spec.pdf',
        bytes: Uint8List.fromList([10, 20, 30]),
      );

      expect(result.isImage, isFalse);
      expect(result.fileName, 'spec.pdf');
      expect(gateway.lastContentType, 'application/pdf');
      expect(gateway.lastPath, startsWith('ws-456/'));
      expect(gateway.lastPath, endsWith('.pdf'));
    });

    test('rejects empty bytes or blank file name', () async {
      await expectLater(
        service.uploadFile(
          workspaceId: 'ws-1',
          fileName: 'empty.png',
          bytes: Uint8List(0),
        ),
        throwsA(isA<FormatException>()),
      );

      await expectLater(
        service.uploadFile(
          workspaceId: 'ws-1',
          fileName: '   ',
          bytes: Uint8List.fromList([1]),
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('PageEditorView Media Insertion', () {
    testWidgets('inserts image from URL into editor and persists in Drift',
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

      await tester.tap(find.byTooltip('Sisipkan media'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Masukkan URL Gambar'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'URL Gambar'),
        'https://example.com/photo.png',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sisipkan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 50));

      final pages = await db.select(db.pages).get();
      expect(pages.length, 1);
      expect(pages.first.contentJson, contains('"type":"image"'));
      expect(pages.first.contentJson, contains('https://example.com/photo.png'));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });

    testWidgets('hides media insertion button in viewer mode',
        (WidgetTester tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final repo = WorkspaceRepository(db: db, sync: SyncService(db: db));
      final ws = await repo.createWorkspace(
        ownerId: 'owner-1',
        name: 'Shared WS',
      );
      final page = await repo.createPage(
        workspaceId: ws.id,
        title: 'Read Only Page',
      );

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
      expect(find.byTooltip('Sisipkan media'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(db.close);
    });
  });
}
