import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/ai/data/workspace_qa_repository.dart';
import 'package:notify/features/ai/domain/workspace_qa_models.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

/// Service / UseCase untuk Tanya Jawab AI lintas catatan Workspace (RAG).
class WorkspaceQaService {
  const WorkspaceQaService(this._repository);

  final WorkspaceQaRepository _repository;

  bool get isConfigured => _repository.isConfigured;
  bool get isCloudIndexSupported => _repository.isCloudIndexSupported;

  Future<WorkspaceQaAnswer> ask({
    required String workspaceId,
    required String question,
    required List<PageNode> localPages,
  }) async {
    final cleanQuestion = question.trim();
    if (cleanQuestion.isEmpty) {
      throw const FormatException('Pertanyaan tidak boleh kosong.');
    }
    return _repository.ask(
      workspaceId: workspaceId,
      question: cleanQuestion,
      localPages: localPages,
    );
  }

  Future<int> indexWorkspace({
    required String workspaceId,
    required List<PageNode> pages,
  }) async {
    if (pages.isEmpty) {
      throw const FormatException('Belum ada halaman untuk diindeks.');
    }
    return _repository.indexWorkspace(
      workspaceId: workspaceId,
      pages: pages,
    );
  }
}

final workspaceQaServiceProvider = Provider<WorkspaceQaService>((ref) {
  return WorkspaceQaService(ref.watch(workspaceQaRepositoryProvider));
});
