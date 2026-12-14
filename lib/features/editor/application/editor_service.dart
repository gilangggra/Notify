import 'dart:convert';

import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/editor/data/editor_repository.dart';
import 'package:notify/features/editor/domain/editor_models.dart';

/// Service / UseCase untuk konversi dokumen AppFlowyEditor <-> JSON dan penyimpanan.
class EditorService {
  const EditorService(this._repository);

  final EditorRepository _repository;

  /// Membuat [EditorState] dari [contentJson] halaman, fallback ke dokumen kosong jika invalid.
  EditorState createEditorState(String contentJson) {
    final trimmed = contentJson.trim();
    if (trimmed.isEmpty || trimmed == '{}') {
      return EditorState.blank(withInitialText: true);
    }

    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic> && decoded.containsKey('document')) {
        return EditorState(document: Document.fromJson(decoded));
      }
    } catch (_) {
      // Fallback ke dokumen kosong jika JSON lama/rusak.
    }
    return EditorState.blank(withInitialText: true);
  }

  /// Mengubah isi [EditorState] menjadi string JSON untuk disimpan di Drift & Supabase.
  String serializeDocument(EditorState editorState) {
    return jsonEncode(editorState.document.toJson());
  }

  Future<bool> saveContent({
    required String pageId,
    required EditorState editorState,
  }) {
    return saveContentJson(
      pageId: pageId,
      contentJson: serializeDocument(editorState),
    );
  }

  /// Menyimpan JSON yang sudah diserialisasi (aman dipakai setelah editor di-dispose).
  Future<bool> saveContentJson({
    required String pageId,
    required String contentJson,
  }) {
    return _repository.savePageContent(
      pageId: pageId,
      contentJson: contentJson,
    );
  }

  Future<PageCommentModel> addComment({
    required String pageId,
    String? authorId,
    required String authorEmail,
    required String content,
  }) {
    if (content.trim().isEmpty) {
      throw const FormatException('Komentar tidak boleh kosong.');
    }
    return _repository.addComment(
      pageId: pageId,
      authorId: authorId,
      authorEmail: authorEmail,
      content: content,
    );
  }

  Future<void> toggleCommentResolved({
    required String commentId,
    required bool isResolved,
  }) {
    return _repository.toggleCommentResolved(
      commentId: commentId,
      isResolved: isResolved,
    );
  }

  Future<void> deleteComment(String commentId) {
    return _repository.deleteComment(commentId);
  }

  Future<PageVersionModel> createVersionSnapshot({
    required String pageId,
    required String title,
    required EditorState editorState,
    required String createdByEmail,
  }) {
    return _repository.createVersionSnapshot(
      pageId: pageId,
      title: title,
      contentJson: serializeDocument(editorState),
      createdByEmail: createdByEmail,
    );
  }

  Future<void> restoreVersion(PageVersionModel version) {
    return _repository.restoreVersion(version);
  }
}

final editorServiceProvider = Provider<EditorService>((ref) {
  final repository = ref.watch(editorRepositoryProvider);
  return EditorService(repository);
});
