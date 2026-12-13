import 'dart:async';

import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/editor/application/editor_service.dart';
import 'package:notify/features/editor/domain/editor_models.dart';

/// Controller Riverpod untuk mengelola status penyimpanan & auto-save editor.
class EditorController extends Notifier<EditorSyncStatus> {
  Timer? _debounceTimer;

  @override
  EditorSyncStatus build() {
    ref.onDispose(() {
      _debounceTimer?.cancel();
    });
    return EditorSyncStatus.saved;
  }

  void setInitialStatus({required bool isSynced}) {
    state = isSynced ? EditorSyncStatus.saved : EditorSyncStatus.localOnly;
  }

  /// Menjadwalkan auto-save dengan debounce ~600ms setelah user mengetik.
  void scheduleAutoSave({
    required String pageId,
    required EditorState editorState,
  }) {
    _debounceTimer?.cancel();
    state = EditorSyncStatus.saving;

    _debounceTimer = Timer(const Duration(milliseconds: 600), () {
      saveNow(pageId: pageId, editorState: editorState);
    });
  }

  Future<void> saveNow({
    required String pageId,
    required EditorState editorState,
  }) async {
    _debounceTimer?.cancel();
    try {
      final synced = await ref.read(editorServiceProvider).saveContent(
            pageId: pageId,
            editorState: editorState,
          );
      if (!ref.mounted) return;
      state = synced ? EditorSyncStatus.saved : EditorSyncStatus.localOnly;
    } catch (_) {
      if (!ref.mounted) return;
      state = EditorSyncStatus.error;
    }
  }
}

final editorControllerProvider =
    NotifierProvider<EditorController, EditorSyncStatus>(
  EditorController.new,
);
