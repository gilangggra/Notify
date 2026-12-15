import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/core/utils/portability_file_gateway.dart';
import 'package:notify/core/widgets/text_prompt_dialog.dart';
import 'package:notify/features/database/application/csv_portability_service.dart';
import 'package:notify/features/database/data/database_repository.dart';
import 'package:notify/features/database/domain/database_models.dart';
import 'package:notify/features/database/presentation/controllers/database_controller.dart';
import 'package:notify/features/editor/application/markdown_portability_service.dart';
import 'package:notify/features/workspace/data/workspace_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';
import 'package:notify/features/workspace/presentation/controllers/workspace_controller.dart';

String _sanitizeFileName(String raw, {required String fallback}) {
  final cleaned =
      raw.trim().replaceAll(RegExp(r'[\\/:*?"<>|]+'), '_').replaceAll(' ', '_');
  return cleaned.isEmpty ? fallback : cleaned;
}

String _stripExtension(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot <= 0) return fileName;
  return fileName.substring(0, dot);
}

void _showSnackBar(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _showScrollablePortabilitySheet({
  required BuildContext context,
  required String title,
  required List<Widget> Function(BuildContext sheetContext) buildChildren,
}) {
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
              title,
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            ...buildChildren(sheetContext),
          ],
        ),
      ),
    ),
  );
}

Future<void> _importMarkdownText({
  required BuildContext hostContext,
  required WidgetRef ref,
  required String rawMarkdown,
  String? fallbackTitle,
}) async {
  try {
    final parsed = ref.read(markdownPortabilityServiceProvider).parseMarkdown(
          rawMarkdown,
          fallbackTitle: fallbackTitle,
        );
    await ref.read(workspaceControllerProvider.notifier).createPage(
          title: parsed.title,
          contentJson: parsed.contentJson,
        );
    if (!hostContext.mounted) return;
    _showSnackBar(hostContext, 'Berhasil mengimpor "${parsed.title}"');
  } catch (error) {
    if (!hostContext.mounted) return;
    _showSnackBar(hostContext, 'Gagal mengimpor Markdown: $error');
  }
}

Future<void> _importCsvAsNewDatabase({
  required BuildContext hostContext,
  required WidgetRef ref,
  required String rawCsv,
  required String title,
}) async {
  try {
    final workspace = await ref.read(activeWorkspaceProvider.future);
    final created =
        await ref.read(csvPortabilityServiceProvider).importAsNewDatabase(
              workspaceId: workspace.id,
              title: title,
              rawCsv: rawCsv,
            );
    ref.read(selectedDatabaseIdProvider.notifier).select(created.id);
    if (!hostContext.mounted) return;
    _showSnackBar(hostContext, 'Database "${created.title}" berhasil diimpor');
  } catch (error) {
    if (!hostContext.mounted) return;
    _showSnackBar(hostContext, 'Gagal mengimpor CSV: $error');
  }
}

/// Sheet Export & Import Markdown untuk halaman aktif (atau import umum saat kosong).
Future<void> showPagePortabilitySheet({
  required BuildContext context,
  required WidgetRef ref,
  required PageNode? page,
  required bool canEdit,
}) async {
  final markdownService = ref.read(markdownPortabilityServiceProvider);
  final fileGateway = ref.read(portabilityFileGatewayProvider);

  await _showScrollablePortabilitySheet(
    context: context,
    title: 'Import & Export Markdown',
    buildChildren: (sheetContext) => [
      if (page != null) ...[
        ListTile(
          leading: const Icon(Icons.download_outlined),
          title: const Text('Export ke File (.md)'),
          subtitle: const Text('Simpan catatan ini sebagai file Markdown'),
          onTap: () async {
            Navigator.of(sheetContext).pop();
            try {
              final md = markdownService.exportContentJson(page.contentJson);
              final fileName =
                  '${_sanitizeFileName(page.title, fallback: 'notify_page')}.md';
              final savedPath = await fileGateway.saveTextFile(
                dialogTitle: 'Export Markdown',
                fileName: fileName,
                content: md,
              );
              if (savedPath != null && context.mounted) {
                _showSnackBar(context, 'Disimpan ke $fileName');
              }
            } catch (error) {
              if (context.mounted) {
                _showSnackBar(context, 'Gagal mengekspor: $error');
              }
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.copy_outlined),
          title: const Text('Salin Markdown'),
          subtitle: const Text('Salin isi halaman sebagai teks Markdown'),
          onTap: () async {
            Navigator.of(sheetContext).pop();
            final md = markdownService.exportContentJson(page.contentJson);
            await Clipboard.setData(ClipboardData(text: md));
            if (context.mounted) {
              _showSnackBar(context, 'Markdown disalin ke clipboard');
            }
          },
        ),
      ],
      if (canEdit) ...[
        if (page != null) const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.upload_file_outlined),
          title: const Text('Import File (.md)'),
          subtitle: const Text('Buat halaman baru dari file Markdown'),
          onTap: () async {
            Navigator.of(sheetContext).pop();
            try {
              final picked = await fileGateway.pickTextFile();
              if (picked == null || !context.mounted) return;
              await _importMarkdownText(
                hostContext: context,
                ref: ref,
                rawMarkdown: picked.content,
                fallbackTitle: _stripExtension(picked.name),
              );
            } catch (error) {
              if (context.mounted) {
                _showSnackBar(context, 'Gagal membaca file: $error');
              }
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.paste_outlined),
          title: const Text('Tempel Teks Markdown'),
          subtitle: const Text('Buat halaman baru dari teks Markdown'),
          onTap: () async {
            Navigator.of(sheetContext).pop();
            final text = await showTextPromptDialog(
              context: context,
              title: 'Import Markdown',
              labelText: 'Teks Markdown',
              hintText: '# Judul Catatan\n\nIsi catatan...',
              confirmLabel: 'Import',
              keyboardType: TextInputType.multiline,
              maxLines: 8,
              minLines: 4,
            );
            if (text != null && text.trim().isNotEmpty && context.mounted) {
              await _importMarkdownText(
                hostContext: context,
                ref: ref,
                rawMarkdown: text,
              );
            }
          },
        ),
      ],
    ],
  );
}

/// Sheet Export & Import CSV untuk database aktif.
Future<void> showDatabasePortabilitySheet({
  required BuildContext context,
  required WidgetRef ref,
  required DatabaseModel database,
  required bool canEdit,
}) async {
  final csvService = ref.read(csvPortabilityServiceProvider);
  final fileGateway = ref.read(portabilityFileGatewayProvider);

  await _showScrollablePortabilitySheet(
    context: context,
    title: 'Import & Export CSV',
    buildChildren: (sheetContext) => [
      ListTile(
        leading: const Icon(Icons.download_outlined),
        title: const Text('Export ke File (.csv)'),
        subtitle: const Text('Simpan seluruh baris tabel ke file CSV'),
        onTap: () async {
          Navigator.of(sheetContext).pop();
          try {
            final fields =
                await ref.read(databaseFieldsProvider(database.id).future);
            final rows =
                await ref.read(databaseRowsProvider(database.id).future);
            final csv = csvService.exportToCsv(fields: fields, rows: rows);
            final fileName =
                '${_sanitizeFileName(database.title, fallback: 'notify_db')}.csv';
            final savedPath = await fileGateway.saveTextFile(
              dialogTitle: 'Export CSV',
              fileName: fileName,
              content: csv,
            );
            if (savedPath != null && context.mounted) {
              _showSnackBar(context, 'Disimpan ke $fileName');
            }
          } catch (error) {
            if (context.mounted) {
              _showSnackBar(context, 'Gagal mengekspor CSV: $error');
            }
          }
        },
      ),
      ListTile(
        leading: const Icon(Icons.copy_outlined),
        title: const Text('Salin CSV'),
        subtitle: const Text('Salin data tabel sebagai teks CSV'),
        onTap: () async {
          Navigator.of(sheetContext).pop();
          final fields =
              await ref.read(databaseFieldsProvider(database.id).future);
          final rows = await ref.read(databaseRowsProvider(database.id).future);
          final csv = csvService.exportToCsv(fields: fields, rows: rows);
          await Clipboard.setData(ClipboardData(text: csv));
          if (context.mounted) {
            _showSnackBar(context, 'CSV disalin ke clipboard');
          }
        },
      ),
      if (canEdit) ...[
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.upload_file_outlined),
          title: const Text('Import File (.csv) ke Tabel Ini'),
          subtitle: const Text('Tambahkan baris dari file CSV'),
          onTap: () async {
            Navigator.of(sheetContext).pop();
            try {
              final picked = await fileGateway.pickTextFile();
              if (picked == null || !context.mounted) return;
              final fields =
                  await ref.read(databaseFieldsProvider(database.id).future);
              final count = await csvService.importIntoDatabase(
                databaseId: database.id,
                existingFields: fields,
                rawCsv: picked.content,
              );
              if (context.mounted) {
                _showSnackBar(context, 'Berhasil mengimpor $count baris');
              }
            } catch (error) {
              if (context.mounted) {
                _showSnackBar(context, 'Gagal mengimpor CSV: $error');
              }
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.paste_outlined),
          title: const Text('Tempel Teks CSV ke Tabel Ini'),
          subtitle: const Text('Tambahkan baris dari teks CSV'),
          onTap: () async {
            Navigator.of(sheetContext).pop();
            final rawCsv = await showTextPromptDialog(
              context: context,
              title: 'Import CSV',
              labelText: 'Data CSV',
              hintText: 'Nama,Status\nTugas 1,To Do',
              confirmLabel: 'Import',
              keyboardType: TextInputType.multiline,
              maxLines: 8,
              minLines: 4,
            );
            if (rawCsv == null || rawCsv.trim().isEmpty || !context.mounted) {
              return;
            }
            try {
              final fields =
                  await ref.read(databaseFieldsProvider(database.id).future);
              final count = await csvService.importIntoDatabase(
                databaseId: database.id,
                existingFields: fields,
                rawCsv: rawCsv,
              );
              if (context.mounted) {
                _showSnackBar(context, 'Berhasil mengimpor $count baris');
              }
            } catch (error) {
              if (context.mounted) {
                _showSnackBar(context, 'Gagal mengimpor CSV: $error');
              }
            }
          },
        ),
      ],
    ],
  );
}

/// Sheet Import cepat dari Drawer untuk membuat halaman `.md` atau database `.csv` baru.
Future<void> showWorkspaceImportSheet({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  final fileGateway = ref.read(portabilityFileGatewayProvider);

  await _showScrollablePortabilitySheet(
    context: context,
    title: 'Import ke Workspace',
    buildChildren: (sheetContext) => [
      ListTile(
        leading: const Icon(Icons.description_outlined),
        title: const Text('Import File Markdown (.md)'),
        subtitle: const Text('Buat halaman baru dari file .md'),
        onTap: () async {
          Navigator.of(sheetContext).pop();
          try {
            final picked = await fileGateway.pickTextFile();
            if (picked == null || !context.mounted) return;
            await _importMarkdownText(
              hostContext: context,
              ref: ref,
              rawMarkdown: picked.content,
              fallbackTitle: _stripExtension(picked.name),
            );
          } catch (error) {
            if (context.mounted) {
              _showSnackBar(context, 'Gagal membaca file: $error');
            }
          }
        },
      ),
      ListTile(
        leading: const Icon(Icons.paste_outlined),
        title: const Text('Tempel Teks Markdown'),
        subtitle: const Text('Buat halaman baru dari teks Markdown'),
        onTap: () async {
          Navigator.of(sheetContext).pop();
          final text = await showTextPromptDialog(
            context: context,
            title: 'Import Markdown',
            labelText: 'Teks Markdown',
            hintText: '# Judul Catatan\n\nIsi catatan...',
            confirmLabel: 'Import',
            keyboardType: TextInputType.multiline,
            maxLines: 8,
            minLines: 4,
          );
          if (text != null && text.trim().isNotEmpty && context.mounted) {
            await _importMarkdownText(
              hostContext: context,
              ref: ref,
              rawMarkdown: text,
            );
          }
        },
      ),
      ListTile(
        leading: const Icon(Icons.table_chart_outlined),
        title: const Text('Import File CSV (.csv)'),
        subtitle: const Text('Buat database baru dari file .csv'),
        onTap: () async {
          Navigator.of(sheetContext).pop();
          try {
            final picked = await fileGateway.pickTextFile();
            if (picked == null || !context.mounted) return;
            await _importCsvAsNewDatabase(
              hostContext: context,
              ref: ref,
              rawCsv: picked.content,
              title: _stripExtension(picked.name),
            );
          } catch (error) {
            if (context.mounted) {
              _showSnackBar(context, 'Gagal membaca file: $error');
            }
          }
        },
      ),
      ListTile(
        leading: const Icon(Icons.paste_outlined),
        title: const Text('Tempel CSV sebagai Database Baru'),
        subtitle: const Text('Tempel teks CSV untuk membuat tabel baru'),
        onTap: () async {
          Navigator.of(sheetContext).pop();
          final rawCsv = await showTextPromptDialog(
            context: context,
            title: 'Import CSV ke Database Baru',
            labelText: 'Data CSV',
            hintText: 'Produk,Harga,Lunas\nBuku,50000,true',
            confirmLabel: 'Import',
            keyboardType: TextInputType.multiline,
            maxLines: 8,
            minLines: 4,
          );
          if (rawCsv != null && rawCsv.trim().isNotEmpty && context.mounted) {
            await _importCsvAsNewDatabase(
              hostContext: context,
              ref: ref,
              rawCsv: rawCsv,
              title: 'Imported Database',
            );
          }
        },
      ),
    ],
  );
}
