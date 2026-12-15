/// Sumber halaman yang dikutip dalam jawaban Tanya Workspace (RAG).
class WorkspaceQaSource {
  const WorkspaceQaSource({
    required this.pageId,
    required this.pageTitle,
    required this.excerpt,
    this.similarity,
  });

  final String pageId;
  final String pageTitle;
  final String excerpt;
  final double? similarity;
}

/// Jawaban AI yang grounded pada isi halaman workspace beserta daftar sumbernya.
class WorkspaceQaAnswer {
  const WorkspaceQaAnswer({
    required this.answer,
    this.sources = const [],
  });

  final String answer;
  final List<WorkspaceQaSource> sources;
}
