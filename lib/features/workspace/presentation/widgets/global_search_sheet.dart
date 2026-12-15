import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';

/// Mengambil teks polos dari `contentJson` dokumen AppFlowyEditor untuk pencarian konten.
String extractPlainTextFromContentJson(String contentJson) {
  if (contentJson.trim().isEmpty || contentJson == '{}') return '';
  try {
    final decoded = jsonDecode(contentJson);
    final buffer = StringBuffer();

    void visit(Object? node) {
      if (node is Map) {
        final insert = node['insert'];
        if (insert is String) {
          buffer.write(insert);
          buffer.write(' ');
        }
        for (final entry in node.entries) {
          if (entry.key == 'insert') continue;
          visit(entry.value);
        }
      } else if (node is List) {
        for (final item in node) {
          visit(item);
        }
      }
    }

    visit(decoded);
    return buffer.toString().trim();
  } catch (_) {
    return '';
  }
}

/// Menampilkan sheet Quick Jump / Pencarian Global lintas halaman (judul + isi) dan database.
Future<void> showGlobalSearchSheet({
  required BuildContext context,
  required WidgetRef ref,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _GlobalSearchSheet(hostRef: ref),
  );
}

class _GlobalSearchSheet extends ConsumerStatefulWidget {
  const _GlobalSearchSheet({required this.hostRef});

  final WidgetRef hostRef;

  @override
  ConsumerState<_GlobalSearchSheet> createState() => _GlobalSearchSheetState();
}

class _GlobalSearchSheetState extends ConsumerState<_GlobalSearchSheet> {
  final _queryController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pages = ref.watch(activePagesProvider).value ?? const <PageNode>[];
    final databases =
        ref.watch(workspaceDatabasesProvider).value ?? const <DatabaseModel>[];
    final favoriteIds = ref.watch(favoritePageIdsProvider);
    final q = _query.trim().toLowerCase();

    final matchingPages = pages.where((p) {
      if (q.isEmpty) return true;
      if (p.title.toLowerCase().contains(q)) return true;
      return extractPlainTextFromContentJson(p.contentJson)
          .toLowerCase()
          .contains(q);
    }).toList()
      ..sort((a, b) {
        final aFav = favoriteIds.contains(a.id) ? 0 : 1;
        final bFav = favoriteIds.contains(b.id) ? 0 : 1;
        return aFav.compareTo(bFav);
      });

    final matchingDatabases = databases.where((d) {
      if (q.isEmpty) return true;
      return d.title.toLowerCase().contains(q);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
        child: SizedBox(
          height: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pencarian Cepat',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _queryController,
                autofocus: true,
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  hintText: 'Cari halaman, isi catatan, atau database...',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: (matchingPages.isEmpty && matchingDatabases.isEmpty)
                    ? const Center(
                        child: Text('Tidak ada halaman atau database yang cocok.'),
                      )
                    : ListView(
                        children: [
                          if (matchingPages.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Halaman',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            ...matchingPages.map((page) {
                              final isFav = favoriteIds.contains(page.id);
                              final snippet =
                                  extractPlainTextFromContentJson(page.contentJson);
                              return ListTile(
                                dense: true,
                                leading: Icon(
                                  isFav
                                      ? Icons.star
                                      : Icons.description_outlined,
                                  color: isFav ? Colors.amber : null,
                                  size: 20,
                                ),
                                title: Text(
                                  page.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: snippet.isEmpty
                                    ? null
                                    : Text(
                                        snippet,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                onTap: () {
                                  widget.hostRef
                                      .read(selectedDatabaseIdProvider.notifier)
                                      .select(null);
                                  widget.hostRef
                                      .read(selectedPageIdProvider.notifier)
                                      .select(page.id);
                                  Navigator.of(context).pop();
                                },
                              );
                            }),
                          ],
                          if (matchingDatabases.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Database',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            ...matchingDatabases.map(
                              (db) => ListTile(
                                dense: true,
                                leading: const Icon(
                                  Icons.table_chart_outlined,
                                  size: 20,
                                ),
                                title: Text(
                                  db.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () {
                                  widget.hostRef
                                      .read(selectedDatabaseIdProvider.notifier)
                                      .select(db.id);
                                  Navigator.of(context).pop();
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
