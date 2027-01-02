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

/// Proyek Synchro di workspace (progress, prioritas, status, assignee, tags, deadline).
class SynchroProjects extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('in_progress'))();
  TextColumn get priority => text().withDefault(const Constant('medium'))();
  IntColumn get progress => integer().withDefault(const Constant(0))();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  TextColumn get assigneesJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get dueDate => dateTime()();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Tugas Synchro yang berdiri sendiri (tanpa AppFlowy) dengan jadwal waktu & lampiran.
class SynchroTasks extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get projectId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('todo'))();
  TextColumn get priority => text().withDefault(const Constant('medium'))();
  IntColumn get progress => integer().withDefault(const Constant(0))();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  TextColumn get assigneesJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get dueDate => dateTime()();
  TextColumn get timeSlot => text().nullable()();
  TextColumn get attachmentName => text().nullable()();
  TextColumn get attachmentSize => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Jadwal rapat / agenda mendatang di Synchro Dashboard & Activity Map.
class SynchroMeetings extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get title => text()();
  DateTimeColumn get meetingDate => dateTime()();
  TextColumn get timeRange => text()();
  TextColumn get participantsJson => text().withDefault(const Constant('[]'))();
  IntColumn get attachmentCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Komentar diskusi Synchro dengan dukungan @mention, like, reply, dan file lampiran.
class SynchroTaskComments extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get targetType => text()(); // 'project' | 'task' | 'page'
  TextColumn get targetId => text()();
  TextColumn get parentCommentId => text().nullable()();
  TextColumn get authorName => text()();
  TextColumn get authorEmail => text()();
  TextColumn get content => text()();
  TextColumn get attachmentName => text().nullable()();
  TextColumn get attachmentSize => text().nullable()();
  IntColumn get likesCount => integer().withDefault(const Constant(0))();
  BoolColumn get isLiked => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Feed aktivitas & notifikasi @mention di workspace Synchro.
class SynchroActivityLogs extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get actorName => text()();
  TextColumn get actionText => text()();
  TextColumn get targetTitle => text()();
  TextColumn get targetType => text()(); // 'project' | 'task' | 'meeting'
  TextColumn get targetId => text()();
  BoolColumn get isMention => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Subtask terkelompok per section (mis. 'Our Design Process') di halaman Detail Task.
class SynchroSubtasks extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text()();
  TextColumn get workspaceId => text()();
  TextColumn get sectionTitle =>
      text().withDefault(const Constant('Our Design Process'))();
  TextColumn get title => text()();
  TextColumn get note => text().withDefault(const Constant(''))();
  BoolColumn get isDone => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Lampiran file pada Task/Project Synchro ('Design brief.pdf', 'ABC Dashboard.fig', dll).
class SynchroAttachments extends Table {
  TextColumn get id => text()();
  TextColumn get targetType => text()(); // 'task' | 'project'
  TextColumn get targetId => text()();
  TextColumn get workspaceId => text()();
  TextColumn get fileName => text()();
  TextColumn get fileSize => text()();
  TextColumn get filePath => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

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
    SynchroProjects,
    SynchroTasks,
    SynchroMeetings,
    SynchroTaskComments,
    SynchroActivityLogs,
    SynchroSubtasks,
    SynchroAttachments,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 9;

  Future<void> _createSecondaryIndexes() async {
    const statements = [
      'CREATE INDEX IF NOT EXISTS idx_pages_workspace_id ON pages (workspace_id)',
      'CREATE INDEX IF NOT EXISTS idx_synchro_projects_workspace ON synchro_projects (workspace_id)',
      'CREATE INDEX IF NOT EXISTS idx_synchro_tasks_workspace ON synchro_tasks (workspace_id)',
      'CREATE INDEX IF NOT EXISTS idx_synchro_tasks_project ON synchro_tasks (project_id)',
      'CREATE INDEX IF NOT EXISTS idx_synchro_meetings_workspace ON synchro_meetings (workspace_id)',
      'CREATE INDEX IF NOT EXISTS idx_synchro_subtasks_task ON synchro_subtasks (task_id)',
      'CREATE INDEX IF NOT EXISTS idx_synchro_subtasks_workspace ON synchro_subtasks (workspace_id)',
      'CREATE INDEX IF NOT EXISTS idx_synchro_comments_target ON synchro_task_comments (workspace_id, target_type, target_id)',
      'CREATE INDEX IF NOT EXISTS idx_synchro_attachments_target ON synchro_attachments (target_type, target_id)',
      'CREATE INDEX IF NOT EXISTS idx_synchro_activity_workspace ON synchro_activity_logs (workspace_id)',
    ];
    for (final sql in statements) {
      await customStatement(sql);
    }
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _createSecondaryIndexes();
        },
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
          if (from < 6) {
            await m.createTable(synchroProjects);
            await m.createTable(synchroTasks);
            await m.createTable(synchroMeetings);
            await m.createTable(synchroTaskComments);
            await m.createTable(synchroActivityLogs);
          }
          if (from < 7) {
            await m.createTable(synchroSubtasks);
            await m.createTable(synchroAttachments);
          }
          if (from < 8) {
            await m.addColumn(
              synchroTaskComments,
              synchroTaskComments.parentCommentId,
            );
          }
          if (from < 9) {
            await _createSecondaryIndexes();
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
