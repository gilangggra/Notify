import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/core/database/app_database.dart';
import 'package:notify/core/sync/sync_service.dart';

/// Repositori untuk menyimpan konten JSON dokumen ke Drift lalu mendorongnya ke cloud.
class EditorRepository {
  const EditorRepository({
    required this._db,
    required this._sync,
  });

  final AppDatabase _db;
  final SyncService _sync;

  /// Menyimpan konten ke SQLite lokal, lalu mencoba push ke cloud.
  ///
  /// Mengembalikan `true` hanya jika baris halaman benar-benar tersinkron
  /// (diverifikasi dari database, bukan asumsi).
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
}

final editorRepositoryProvider = Provider<EditorRepository>((ref) {
  return EditorRepository(
    db: ref.watch(appDatabaseProvider),
    sync: ref.watch(syncServiceProvider),
  );
});
