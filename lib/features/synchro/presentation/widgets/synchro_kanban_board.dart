part of 'synchro_task_calendar_and_board.dart';

class _SynchroKanbanBoard extends ConsumerStatefulWidget {
  const _SynchroKanbanBoard({
    super.key,
    required this.tasks,
    required this.commentCounts,
    required this.attachmentCounts,
    required this.canEdit,
    required this.onTapTask,
    required this.onCreateTaskWithStatus,
  });

  final List<SynchroTaskModel> tasks;
  final Map<String, int> commentCounts;
  final Map<String, int> attachmentCounts;
  final bool canEdit;
  final ValueChanged<SynchroTaskModel> onTapTask;
  final ValueChanged<SynchroTaskStatus> onCreateTaskWithStatus;

  @override
  ConsumerState<_SynchroKanbanBoard> createState() => _SynchroKanbanBoardState();
}

enum _ColumnSortMode { newest, priority, dueDate }

class _SynchroKanbanBoardState extends ConsumerState<_SynchroKanbanBoard> {
  final Map<SynchroTaskStatus, _ColumnSortMode> _columnSorts = {};

  Map<SynchroTaskStatus, List<SynchroTaskModel>> _groupAndSortByStatus() {
    // 1-pass O(N) grouping ke 4 kolom Kanban (sebelumnya 4× full scan terpisah).
    final grouped = <SynchroTaskStatus, List<SynchroTaskModel>>{
      for (final status in SynchroTaskStatus.values) status: [],
    };
    for (final task in widget.tasks) {
      grouped[task.status]!.add(task);
    }
    for (final status in SynchroTaskStatus.values) {
      final list = grouped[status]!;
      final sortMode = _columnSorts[status] ?? _ColumnSortMode.newest;
      switch (sortMode) {
        case _ColumnSortMode.newest:
          break;
        case _ColumnSortMode.priority:
          list.sort((a, b) => b.priority.index.compareTo(a.priority.index));
        case _ColumnSortMode.dueDate:
          list.sort((a, b) => a.dueDate.compareTo(b.dueDate));
      }
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroBgLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
    final tasksByStatus = _groupAndSortByStatus();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final status in SynchroTaskStatus.values)
            _buildColumn(
              context: context,
              status: status,
              colTasks: tasksByStatus[status]!,
              cardBg: cardBg,
              softFill: softFill,
              borderColor: borderColor,
              mutedInk: mutedInk,
              isDark: isDark,
            ),
        ],
      ),
    );
  }

  Widget _buildColumn({
    required BuildContext context,
    required SynchroTaskStatus status,
    required List<SynchroTaskModel> colTasks,
    required Color cardBg,
    required Color softFill,
    required Color borderColor,
    required Color mutedInk,
    required bool isDark,
  }) {
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

    void moveTaskToStatus(SynchroTaskModel task, SynchroTaskStatus nextStatus) {
      if (task.status == nextStatus) return;
      HapticFeedback.mediumImpact();
      ref.read(synchroRepositoryProvider).updateTask(
            id: task.id,
            status: nextStatus,
            progress: nextStatus == SynchroTaskStatus.done ? 100 : task.progress,
            workspaceId: task.workspaceId,
            actorName: ref.read(synchroActorNameProvider),
            taskTitleForLog: task.title,
          );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('"${task.title}" dipindahkan ke ${nextStatus.label}.'),
            duration: const Duration(seconds: 2),
          ),
        );
    }

    return DragTarget<SynchroTaskModel>(
      onWillAcceptWithDetails: (details) =>
          widget.canEdit && details.data.status != status,
      onAcceptWithDetails: (details) => moveTaskToStatus(details.data, status),
      builder: (context, candidateData, _) {
        final isDropHover = candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 284,
          margin: const EdgeInsets.only(right: 12),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: softFill,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: isDropHover ? primaryInk : borderColor,
              width: isDropHover ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.drag_indicator_rounded,
                          size: 15,
                          color: mutedInk.withValues(alpha: 0.65),
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: SynchroStatusPill(
                            status: status,
                            compact: true,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: borderColor, width: 0.8),
                          ),
                          child: Text(
                            '${colTasks.length}',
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
                  PopupMenuButton<String>(
                    tooltip: 'Opsi kolom ${status.label}',
                    padding: EdgeInsets.zero,
                    onSelected: (value) {
                      if (value == 'add') {
                        widget.onCreateTaskWithStatus(status);
                      } else if (value == 'priority') {
                        setState(
                          () => _columnSorts[status] = _ColumnSortMode.priority,
                        );
                      } else if (value == 'due') {
                        setState(
                          () => _columnSorts[status] = _ColumnSortMode.dueDate,
                        );
                      } else if (value == 'newest') {
                        setState(
                          () => _columnSorts[status] = _ColumnSortMode.newest,
                        );
                      }
                    },
                    itemBuilder: (_) => [
                      if (widget.canEdit) ...[
                        PopupMenuItem(
                          value: 'add',
                          child: Text('Tambah ke ${status.label}'),
                        ),
                        const PopupMenuDivider(),
                      ],
                      const PopupMenuItem(
                        value: 'newest',
                        child: Text('Urutkan: Terbaru'),
                      ),
                      const PopupMenuItem(
                        value: 'priority',
                        child: Text('Urutkan: Prioritas Tertinggi'),
                      ),
                      const PopupMenuItem(
                        value: 'due',
                        child: Text('Urutkan: Deadline Terdekat'),
                      ),
                    ],
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: Icon(Icons.more_horiz, size: 18, color: mutedInk),
                    ),
                  ),
                  if (widget.canEdit) ...[
                    const SizedBox(width: 2),
                    IconButton(
                      tooltip: 'Tambah ke ${status.label}',
                      onPressed: () => widget.onCreateTaskWithStatus(status),
                      icon: Icon(Icons.add_rounded, size: 18, color: mutedInk),
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size(28, 28),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              if (colTasks.isEmpty)
                InkWell(
                  onTap: widget.canEdit
                      ? () => widget.onCreateTaskWithStatus(status)
                      : null,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 20,
                    ),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          isDropHover
                              ? Icons.move_to_inbox_rounded
                              : Icons.add_circle_outline_rounded,
                          size: 20,
                          color: isDropHover ? primaryInk : mutedInk,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isDropHover
                              ? 'Lepas untuk pindah ke ${status.label}'
                              : 'Belum ada tugas di ${status.label}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDropHover ? primaryInk : mutedInk,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                if (isDropHover) ...[
                  _DashedDropZonePlaceholder(
                    label: 'Lepas di ${status.label}',
                    borderColor: primaryInk,
                    fillColor: cardBg.withValues(alpha: 0.72),
                    textColor: primaryInk,
                  ),
                  const SizedBox(height: 10),
                ],
                for (final task in colTasks) ...[
                  Builder(
                    builder: (ctx) {
                      final cardWidget = _SynchroKanbanTaskCard(
                        task: task,
                        commentCount: widget.commentCounts[task.id] ?? 0,
                        attachmentCount:
                            (widget.attachmentCounts[task.id] ?? 0) +
                                (task.attachmentName != null ? 1 : 0),
                        canEdit: widget.canEdit,
                        onTap: () => widget.onTapTask(task),
                        onChangeStatus: (nextStatus) =>
                            moveTaskToStatus(task, nextStatus),
                        onDelete: () async {
                          final confirmed = await showSynchroConfirmDialog(
                            context: ctx,
                            title: 'Hapus Tugas?',
                            message:
                                'Tugas "${task.title}" akan dihapus secara permanen dari workspace.',
                          );
                          if (!confirmed) return;
                          await ref
                              .read(synchroRepositoryProvider)
                              .deleteTask(task.id);
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text('Tugas "${task.title}" dihapus.'),
                              ),
                            );
                          }
                        },
                      );
                      if (!widget.canEdit) return cardWidget;
                      return LongPressDraggable<SynchroTaskModel>(
                        data: task,
                        feedback: Material(
                          color: Colors.transparent,
                          child: Transform.rotate(
                            angle: -0.032,
                            child: Container(
                              width: 262,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: AppShadows.modal(isDark),
                              ),
                              child: cardWidget,
                            ),
                          ),
                        ),
                        childWhenDragging: Opacity(
                          opacity: 0.3,
                          child: cardWidget,
                        ),
                        child: cardWidget,
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _SynchroKanbanTaskCard extends StatefulWidget {
  const _SynchroKanbanTaskCard({
    required this.task,
    required this.commentCount,
    required this.attachmentCount,
    required this.canEdit,
    required this.onTap,
    required this.onChangeStatus,
    required this.onDelete,
  });

  final SynchroTaskModel task;
  final int commentCount;
  final int attachmentCount;
  final bool canEdit;
  final VoidCallback onTap;
  final ValueChanged<SynchroTaskStatus> onChangeStatus;
  final VoidCallback onDelete;

  @override
  State<_SynchroKanbanTaskCard> createState() => _SynchroKanbanTaskCardState();
}

class _SynchroKanbanTaskCardState extends State<_SynchroKanbanTaskCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg =
        isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final trackColor = isDark
        ? AppPalette.synchroBarTrackDark
        : AppPalette.synchroBarTrackLight;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;

    final task = widget.task;
    final subtitle = task.description.trim().isNotEmpty
        ? task.description.trim()
        : (task.tags.isNotEmpty ? task.tags.first : 'Create Wireframe');
    final barColor =
        synchroProgressColor(task.progress, task.status, isDark: isDark);

    return GestureDetector(
      excludeFromSemantics: true,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 110),
        child: Material(
          color: AppPalette.elevatedCard(isDark),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: borderColor, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.canEdit)
                        PopupMenuButton<String>(
                          tooltip: 'Menu tugas',
                          icon: Icon(
                            Icons.more_horiz,
                            size: 18,
                            color: mutedInk,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          onSelected: (value) {
                            if (value == 'delete') {
                              widget.onDelete();
                              return;
                            }
                            final matched = SynchroTaskStatus.values
                                .where((s) => s.value == value)
                                .firstOrNull;
                            if (matched != null) {
                              widget.onChangeStatus(matched);
                            }
                          },
                          itemBuilder: (_) => [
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
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      SynchroPriorityBarsIcon(priority: task.priority),
                      const SizedBox(width: 6),
                      Container(
                        height: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: borderColor, width: 1),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          formatSynchroDueDate(task.dueDate),
                          style: TextStyle(
                            color: mutedInk,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Divider(height: 1, thickness: 1, color: borderColor),
                  const SizedBox(height: 10),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: primaryInk,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      height: 4.5,
                      width: double.infinity,
                      color: trackColor,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(
                            begin: 0,
                            end: (task.progress.clamp(0, 100)) / 100.0,
                          ),
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                          builder: (_, factor, _) => FractionallySizedBox(
                            widthFactor: factor,
                            child: Container(
                              decoration: BoxDecoration(
                                color: barColor,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        'Progress : ',
                        style: TextStyle(
                          color: mutedInk,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        '${task.progress}%',
                        style: TextStyle(
                          color: primaryInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SynchroAvatarStack(
                        names: task.assignees,
                        size: 22,
                        maxVisible: 3,
                      ),
                      const Spacer(),
                      Icon(
                        Icons.sms_outlined,
                        size: 14,
                        color: mutedInk,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${widget.commentCount}',
                        style: TextStyle(
                          color: primaryInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(
                        Icons.link_rounded,
                        size: 14.5,
                        color: mutedInk,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${widget.attachmentCount}',
                        style: TextStyle(
                          color: primaryInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedDropZonePlaceholder extends StatelessWidget {
  const _DashedDropZonePlaceholder({
    required this.label,
    required this.borderColor,
    required this.fillColor,
    required this.textColor,
  });

  final String label;
  final Color borderColor;
  final Color fillColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedRRectPainter(
        color: borderColor.withValues(alpha: 0.55),
        radius: 12,
      ),
      child: Container(
        height: 76,
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_circle_outline_rounded, size: 17, color: textColor),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: textColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0.7, 0.7, size.width - 1.4, size.height - 1.4),
          Radius.circular(radius),
        ),
      );

    for (final metric in path.computeMetrics()) {
      double dist = 0;
      while (dist < metric.length) {
        final end = (dist + 6).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(dist, end), paint);
        dist += 10;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.radius != radius;
  }
}
