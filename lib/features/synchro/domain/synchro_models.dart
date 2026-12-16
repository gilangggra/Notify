/// Status alur kerja pada Proyek dan Tugas Synchro.
enum SynchroTaskStatus {
  todo('todo', 'To-do'),
  inProgress('in_progress', 'In Progress'),
  review('review', 'In Review'),
  done('done', 'Completed');

  const SynchroTaskStatus(this.value, this.label);
  final String value;
  final String label;

  static SynchroTaskStatus fromValue(String raw) {
    return values.firstWhere(
      (e) => e.value == raw,
      orElse: () => SynchroTaskStatus.todo,
    );
  }
}

/// Prioritas tugas/proyek bergaya Synchro.
enum SynchroPriority {
  normal('normal', 'Normal'),
  medium('medium', 'Medium'),
  urgent('urgent', 'Urgent');

  const SynchroPriority(this.value, this.label);
  final String value;
  final String label;

  static SynchroPriority fromValue(String raw) {
    return values.firstWhere(
      (e) => e.value == raw,
      orElse: () => SynchroPriority.medium,
    );
  }
}

/// Model Proyek Synchro yang tampil di Today Projects & Project Drawer.
class SynchroProjectModel {
  const SynchroProjectModel({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.description,
    required this.status,
    required this.priority,
    required this.progress,
    required this.tags,
    required this.assignees,
    required this.dueDate,
    required this.isFavorite,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String workspaceId;
  final String title;
  final String description;
  final SynchroTaskStatus status;
  final SynchroPriority priority;
  final int progress;
  final List<String> tags;
  final List<String> assignees;
  final DateTime dueDate;
  final bool isFavorite;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Model Tugas Synchro dengan metadata lengkap, jadwal slot waktu, dan lampiran.
class SynchroTaskModel {
  const SynchroTaskModel({
    required this.id,
    required this.workspaceId,
    this.projectId,
    required this.title,
    required this.description,
    required this.status,
    required this.priority,
    required this.progress,
    required this.tags,
    required this.assignees,
    required this.dueDate,
    this.timeSlot,
    this.attachmentName,
    this.attachmentSize,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String workspaceId;
  final String? projectId;
  final String title;
  final String description;
  final SynchroTaskStatus status;
  final SynchroPriority priority;
  final int progress;
  final List<String> tags;
  final List<String> assignees;
  final DateTime dueDate;
  final String? timeSlot;
  final String? attachmentName;
  final String? attachmentSize;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Model Jadwal Meeting Synchro untuk kartu Upcoming Meeting & Activity Map.
class SynchroMeetingModel {
  const SynchroMeetingModel({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.meetingDate,
    required this.timeRange,
    required this.participants,
    required this.attachmentCount,
    required this.createdAt,
  });

  final String id;
  final String workspaceId;
  final String title;
  final DateTime meetingDate;
  final String timeRange;
  final List<String> participants;
  final int attachmentCount;
  final DateTime createdAt;
}

/// Komentar diskusi pada Task/Project/Page lengkap dengan @mention, Like, dan lampiran.
class SynchroCommentModel {
  const SynchroCommentModel({
    required this.id,
    required this.workspaceId,
    required this.targetType,
    required this.targetId,
    this.parentCommentId,
    required this.authorName,
    required this.authorEmail,
    required this.content,
    this.attachmentName,
    this.attachmentSize,
    required this.likesCount,
    required this.isLiked,
    required this.createdAt,
  });

  final String id;
  final String workspaceId;
  final String targetType;
  final String targetId;
  final String? parentCommentId;
  final String authorName;
  final String authorEmail;
  final String content;
  final String? attachmentName;
  final String? attachmentSize;
  final int likesCount;
  final bool isLiked;
  final DateTime createdAt;
}

/// Log aktivitas & notifikasi @mention di Inbox/Activity Feed Synchro.
class SynchroActivityModel {
  const SynchroActivityModel({
    required this.id,
    required this.workspaceId,
    required this.actorName,
    required this.actionText,
    required this.targetTitle,
    required this.targetType,
    required this.targetId,
    required this.isMention,
    required this.createdAt,
  });

  final String id;
  final String workspaceId;
  final String actorName;
  final String actionText;
  final String targetTitle;
  final String targetType;
  final String targetId;
  final bool isMention;
  final DateTime createdAt;
}

/// Subtask per section (mis. 'Our Design Process') di halaman Detail Task.
class SynchroSubtaskModel {
  const SynchroSubtaskModel({
    required this.id,
    required this.taskId,
    required this.workspaceId,
    required this.sectionTitle,
    required this.title,
    required this.note,
    required this.isDone,
    required this.sortOrder,
    required this.createdAt,
  });

  final String id;
  final String taskId;
  final String workspaceId;
  final String sectionTitle;
  final String title;
  final String note;
  final bool isDone;
  final int sortOrder;
  final DateTime createdAt;
}

/// Lampiran file terpersisten pada Task/Project Synchro.
class SynchroAttachmentModel {
  const SynchroAttachmentModel({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.workspaceId,
    required this.fileName,
    required this.fileSize,
    this.filePath,
    required this.createdAt,
  });

  final String id;
  final String targetType;
  final String targetId;
  final String workspaceId;
  final String fileName;
  final String fileSize;
  final String? filePath;
  final DateTime createdAt;
}
