import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

/// Service / UseCase untuk operasi workspace, tree halaman, dan pencarian.
class WorkspaceService {
  const WorkspaceService(this._repository);

  final WorkspaceRepository _repository;

  Future<PageNode> createPage({
    required String workspaceId,
    String? parentId,
    String title = 'Untitled',
    String? icon,
    String contentJson = '{}',
  }) {
    return _repository.createPage(
      workspaceId: workspaceId,
      parentId: parentId,
      title: title,
      icon: icon,
      contentJson: contentJson,
    );
  }

  Future<void> renamePage({
    required String pageId,
    required String title,
  }) {
    return _repository.renamePage(pageId: pageId, title: title);
  }

  Future<void> moveToTrash(String pageId) {
    return _repository.setPageArchived(pageId: pageId, isArchived: true);
  }

  Future<void> restoreFromTrash(String pageId) {
    return _repository.setPageArchived(pageId: pageId, isArchived: false);
  }

  Future<void> deletePermanently(String pageId) {
    return _repository.deletePagePermanently(pageId);
  }

  Future<void> sync(String ownerId) {
    return _repository.syncFromRemote(ownerId);
  }

  Future<WorkspaceModel> createWorkspace({
    required String ownerId,
    String? ownerEmail,
    required String name,
  }) {
    return _repository.createWorkspace(
      ownerId: ownerId,
      ownerEmail: ownerEmail,
      name: name,
    );
  }

  Future<void> renameWorkspace({
    required String workspaceId,
    required String name,
  }) {
    return _repository.renameWorkspace(workspaceId: workspaceId, name: name);
  }

  Future<WorkspaceMemberModel> inviteMember({
    required String workspaceId,
    required String email,
    WorkspaceRole role = WorkspaceRole.editor,
  }) {
    final cleanEmail = email.trim().toLowerCase();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(cleanEmail)) {
      throw const FormatException('Format email anggota tidak valid.');
    }
    return _repository.inviteMember(
      workspaceId: workspaceId,
      email: cleanEmail,
      role: role,
    );
  }

  Future<void> updateMemberRole({
    required String memberId,
    required WorkspaceRole role,
  }) {
    return _repository.updateMemberRole(memberId: memberId, role: role);
  }

  Future<void> removeMember(String memberId) {
    return _repository.removeMember(memberId);
  }

  Future<PageNode> setPagePublicSharing({
    required String pageId,
    required bool isPublic,
  }) {
    return _repository.setPagePublicSharing(
      pageId: pageId,
      isPublic: isPublic,
    );
  }

  String buildShareLink(String shareToken) =>
      'https://notify.app/shared/$shareToken';

  Future<PageNode?> fetchSharedPageByToken(String token) {
    return _repository.fetchSharedPageByToken(token);
  }

  /// Mengubah daftar halaman datar menjadi struktur pohon bertingkat.
  /// Dilengkapi deteksi siklus `parentId` agar tidak terjadi stack overflow.
  List<PageTreeEntry> buildPageTree(List<PageNode> pages) {
    final byParent = <String?, List<PageNode>>{};
    final validIds = pages.map((p) => p.id).toSet();

    for (final page in pages) {
      // Jika parentId tidak ditemukan (atau menunjuk diri sendiri), tampilkan di root.
      final parentKey = page.parentId != null &&
              page.parentId != page.id &&
              validIds.contains(page.parentId)
          ? page.parentId
          : null;
      byParent.putIfAbsent(parentKey, () => []).add(page);
    }

    final visited = <String>{};

    List<PageTreeEntry> buildChildren(String? parentId) {
      final children = byParent[parentId] ?? const [];
      final entries = <PageTreeEntry>[];
      for (final page in children) {
        if (!visited.add(page.id)) continue;
        entries.add(
          PageTreeEntry(
            page: page,
            children: buildChildren(page.id),
          ),
        );
      }
      return entries;
    }

    final roots = buildChildren(null);

    // Jika masih ada halaman yang terjebak siklus parentId, tampilkan di root.
    for (final page in pages) {
      if (!visited.add(page.id)) continue;
      roots.add(
        PageTreeEntry(
          page: page,
          children: buildChildren(page.id),
        ),
      );
    }

    return roots;
  }

  /// Filter halaman berdasarkan kata kunci pencarian judul.
  List<PageNode> searchPages(List<PageNode> pages, String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return pages;
    return pages
        .where((page) => page.title.toLowerCase().contains(normalized))
        .toList();
  }
}

final workspaceServiceProvider = Provider<WorkspaceService>((ref) {
  final repository = ref.watch(workspaceRepositoryProvider);
  return WorkspaceService(repository);
});
