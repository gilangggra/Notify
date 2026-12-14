/// Peran anggota dalam workspace (RBAC).
enum WorkspaceRole {
  owner('owner', 'Owner'),
  admin('admin', 'Admin'),
  editor('editor', 'Editor'),
  viewer('viewer', 'Viewer');

  const WorkspaceRole(this.value, this.label);

  final String value;
  final String label;

  bool get canEdit =>
      this == WorkspaceRole.owner ||
      this == WorkspaceRole.admin ||
      this == WorkspaceRole.editor;

  bool get canManageMembers =>
      this == WorkspaceRole.owner || this == WorkspaceRole.admin;

  static WorkspaceRole fromValue(String raw) {
    for (final role in WorkspaceRole.values) {
      if (role.value == raw) return role;
    }
    return WorkspaceRole.viewer;
  }
}

/// Model domain untuk anggota sebuah workspace.
class WorkspaceMemberModel {
  const WorkspaceMemberModel({
    required this.id,
    required this.workspaceId,
    this.userId,
    required this.email,
    required this.role,
    required this.createdAt,
    this.isSynced = false,
  });

  final String id;
  final String workspaceId;
  final String? userId;
  final String email;
  final WorkspaceRole role;
  final DateTime createdAt;
  final bool isSynced;
}

/// Model domain untuk Workspace di Notify.
class WorkspaceModel {
  const WorkspaceModel({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.createdAt,
    this.isSynced = false,
  });

  final String id;
  final String ownerId;
  final String name;
  final DateTime createdAt;
  final bool isSynced;

  WorkspaceModel copyWith({
    String? id,
    String? ownerId,
    String? name,
    DateTime? createdAt,
    bool? isSynced,
  }) {
    return WorkspaceModel(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }
}

/// Model domain untuk halaman/catatan (mendukung nested pages via [parentId]).
class PageNode {
  const PageNode({
    required this.id,
    required this.workspaceId,
    this.parentId,
    required this.title,
    this.icon,
    this.contentJson = '{}',
    this.isArchived = false,
    this.isPublic = false,
    this.shareToken,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
  });

  final String id;
  final String workspaceId;
  final String? parentId;
  final String title;
  final String? icon;
  final String contentJson;
  final bool isArchived;
  final bool isPublic;
  final String? shareToken;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isSynced;

  PageNode copyWith({
    String? id,
    String? workspaceId,
    String? parentId,
    bool clearParentId = false,
    String? title,
    String? icon,
    String? contentJson,
    bool? isArchived,
    bool? isPublic,
    String? shareToken,
    bool clearShareToken = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isSynced,
  }) {
    return PageNode(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      parentId: clearParentId ? null : (parentId ?? this.parentId),
      title: title ?? this.title,
      icon: icon ?? this.icon,
      contentJson: contentJson ?? this.contentJson,
      isArchived: isArchived ?? this.isArchived,
      isPublic: isPublic ?? this.isPublic,
      shareToken: clearShareToken ? null : (shareToken ?? this.shareToken),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }
}

/// Node pohon halaman untuk rendering sidebar/drawer bertingkat.
class PageTreeEntry {
  const PageTreeEntry({
    required this.page,
    this.children = const [],
  });

  final PageNode page;
  final List<PageTreeEntry> children;
}
