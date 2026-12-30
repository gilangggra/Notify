part of 'synchro_task_calendar_and_board.dart';

/// Tampilan Spreadsheet Synchro sesuai referensi video:
/// dikelompokkan per Status (In Progress, In Review, To-do, Completed),
/// memiliki checkbox `Mark All`, sub-grup Section/Tag (Wireframing, Hi-Fi Design, dll.),
/// chip Assignee pastel yang dapat dihapus/ditambah, Due Date & Priority interaktif,
/// serta aksi `+ Add Section`.
class _SynchroSpreadsheetView extends ConsumerStatefulWidget {
  const _SynchroSpreadsheetView({
    super.key,
    required this.tasks,
    required this.canEdit,
    required this.onTapTask,
    required this.onCreateTaskWithStatus,
    this.onCreateTaskInSection,
  });

  final List<SynchroTaskModel> tasks;
  final bool canEdit;
  final ValueChanged<SynchroTaskModel> onTapTask;
  final ValueChanged<SynchroTaskStatus> onCreateTaskWithStatus;
  final void Function(SynchroTaskStatus status, String sectionTag)?
      onCreateTaskInSection;

  @override
  ConsumerState<_SynchroSpreadsheetView> createState() =>
      _SynchroSpreadsheetViewState();
}

class _SynchroSpreadsheetViewState
    extends ConsumerState<_SynchroSpreadsheetView> {
  final Set<SynchroTaskStatus> _collapsedStatuses = {};
  final Map<SynchroTaskStatus, bool> _titleAscending = {};

  static const _displayOrder = [
    SynchroTaskStatus.inProgress,
    SynchroTaskStatus.review,
    SynchroTaskStatus.todo,
    SynchroTaskStatus.done,
  ];

  Future<void> _toggleTaskDone(SynchroTaskModel task, String actorName) async {
    if (!widget.canEdit) return;
    HapticFeedback.selectionClick();
    final isDone = task.status == SynchroTaskStatus.done;
    final nextStatus =
        isDone ? SynchroTaskStatus.inProgress : SynchroTaskStatus.done;
    final nextProgress = isDone
        ? (task.progress >= 100 ? 50 : task.progress)
        : 100;
    await ref.read(synchroRepositoryProvider).updateTask(
          id: task.id,
          status: nextStatus,
          progress: nextProgress,
          workspaceId: task.workspaceId,
          actorName: actorName,
          taskTitleForLog: task.title,
        );
  }

  Future<void> _toggleMarkAll(
    List<SynchroTaskModel> groupTasks,
    bool allDone,
    String actorName,
  ) async {
    if (!widget.canEdit || groupTasks.isEmpty) return;
    HapticFeedback.mediumImpact();
    final repo = ref.read(synchroRepositoryProvider);
    final nextStatus =
        allDone ? SynchroTaskStatus.inProgress : SynchroTaskStatus.done;
    for (final task in groupTasks) {
      await repo.updateTask(
        id: task.id,
        status: nextStatus,
        progress: allDone
            ? (task.progress >= 100 ? 50 : task.progress)
            : 100,
        workspaceId: task.workspaceId,
        actorName: actorName,
        taskTitleForLog: task.title,
      );
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            allDone
                ? '${groupTasks.length} tugas dikembalikan ke In Progress.'
                : '${groupTasks.length} tugas ditandai selesai.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _handleAddSection(
    BuildContext context,
    SynchroTaskStatus status,
  ) async {
    if (!widget.canEdit) return;
    final sectionName = await showTextPromptDialog(
      context: context,
      title: 'Tambah Section',
      labelText: 'Nama section',
      hintText: 'Contoh: Wireframing, Hi-Fi Design, QA',
      confirmLabel: 'Lanjutkan',
    );
    if (sectionName == null || sectionName.trim().isEmpty || !mounted) return;
    final trimmed = sectionName.trim();
    if (widget.onCreateTaskInSection != null) {
      widget.onCreateTaskInSection!(status, trimmed);
    } else {
      widget.onCreateTaskWithStatus(status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroSoftFillLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

    if (widget.tasks.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: borderColor),
        ),
        child: Center(
          child: Text(
            'Belum ada tugas untuk ditampilkan di Spreadsheet.',
            style: TextStyle(color: mutedInk),
          ),
        ),
      );
    }

    final actorName = ref.read(synchroActorNameProvider);
    final members =
        ref.watch(activeWorkspaceMembersProvider).value ?? const [];
    final candidateAssignees = <String>{
      actorName,
      for (final m in members) m.email.split('@').first,
      'Kiara Laras',
      'Joe Tesla',
      'Tania',
    }.toList();

    final groupedByStatus = <SynchroTaskStatus, List<SynchroTaskModel>>{};
    for (final task in widget.tasks) {
      groupedByStatus.putIfAbsent(task.status, () => []).add(task);
    }

    final activeStatuses = _displayOrder
        .where((s) => (groupedByStatus[s]?.isNotEmpty ?? false))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < activeStatuses.length; i++) ...[
          _buildStatusGroupCard(
            context: context,
            status: activeStatuses[i],
            rawTasks: groupedByStatus[activeStatuses[i]]!,
            actorName: actorName,
            candidateAssignees: candidateAssignees,
            isDark: isDark,
            cardBg: cardBg,
            softFill: softFill,
            borderColor: borderColor,
            primaryInk: primaryInk,
            mutedInk: mutedInk,
          ),
          if (i < activeStatuses.length - 1) const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _buildStatusGroupCard({
    required BuildContext context,
    required SynchroTaskStatus status,
    required List<SynchroTaskModel> rawTasks,
    required String actorName,
    required List<String> candidateAssignees,
    required bool isDark,
    required Color cardBg,
    required Color softFill,
    required Color borderColor,
    required Color primaryInk,
    required Color mutedInk,
  }) {
    final isCollapsed = _collapsedStatuses.contains(status);
    final sortAsc = _titleAscending[status];
    final tasks = [...rawTasks];
    if (sortAsc != null) {
      tasks.sort((a, b) {
        final cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        return sortAsc ? cmp : -cmp;
      });
    }

    // Sub-grouping berdasarkan tag pertama (mis. Wireframing, Hi-Fi Design, Dashboard)
    final sectionMap = <String, List<SynchroTaskModel>>{};
    for (final task in tasks) {
      final sectionName =
          task.tags.isNotEmpty && task.tags.first.trim().isNotEmpty
              ? task.tags.first.trim()
              : 'General';
      sectionMap.putIfAbsent(sectionName, () => []).add(task);
    }

    final allDone = tasks.every((t) => t.status == SynchroTaskStatus.done);
    const colTaskW = 240.0;
    const colDescW = 200.0;
    const colAssigneeW = 196.0;
    const colDueW = 114.0;
    const colPrioW = 98.0;
    const colActW = 44.0;
    const tableW =
        colTaskW + colDescW + colAssigneeW + colDueW + colPrioW + colActW;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header status pill + Mark All checkbox
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cardBg,
              border: Border(
                bottom: BorderSide(color: borderColor, width: 1),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: SynchroStatusPill(status: status, compact: true),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: softFill,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: borderColor, width: 0.8),
                        ),
                        child: Text(
                          '${tasks.length}',
                          style: TextStyle(
                            color: primaryInk,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  checked: allDone,
                  button: widget.canEdit,
                  label: 'Tandai semua tugas ${status.label}',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: widget.canEdit
                        ? () => _toggleMarkAll(tasks, allDone, actorName)
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _SynchroCheckSquare(
                            checked: allDone,
                            isDark: isDark,
                            primaryInk: primaryInk,
                            borderColor: borderColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Mark All',
                            style: TextStyle(
                              color: primaryInk,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Tabel horizontal scrollable
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: SizedBox(
              width: tableW,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Baris kolom header tabel
                  Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: softFill.withValues(alpha: 0.65),
                      border: Border(
                        bottom: BorderSide(color: borderColor, width: 1),
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: colTaskW,
                          child: Row(
                            children: [
                              Tooltip(
                                message: isCollapsed
                                    ? 'Tampilkan grup ${status.label}'
                                    : 'Ciutkan grup ${status.label}',
                                child: Semantics(
                                  button: true,
                                  label: isCollapsed
                                      ? 'Tampilkan grup ${status.label}'
                                      : 'Ciutkan grup ${status.label}',
                                  child: InkWell(
                                    onTap: () => setState(() {
                                      if (isCollapsed) {
                                        _collapsedStatuses.remove(status);
                                      } else {
                                        _collapsedStatuses.add(status);
                                      }
                                    }),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 6,
                                      ),
                                      child: Icon(
                                        isCollapsed
                                            ? Icons.keyboard_arrow_right_rounded
                                            : Icons.keyboard_arrow_down_rounded,
                                        size: 16,
                                        color: mutedInk,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  onTap: () => setState(() {
                                    _titleAscending[status] =
                                        !(sortAsc ?? false);
                                  }),
                                  child: Row(
                                    children: [
                                      Text(
                                        'Task Name',
                                        style: TextStyle(
                                          color: mutedInk,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      if (sortAsc != null) ...[
                                        const SizedBox(width: 4),
                                        Icon(
                                          sortAsc
                                              ? Icons.arrow_upward_rounded
                                              : Icons.arrow_downward_rounded,
                                          size: 13,
                                          color: mutedInk,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _headerCell('Description', colDescW, borderColor, mutedInk),
                        _headerCell('Assignee', colAssigneeW, borderColor, mutedInk),
                        _headerCell('Due Date', colDueW, borderColor, mutedInk),
                        _headerCell('Priority', colPrioW, borderColor, mutedInk),
                        Container(
                          width: colActW,
                          height: 38,
                          decoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(color: borderColor, width: 0.8),
                            ),
                          ),
                          child: widget.canEdit
                              ? IconButton(
                                  tooltip: 'Tambah ke ${status.label}',
                                  padding: EdgeInsets.zero,
                                  onPressed: () =>
                                      widget.onCreateTaskWithStatus(status),
                                  icon: Icon(
                                    Icons.add_rounded,
                                    size: 17,
                                    color: mutedInk,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),

                  // Section groups + task rows
                  if (!isCollapsed)
                    for (final entry in sectionMap.entries) ...[
                      // Sub-section header (e.g. Wireframing, Hi-Fi Design)
                      Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: softFill.withValues(alpha: 0.35),
                          border: Border(
                            bottom: BorderSide(
                              color: borderColor.withValues(alpha: 0.8),
                              width: 0.8,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.drag_indicator_rounded,
                              size: 14,
                              color: mutedInk.withValues(alpha: 0.7),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              entry.key,
                              style: TextStyle(
                                color: primaryInk,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '(${entry.value.length})',
                              style: TextStyle(
                                color: mutedInk,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final task in entry.value)
                        _buildTaskRow(
                          context: context,
                          task: task,
                          actorName: actorName,
                          candidateAssignees: candidateAssignees,
                          isDark: isDark,
                          softFill: softFill,
                          borderColor: borderColor,
                          primaryInk: primaryInk,
                          mutedInk: mutedInk,
                          colTaskW: colTaskW,
                          colDescW: colDescW,
                          colAssigneeW: colAssigneeW,
                          colDueW: colDueW,
                          colPrioW: colPrioW,
                          colActW: colActW,
                        ),
                    ],
                ],
              ),
            ),
          ),

          // Footer: + Add Section
          if (widget.canEdit)
            InkWell(
              onTap: () => _handleAddSection(context, status),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: borderColor.withValues(alpha: 0.85),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.add_rounded, size: 15, color: mutedInk),
                    const SizedBox(width: 6),
                    Text(
                      'Add Section',
                      style: TextStyle(
                        color: mutedInk,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _headerCell(
    String label,
    double width,
    Color borderColor,
    Color mutedInk,
  ) {
    return Container(
      width: width,
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: borderColor, width: 0.8)),
      ),
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        style: TextStyle(
          color: mutedInk,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildTaskRow({
    required BuildContext context,
    required SynchroTaskModel task,
    required String actorName,
    required List<String> candidateAssignees,
    required bool isDark,
    required Color softFill,
    required Color borderColor,
    required Color primaryInk,
    required Color mutedInk,
    required double colTaskW,
    required double colDescW,
    required double colAssigneeW,
    required double colDueW,
    required double colPrioW,
    required double colActW,
  }) {
    final isDone = task.status == SynchroTaskStatus.done;

    return Container(
      constraints: const BoxConstraints(minHeight: 46),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: borderColor.withValues(alpha: 0.75),
            width: 0.8,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. Task Name + Checkbox
          SizedBox(
            width: colTaskW,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                children: [
                  Semantics(
                    checked: isDone,
                    button: widget.canEdit,
                    label: 'Tandai selesai ${task.title}',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _toggleTaskDone(task, actorName),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: _SynchroCheckSquare(
                          checked: isDone,
                          isDark: isDark,
                          primaryInk: primaryInk,
                          borderColor: borderColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: InkWell(
                      onTap: () => widget.onTapTask(task),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isDone ? mutedInk : primaryInk,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            decoration: isDone
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 2. Description
          Container(
            width: colDescW,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: borderColor, width: 0.8)),
            ),
            child: InkWell(
              onTap: () => widget.onTapTask(task),
              child: Text(
                task.description.trim().isNotEmpty
                    ? task.description.trim()
                    : '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: mutedInk,
                  fontSize: 12,
                ),
              ),
            ),
          ),

          // 3. Assignee pastel chips + (+)
          Container(
            width: colAssigneeW,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: borderColor, width: 0.8)),
            ),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final name in task.assignees.take(2))
                  _SpreadsheetAssigneeChip(
                    name: name,
                    isDark: isDark,
                    onRemove: widget.canEdit && task.assignees.length > 1
                        ? () {
                            final next = [...task.assignees]..remove(name);
                            ref.read(synchroRepositoryProvider).updateTask(
                                  id: task.id,
                                  assignees: next,
                                );
                          }
                        : null,
                  ),
                if (task.assignees.length > 2)
                  Text(
                    '+${task.assignees.length - 2}',
                    style: TextStyle(
                      color: mutedInk,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (widget.canEdit)
                  PopupMenuButton<String>(
                    tooltip: 'Tambah Assignee',
                    padding: EdgeInsets.zero,
                    onSelected: (name) {
                      if (task.assignees.contains(name)) return;
                      ref.read(synchroRepositoryProvider).updateTask(
                            id: task.id,
                            assignees: [...task.assignees, name],
                          );
                    },
                    itemBuilder: (_) => [
                      for (final c in candidateAssignees)
                        PopupMenuItem(value: c, child: Text(c)),
                    ],
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: softFill,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: borderColor, width: 0.8),
                      ),
                      child: Icon(Icons.add_rounded, size: 15, color: mutedInk),
                    ),
                  ),
              ],
            ),
          ),

          // 4. Due Date
          Container(
            width: colDueW,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: borderColor, width: 0.8)),
            ),
            child: InkWell(
              onTap: widget.canEdit
                  ? () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: task.dueDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        await ref
                            .read(synchroRepositoryProvider)
                            .updateTask(id: task.id, dueDate: picked);
                      }
                    }
                  : null,
              child: Text(
                formatSynchroDueDate(task.dueDate),
                style: TextStyle(
                  color: primaryInk,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),

          // 5. Priority
          Container(
            width: colPrioW,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: borderColor, width: 0.8)),
            ),
            alignment: Alignment.centerLeft,
            child: widget.canEdit
                ? PopupMenuButton<SynchroPriority>(
                    tooltip: 'Ubah prioritas',
                    onSelected: (p) {
                      ref.read(synchroRepositoryProvider).updateTask(
                            id: task.id,
                            priority: p,
                          );
                    },
                    itemBuilder: (_) => [
                      for (final p in SynchroPriority.values)
                        PopupMenuItem(
                          value: p,
                          child: SynchroPriorityPill(
                            priority: p,
                            compact: true,
                          ),
                        ),
                    ],
                    child: SynchroPriorityPill(
                      priority: task.priority,
                      compact: true,
                    ),
                  )
                : SynchroPriorityPill(priority: task.priority, compact: true),
          ),

          // 6. Row Actions (...)
          Container(
            width: colActW,
            height: 46,
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: borderColor, width: 0.8)),
            ),
            alignment: Alignment.center,
            child: PopupMenuButton<String>(
              tooltip: 'Opsi tugas',
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_horiz, size: 17, color: mutedInk),
              onSelected: (value) async {
                if (value == 'open') {
                  widget.onTapTask(task);
                } else if (value == 'delete' && widget.canEdit) {
                  final confirmed = await showSynchroConfirmDialog(
                    context: context,
                    title: 'Hapus Tugas?',
                    message:
                        'Tugas "${task.title}" akan dihapus secara permanen dari workspace.',
                  );
                  if (!confirmed) return;
                  await ref
                      .read(synchroRepositoryProvider)
                      .deleteTask(task.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Tugas "${task.title}" dihapus.'),
                      ),
                    );
                  }
                } else if (widget.canEdit) {
                  final next = SynchroTaskStatus.values
                      .where((s) => s.value == value)
                      .firstOrNull;
                  if (next != null) {
                    ref.read(synchroRepositoryProvider).updateTask(
                          id: task.id,
                          status: next,
                          progress: next == SynchroTaskStatus.done
                              ? 100
                              : task.progress,
                          workspaceId: task.workspaceId,
                          actorName: actorName,
                          taskTitleForLog: task.title,
                        );
                  }
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'open', child: Text('Buka Detail')),
                if (widget.canEdit) ...[
                  const PopupMenuDivider(),
                  for (final s in SynchroTaskStatus.values)
                    PopupMenuItem(
                      value: s.value,
                      child: Text('Pindah ke ${s.label}'),
                    ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Hapus Tugas'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SynchroCheckSquare extends StatelessWidget {
  const _SynchroCheckSquare({
    required this.checked,
    required this.isDark,
    required this.primaryInk,
    required this.borderColor,
  });

  final bool checked;
  final bool isDark;
  final Color primaryInk;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 17,
      height: 17,
      decoration: BoxDecoration(
        color: checked ? primaryInk : Colors.transparent,
        borderRadius: BorderRadius.circular(4.5),
        border: Border.all(
          color: checked ? primaryInk : borderColor,
          width: 1.4,
        ),
      ),
      child: checked
          ? Icon(
              Icons.check_rounded,
              size: 12,
              color: isDark ? AppPalette.synchroBlack : Colors.white,
            )
          : null,
    );
  }
}

class _SpreadsheetAssigneeChip extends StatelessWidget {
  const _SpreadsheetAssigneeChip({
    required this.name,
    required this.isDark,
    this.onRemove,
  });

  final String name;
  final bool isDark;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = synchroAssigneeChipColors(name, isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 82),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.fg,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 3),
            Semantics(
              button: true,
              label: 'Hapus $name',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.close_rounded, size: 12, color: palette.fg),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
