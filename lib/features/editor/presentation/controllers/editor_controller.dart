import 'dart:async';

import 'package:appflowy_editor/appflowy_editor.dart' hide EditorService;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/editor/application/editor_service.dart';
import 'package:notify/features/editor/domain/editor_models.dart';

/// Controller Riverpod untuk mengelola status penyimpanan & auto-save editor.
class EditorController extends Notifier<EditorSyncStatus> {
  static const Duration debounce = Duration(milliseconds: 600);

  Timer? _debounceTimer;
  String? _pendingPageId;
  EditorState? _pendingEditorState;
  late EditorService _service;

  @override
  EditorSyncStatus build() {
    _service = ref.read(editorServiceProvider);
    ref.onDispose(() {
      _debounceTimer?.cancel();
    });
    return EditorSyncStatus.saved;
  }

  void setInitialStatus({required bool isSynced}) {
    state = isSynced ? EditorSyncStatus.saved : EditorSyncStatus.localOnly;
  }

  /// Apakah ada perubahan lokal tertunda yang belum di-flush untuk [pageId].
  bool hasPendingSaveFor(String pageId) => _pendingPageId == pageId;

  /// Menjadwalkan auto-save dengan debounce setelah user berhenti mengetik.
  void scheduleAutoSave({
    required String pageId,
    required EditorState editorState,
  }) {
    _pendingPageId = pageId;
    _pendingEditorState = editorState;
    _debounceTimer?.cancel();
    state = EditorSyncStatus.saving;

    _debounceTimer = Timer(debounce, () {
      unawaited(flush());
    });
  }

  /// Menyimpan perubahan tertunda SEKARANG (tanpa menunggu debounce).
  ///
  /// Dipanggil saat halaman ditutup atau aplikasi masuk background. Dokumen
  /// diserialisasi secara sinkron sebelum `await` pertama, sehingga aman
  /// memanggil `editorState.dispose()` segera setelahnya.
  Future<void> flush() async {
    _debounceTimer?.cancel();
    final pageId = _pendingPageId;
    final editorState = _pendingEditorState;
    if (pageId == null || editorState == null) return;

    _pendingPageId = null;
    _pendingEditorState = null;
    final contentJson = _service.serializeDocument(editorState);

    try {
      final synced = await _service.saveContentJson(
        pageId: pageId,
        contentJson: contentJson,
      );
      if (!ref.mounted) return;
      state = synced ? EditorSyncStatus.saved : EditorSyncStatus.localOnly;
    } catch (_) {
      if (!ref.mounted) return;
      state = EditorSyncStatus.error;
    }
  }

  Future<void> addComment({
    required String pageId,
    required String content,
  }) async {
    final user = ref.read(currentUserProvider);
    await _service.addComment(
      pageId: pageId,
      authorId: user?.id,
      authorEmail: user?.email ?? 'local@notify',
      content: content,
    );
  }

  Future<void> toggleCommentResolved({
    required String commentId,
    required bool isResolved,
  }) {
    return _service.toggleCommentResolved(
      commentId: commentId,
      isResolved: isResolved,
    );
  }

  Future<void> deleteComment(String commentId) {
    return _service.deleteComment(commentId);
  }

  Future<PageVersionModel> saveSnapshot({
    required String pageId,
    required String title,
    required EditorState editorState,
  }) {
    final user = ref.read(currentUserProvider);
    return _service.createVersionSnapshot(
      pageId: pageId,
      title: title,
      editorState: editorState,
      createdByEmail: user?.email ?? 'local@notify',
    );
  }

  Future<void> restoreVersion(PageVersionModel version) async {
    if (_pendingPageId == version.pageId) {
      _debounceTimer?.cancel();
      _pendingPageId = null;
      _pendingEditorState = null;
    }
    await _service.restoreVersion(version);
    if (!ref.mounted) return;
    state = EditorSyncStatus.saved;
  }
}

final editorControllerProvider =
    NotifierProvider<EditorController, EditorSyncStatus>(
  EditorController.new,
);
