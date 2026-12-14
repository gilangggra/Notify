import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';
import 'package:notify/features/editor/domain/editor_models.dart';

/// Repositori untuk konten dokumen, komentar halaman, dan riwayat versi.
class EditorRepository {
  EditorRepository({
    required this._db,
    required this._sync,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final SyncService _sync;
  final Uuid _uuid;

  /// Menyimpan konten ke SQLite lokal, lalu mencoba push ke cloud.
  ///
  /// Mengembalikan `true` hanya jika baris halaman benar-benar tersinkron.
  Future<bool> savePageContent({
    required String pageId,
    required String contentJson,
  }) async {
    await (_db.update(_db.pages)..where((t) => t.id.equals(pageId))).write(
      PagesCompanion(
        contentJson: Value(contentJson),
        updatedAt: Value(DateTime.now().toUtc()),
        isSynced: const Value(false),
      ),
    );

    if (!_sync.isRemoteEnabled) return false;

    await _sync.pushPending();

    final row = await (_db.select(_db.pages)
          ..where((t) => t.id.equals(pageId)))
        .getSingleOrNull();
    return row?.isSynced ?? false;
  }

  Stream<List<PageCommentModel>> watchComments(String pageId) {
    final query = _db.select(_db.pageComments)
      ..where((t) => t.pageId.equals(pageId))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);

    return query.watch().map((rows) => rows.map(_mapComment).toList());
  }

  Future<PageCommentModel> addComment({
    required String pageId,
    String? authorId,
    required String authorEmail,
    required String content,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final cleanContent = content.trim();

    await _db.into(_db.pageComments).insert(
          PageCommentsCompanion.insert(
            id: id,
            pageId: pageId,
            authorId: Value(authorId),
            authorEmail: authorEmail,
            content: cleanContent,
            createdAt: now,
            updatedAt: now,
          ),
        );

    _pushInBackground();
    return PageCommentModel(
      id: id,
      pageId: pageId,
      authorId: authorId,
      authorEmail: authorEmail,
      content: cleanContent,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> toggleCommentResolved({
    required String commentId,
    required bool isResolved,
  }) async {
    await (_db.update(_db.pageComments)
          ..where((t) => t.id.equals(commentId)))
        .write(
      PageCommentsCompanion(
        isResolved: Value(isResolved),
        updatedAt: Value(DateTime.now().toUtc()),
        isSynced: const Value(false),
      ),
    );
    _pushInBackground();
  }

  Future<void> deleteComment(String commentId) async {
    await _sync.deletePageCommentRemote(commentId);
    await (_db.delete(_db.pageComments)..where((t) => t.id.equals(commentId)))
        .go();
  }

  Stream<List<PageVersionModel>> watchVersions(String pageId) {
    final query = _db.select(_db.pageVersions)
      ..where((t) => t.pageId.equals(pageId))
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);

    return query.watch().map((rows) => rows.map(_mapVersion).toList());
  }

  Future<PageVersionModel> createVersionSnapshot({
    required String pageId,
    required String title,
    required String contentJson,
    required String createdByEmail,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();

    await _db.into(_db.pageVersions).insert(
          PageVersionsCompanion.insert(
            id: id,
            pageId: pageId,
            title: title,
            contentJson: Value(contentJson),
            createdByEmail: createdByEmail,
            createdAt: now,
          ),
        );

    _pushInBackground();
    return PageVersionModel(
      id: id,
      pageId: pageId,
      title: title,
      contentJson: contentJson,
      createdByEmail: createdByEmail,
      createdAt: now,
    );
  }

  Future<void> restoreVersion(PageVersionModel version) async {
    await (_db.update(_db.pages)..where((t) => t.id.equals(version.pageId)))
        .write(
      PagesCompanion(
        title: Value(version.title),
        contentJson: Value(version.contentJson),
        updatedAt: Value(DateTime.now().toUtc()),
        isSynced: const Value(false),
      ),
    );
    _pushInBackground();
  }

  void _pushInBackground() {
    unawaited(_sync.pushPending().catchError((Object _) => false));
  }

  PageCommentModel _mapComment(PageComment row) {
    return PageCommentModel(
      id: row.id,
      pageId: row.pageId,
      authorId: row.authorId,
      authorEmail: row.authorEmail,
      content: row.content,
      isResolved: row.isResolved,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      isSynced: row.isSynced,
    );
  }

  PageVersionModel _mapVersion(PageVersion row) {
    return PageVersionModel(
      id: row.id,
      pageId: row.pageId,
      title: row.title,
      contentJson: row.contentJson,
      createdByEmail: row.createdByEmail,
      createdAt: row.createdAt,
      isSynced: row.isSynced,
    );
  }
}

final editorRepositoryProvider = Provider<EditorRepository>((ref) {
  return EditorRepository(
    db: ref.watch(appDatabaseProvider),
    sync: ref.watch(syncServiceProvider),
  );
});

final pageCommentsProvider =
    StreamProvider.family<List<PageCommentModel>, String>((ref, pageId) {
  return ref.watch(editorRepositoryProvider).watchComments(pageId);
});

final pageVersionsProvider =
    StreamProvider.family<List<PageVersionModel>, String>((ref, pageId) {
  return ref.watch(editorRepositoryProvider).watchVersions(pageId);
});
