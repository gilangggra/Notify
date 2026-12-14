/// Status sinkronisasi konten dokumen di editor.
enum EditorSyncStatus {
  saved,
  saving,
  localOnly,
  error,
}

/// Model komentar diskusi pada sebuah halaman.
class PageCommentModel {
  const PageCommentModel({
    required this.id,
    required this.pageId,
    this.authorId,
    required this.authorEmail,
    required this.content,
    this.isResolved = false,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
  });

  final String id;
  final String pageId;
  final String? authorId;
  final String authorEmail;
  final String content;
  final bool isResolved;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isSynced;
}

/// Model snapshot riwayat versi sebuah halaman.
class PageVersionModel {
  const PageVersionModel({
    required this.id,
    required this.pageId,
    required this.title,
    required this.contentJson,
    required this.createdByEmail,
    required this.createdAt,
    this.isSynced = false,
  });

  final String id;
  final String pageId;
  final String title;
  final String contentJson;
  final String createdByEmail;
  final DateTime createdAt;
  final bool isSynced;
}
