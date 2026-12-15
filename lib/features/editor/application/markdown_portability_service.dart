import 'dart:convert';

import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Hasil parsing dokumen Markdown yang siap dibuat menjadi halaman baru.
class MarkdownImportResult {
  const MarkdownImportResult({
    required this.title,
    required this.contentJson,
  });

  final String title;
  final String contentJson;
}

/// Service konversi dua arah antara dokumen [AppFlowyEditor] dan Markdown (`.md`).
class MarkdownPortabilityService {
  const MarkdownPortabilityService();

  /// Mengekspor [Document] menjadi string Markdown standar.
  String exportDocument(Document document) {
    return documentToMarkdown(document).trimRight();
  }

  /// Mengekspor JSON dokumen tersimpan (`pages.contentJson`) menjadi Markdown.
  String exportContentJson(String contentJson) {
    final document = _decodeDocument(contentJson);
    return exportDocument(document);
  }

  /// Mengonversi teks Markdown menjadi [MarkdownImportResult] (`title` + `contentJson`).
  MarkdownImportResult parseMarkdown(
    String rawMarkdown, {
    String? fallbackTitle,
  }) {
    final normalized = rawMarkdown.replaceAll('\r\n', '\n').trim();
    if (normalized.isEmpty) {
      throw const FormatException('Konten Markdown tidak boleh kosong.');
    }

    var title = (fallbackTitle ?? '').trim();
    var body = normalized;

    final lines = normalized.split('\n');
    final firstNonEmptyIndex = lines.indexWhere((l) => l.trim().isNotEmpty);
    if (firstNonEmptyIndex != -1) {
      final firstLine = lines[firstNonEmptyIndex].trim();
      if (firstLine.startsWith('# ')) {
        final extracted = firstLine.substring(2).trim();
        if (title.isEmpty && extracted.isNotEmpty) {
          title = extracted;
        }
        final remaining = [...lines]..removeAt(firstNonEmptyIndex);
        body = remaining.join('\n').trim();
      }
    }

    if (title.isEmpty) {
      title = 'Imported Page';
    }

    final doc = body.isEmpty ? Document.blank() : markdownToDocument(body);
    if (doc.root.children.isEmpty) {
      doc.insert([0], [paragraphNode()]);
    }

    return MarkdownImportResult(
      title: title,
      contentJson: jsonEncode(doc.toJson()),
    );
  }

  Document _decodeDocument(String contentJson) {
    try {
      final decoded = jsonDecode(contentJson);
      if (decoded is Map<String, dynamic> && decoded['document'] != null) {
        return Document.fromJson(decoded);
      }
    } catch (_) {}
    return Document.blank(withInitialText: true);
  }
}

final markdownPortabilityServiceProvider =
    Provider<MarkdownPortabilityService>((ref) {
  return const MarkdownPortabilityService();
});
