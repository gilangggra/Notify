import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

/// Item pohon halaman rekursif untuk sidebar/drawer mobile.
class PageTreeTile extends StatefulWidget {
  const PageTreeTile({
    super.key,
    required this.entry,
    required this.selectedPageId,
    required this.onSelectPage,
    required this.onCreateSubPage,
    required this.onRenamePage,
    required this.onArchivePage,
    this.depth = 0,
  });

  final PageTreeEntry entry;
  final String? selectedPageId;
  final ValueChanged<PageNode> onSelectPage;
  final ValueChanged<PageNode> onCreateSubPage;
  final ValueChanged<PageNode> onRenamePage;
  final ValueChanged<PageNode> onArchivePage;
  final int depth;

  @override
  State<PageTreeTile> createState() => _PageTreeTileState();
}

class _PageTreeTileState extends State<PageTreeTile> {
  bool _isExpanded = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final page = widget.entry.page;
    final hasChildren = widget.entry.children.isNotEmpty;
    final isSelected = widget.selectedPageId == page.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(
            left: AppSpacing.sm + (widget.depth * 16.0),
            right: AppSpacing.xs,
            top: 2,
            bottom: 2,
          ),
          child: Material(
            color: isSelected
                ? theme.colorScheme.primaryContainer.withValues(alpha: 0.6)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              onTap: () => widget.onSelectPage(page),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    if (hasChildren)
                      IconButton(
                        tooltip: _isExpanded ? 'Tutup sub-halaman' : 'Buka sub-halaman',
                        onPressed: () {
                          setState(() => _isExpanded = !_isExpanded);
                        },
                        icon: Icon(
                          _isExpanded
                              ? Icons.expand_more
                              : Icons.chevron_right,
                          size: 20,
                        ),
                      )
                    else
                      const SizedBox(width: 16),
                    Icon(
                      Icons.description_outlined,
                      size: 18,
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        page.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected
                              ? theme.colorScheme.onPrimaryContainer
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tambah sub-halaman',
                      onPressed: () => widget.onCreateSubPage(page),
                      icon: const Icon(Icons.add, size: 18),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Opsi halaman',
                      onSelected: (value) {
                        if (value == 'rename') {
                          widget.onRenamePage(page);
                        } else if (value == 'trash') {
                          widget.onArchivePage(page);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: 'rename',
                          child: ListTile(
                            leading: Icon(Icons.edit_outlined),
                            title: Text('Ganti nama'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                        PopupMenuItem(
                          value: 'trash',
                          child: ListTile(
                            leading: Icon(Icons.delete_outline),
                            title: Text('Pindah ke Trash'),
                            contentPadding: EdgeInsets.zero,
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
        if (hasChildren && _isExpanded)
          ...widget.entry.children.map(
            (child) => PageTreeTile(
              entry: child,
              selectedPageId: widget.selectedPageId,
              onSelectPage: widget.onSelectPage,
              onCreateSubPage: widget.onCreateSubPage,
              onRenamePage: widget.onRenamePage,
              onArchivePage: widget.onArchivePage,
              depth: widget.depth + 1,
            ),
          ),
      ],
    );
  }
}
