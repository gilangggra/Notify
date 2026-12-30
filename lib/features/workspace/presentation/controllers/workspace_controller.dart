import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/synchro/data/synchro_repository.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/workspace/application/workspace_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

/// Tab navigasi utama di layar beranda mobile Notify (Synchro + AI + Settings).
enum WorkspaceTab {
  home,
  myTask,
  projects,
  settings,
}

class _MyTaskStatusFilterNotifier extends Notifier<SynchroTaskStatus?> {
  @override
  SynchroTaskStatus? build() => null;

  void select(SynchroTaskStatus? status) => state = status;
}

final myTaskStatusFilterProvider =
    NotifierProvider<_MyTaskStatusFilterNotifier, SynchroTaskStatus?>(
  _MyTaskStatusFilterNotifier.new,
);

class _SelectedProjectIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? projectId) => state = projectId;
}

final selectedProjectIdProvider =
    NotifierProvider<_SelectedProjectIdNotifier, String?>(
  _SelectedProjectIdNotifier.new,
);

class _ActiveWorkspaceTabNotifier extends Notifier<WorkspaceTab> {
  @override
  WorkspaceTab build() => WorkspaceTab.home;

  void select(WorkspaceTab tab) => state = tab;
}

final activeWorkspaceTabProvider =
    NotifierProvider<_ActiveWorkspaceTabNotifier, WorkspaceTab>(
  _ActiveWorkspaceTabNotifier.new,
);

/// Menentukan apakah tab Pages menampilkan daftar halaman (Apple Notes master list)
/// atau langsung membuka editor halaman aktif.
class _PagesShowingListNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void showList() => state = true;
  void showEditor() => state = false;
}

final pagesShowingListProvider =
    NotifierProvider<_PagesShowingListNotifier, bool>(
  _PagesShowingListNotifier.new,
);

/// State kata kunci pencarian halaman di sidebar/drawer.
class _SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) => state = query;
}

final workspaceSearchQueryProvider =
    NotifierProvider<_SearchQueryNotifier, String>(_SearchQueryNotifier.new);

/// State ID halaman yang sedang dipilih.
class _SelectedPageIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? pageId) => state = pageId;
}

final selectedPageIdProvider =
    NotifierProvider<_SelectedPageIdNotifier, String?>(
  _SelectedPageIdNotifier.new,
);

/// Provider halaman yang sedang aktif/terpilih berdasarkan [selectedPageIdProvider].
final selectedPageProvider = Provider<PageNode?>((ref) {
  final selectedId = ref.watch(selectedPageIdProvider);
  final pages = ref.watch(activePagesProvider).value;
  if (pages == null || pages.isEmpty) return null;

  if (selectedId != null) {
    for (final page in pages) {
      if (page.id == selectedId) return page;
    }
  }
  return pages.first;
});

/// Controller Riverpod untuk mengelola aksi CRUD dan sinkronisasi workspace/halaman.
class WorkspaceController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<PageNode?> createPage({
    String? parentId,
    String title = 'Untitled',
    String contentJson = '{}',
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final workspace = await ref.read(activeWorkspaceProvider.future);
      return ref.read(workspaceServiceProvider).createPage(
            workspaceId: workspace.id,
            parentId: parentId,
            title: title,
            contentJson: contentJson,
          );
    });
    if (!ref.mounted) return null;
    state = result.whenData((_) {});
    final created = result.value;
    if (created != null) {
      ref.read(selectedPageIdProvider.notifier).select(created.id);
    }
    return created;
  }

  Future<void> renamePage({
    required String pageId,
    required String title,
  }) async {
    await _runAction(
      () => ref.read(workspaceServiceProvider).renamePage(
            pageId: pageId,
            title: title,
          ),
    );
  }

  Future<void> moveToTrash(String pageId) async {
    await _runAction(
      () => ref.read(workspaceServiceProvider).moveToTrash(pageId),
    );
    if (ref.mounted && ref.read(selectedPageIdProvider) == pageId) {
      ref.read(selectedPageIdProvider.notifier).select(null);
    }
  }

  Future<void> restoreFromTrash(String pageId) async {
    await _runAction(
      () => ref.read(workspaceServiceProvider).restoreFromTrash(pageId),
    );
  }

  Future<void> deletePermanently(String pageId) async {
    await _runAction(
      () => ref.read(workspaceServiceProvider).deletePermanently(pageId),
    );
  }

  Future<void> sync() async {
    final ownerId = ref.read(currentOwnerIdProvider);
    await _runAction(() async {
      await ref.read(workspaceServiceProvider).sync(ownerId);
      final ws = ref.read(activeWorkspaceProvider).value;
      if (ws != null && ownerId != WorkspaceRepository.localGuestOwnerId) {
        await ref.read(synchroRepositoryProvider).syncWithCloud(ws.id);
      }
    });
  }

  Future<WorkspaceModel?> createWorkspace(String name) async {
    state = const AsyncLoading();
    final user = ref.read(currentUserProvider);
    final ownerId = ref.read(currentOwnerIdProvider);
    final result = await AsyncValue.guard(
      () => ref.read(workspaceServiceProvider).createWorkspace(
            ownerId: ownerId,
            ownerEmail: user?.email,
            name: name,
          ),
    );
    if (!ref.mounted) return null;
    state = result.whenData((_) {});
    final created = result.value;
    if (created != null) {
      switchWorkspace(created.id);
    }
    return created;
  }

  void switchWorkspace(String workspaceId) {
    ref.read(selectedWorkspaceIdProvider.notifier).select(workspaceId);
    ref.read(selectedPageIdProvider.notifier).select(null);
  }

  Future<void> renameWorkspace({
    required String workspaceId,
    required String name,
  }) async {
    await _runAction(
      () => ref.read(workspaceServiceProvider).renameWorkspace(
            workspaceId: workspaceId,
            name: name,
          ),
    );
  }

  Future<void> inviteMember({
    required String workspaceId,
    required String email,
    WorkspaceRole role = WorkspaceRole.editor,
  }) async {
    await _runAction(
      () => ref.read(workspaceServiceProvider).inviteMember(
            workspaceId: workspaceId,
            email: email,
            role: role,
          ),
    );
  }

  Future<void> updateMemberRole({
    required String memberId,
    required WorkspaceRole role,
  }) async {
    await _runAction(
      () => ref.read(workspaceServiceProvider).updateMemberRole(
            memberId: memberId,
            role: role,
          ),
    );
  }

  Future<void> removeMember(String memberId) async {
    await _runAction(
      () => ref.read(workspaceServiceProvider).removeMember(memberId),
    );
  }

  Future<PageNode?> togglePageSharing({
    required String pageId,
    required bool isPublic,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => ref.read(workspaceServiceProvider).setPagePublicSharing(
            pageId: pageId,
            isPublic: isPublic,
          ),
    );
    if (!ref.mounted) return null;
    state = result.whenData((_) {});
    return result.value;
  }

  Future<void> _runAction(Future<void> Function() action) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(action);
    if (!ref.mounted) return;
    state = result;
  }
}

final workspaceControllerProvider =
    AsyncNotifierProvider<WorkspaceController, void>(
  WorkspaceController.new,
);
