import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/database/app_database.dart';

/// Repositori untuk menyimpan dan menyinkronkan konten JSON dokumen ke Drift & Supabase.
class EditorRepository {
  EditorRepository({
    required this._db,
    this._supabase,
  });

  final AppDatabase _db;
  final SupabaseClient? _supabase;

  /// Menyimpan konten JSON dokumen ke SQLite lokal, lalu sinkronkan ke Supabase jika aktif.
  /// Mengembalikan `true` jika berhasil tersinkronisasi ke cloud, `false` jika hanya lokal.
  Future<bool> savePageContent({
    required String pageId,
    required String contentJson,
  }) async {
    final now = DateTime.now().toUtc();

    await (_db.update(_db.pages)..where((t) => t.id.equals(pageId))).write(
      PagesCompanion(
        contentJson: Value(contentJson),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );

    final client = _supabase;
    if (client == null) {
      return false;
    }

    try {
      final decoded = jsonDecode(contentJson);
      await client.from('pages').update({
        'content': decoded,
        'updated_at': now.toIso8601String(),
      }).eq('id', pageId);

      await (_db.update(_db.pages)..where((t) => t.id.equals(pageId))).write(
        const PagesCompanion(isSynced: Value(true)),
      );
      return true;
    } catch (error) {
      debugPrint('[EditorRepository] Gagal sync konten ke Supabase: $error');
      return false;
    }
  }
}

final editorRepositoryProvider = Provider<EditorRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final supabase = SupabaseConfig.isConfigured ? Supabase.instance.client : null;
  return EditorRepository(db: db, supabase: supabase);
});
