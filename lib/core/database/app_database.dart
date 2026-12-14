import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'app_database.g.dart';

/// Tabel lokal mirror dari `public.workspaces` di Supabase.
class Workspaces extends Table {
  TextColumn get id => text()();
  TextColumn get ownerId => text()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Tabel lokal mirror dari `public.pages` di Supabase.
class Pages extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get parentId => text().nullable()();
  TextColumn get title => text().withDefault(const Constant('Untitled'))();
  TextColumn get icon => text().nullable()();
  TextColumn get contentJson => text().withDefault(const Constant('{}'))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  BoolColumn get isPublic => boolean().withDefault(const Constant(false))();
  TextColumn get shareToken => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Tabel lokal mirror dari `public.databases` di Supabase.
class Databases extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get pageId => text().nullable()();
  TextColumn get title =>
      text().withDefault(const Constant('Untitled Database'))();
  TextColumn get icon => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Tabel lokal mirror dari `public.database_fields` di Supabase.
class DatabaseFields extends Table {
  TextColumn get id => text()();
  TextColumn get databaseId => text()();
  TextColumn get name => text()();
  TextColumn get fieldType => text()();
  TextColumn get optionsJson => text().withDefault(const Constant('[]'))();
  IntColumn get position => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Tabel lokal mirror dari `public.database_rows` di Supabase.
class DatabaseRows extends Table {
  TextColumn get id => text()();
  TextColumn get databaseId => text()();
  TextColumn get cellsJson => text().withDefault(const Constant('{}'))();
  IntColumn get position => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Tabel lokal mirror dari `public.workspace_members` di Supabase.
class WorkspaceMembers extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get userId => text().nullable()();
  TextColumn get email => text()();
  TextColumn get role => text().withDefault(const Constant('editor'))();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Tabel lokal mirror dari `public.page_comments` di Supabase.
class PageComments extends Table {
  TextColumn get id => text()();
  TextColumn get pageId => text()();
  TextColumn get authorId => text().nullable()();
  TextColumn get authorEmail => text()();
  TextColumn get content => text()();
  BoolColumn get isResolved => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Tabel lokal mirror dari `public.page_versions` di Supabase.
class PageVersions extends Table {
  TextColumn get id => text()();
  TextColumn get pageId => text()();
  TextColumn get title => text()();
  TextColumn get contentJson => text().withDefault(const Constant('{}'))();
  TextColumn get createdByEmail => text()();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    Workspaces,
    WorkspaceMembers,
    Pages,
    PageComments,
    PageVersions,
    Databases,
    DatabaseFields,
    DatabaseRows,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) => m.createAll(),
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.createTable(databases);
            await m.createTable(databaseFields);
            await m.createTable(databaseRows);
          }
          if (from < 3) {
            await m.createTable(workspaceMembers);
          }
          if (from < 4) {
            await m.createTable(pageComments);
            await m.createTable(pageVersions);
          }
          if (from < 5) {
            await m.addColumn(pages, pages.isPublic);
            await m.addColumn(pages, pages.shareToken);
          }
        },
      );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'notify_local');
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
