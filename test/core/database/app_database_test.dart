import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:notify/core/database/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('inserts and reads workspaces and nested pages locally', () async {
    final now = DateTime.utc(2026, 12, 12);

    await db.into(db.workspaces).insert(
          WorkspacesCompanion.insert(
            id: 'ws-1',
            ownerId: 'user-1',
            name: 'Personal',
            createdAt: now,
          ),
        );

    await db.into(db.pages).insert(
          PagesCompanion.insert(
            id: 'page-root',
            workspaceId: 'ws-1',
            title: const Value('Home'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.pages).insert(
          PagesCompanion.insert(
            id: 'page-child',
            workspaceId: 'ws-1',
            parentId: const Value('page-root'),
            title: const Value('Sub Page'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    final workspaces = await db.select(db.workspaces).get();
    final pages = await db.select(db.pages).get();

    expect(workspaces.length, 1);
    expect(workspaces.first.name, 'Personal');
    expect(workspaces.first.isSynced, false);

    expect(pages.length, 2);
    final child = pages.firstWhere((p) => p.id == 'page-child');
    expect(child.parentId, 'page-root');
    expect(child.isArchived, false);
  });
}
