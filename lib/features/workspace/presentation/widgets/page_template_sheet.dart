import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/editor/application/markdown_portability_service.dart';
import 'package:notify/features/workspace/application/page_template_catalog.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';

/// Menampilkan bottom sheet pemilih Template Halaman untuk membuat halaman baru.
Future<void> showPageTemplatePickerSheet({
  required BuildContext context,
  required WidgetRef ref,
  String? parentId,
}) {
  final markdownService = ref.read(markdownPortabilityServiceProvider);

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Pilih Template Halaman',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            ...PageTemplateCatalog.templates.map(
              (template) => ListTile(
                leading: Icon(
                  template.icon,
                  color: Theme.of(sheetContext).colorScheme.primary,
                ),
                title: Text(template.name),
                subtitle: Text(template.description),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  final parsed = markdownService.parseMarkdown(
                    template.markdownContent,
                    fallbackTitle: template.defaultPageTitle,
                  );
                  await ref.read(workspaceControllerProvider.notifier).createPage(
                        parentId: parentId,
                        title: parsed.title,
                        contentJson: parsed.contentJson,
                      );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
