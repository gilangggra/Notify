import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/features/ai/data/ai_repository.dart';
import 'package:notify/features/ai/domain/ai_models.dart';
import 'package:notify/features/ai/domain/workspace_qa_models.dart';
import 'package:notify/features/auth/data/auth_repository.dart';
import 'package:notify/features/workspace/domain/workspace_models.dart';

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

/// Kontrak gateway RAG lintas halaman workspace.
abstract class WorkspaceQaGateway {
  bool get isConfigured;
  bool get isCloudIndexSupported;

  Future<WorkspaceQaAnswer> ask({
    required String workspaceId,
    required String question,
    required List<PageNode> localPages,
  });

  Future<int> indexWorkspace({
    required String workspaceId,
    required List<PageNode> pages,
  });
}

List<({WorkspaceQaSource source, String plainText})> _rankPagesWithText({
  required List<PageNode> pages,
  required String question,
  int limit = 4,
}) {
  final cleanQ = question.trim().toLowerCase();
  final terms = cleanQ
      .split(RegExp(r'[^a-z0-9\u00C0-\u024F]+'))
      .where((t) => t.length >= 2)
      .toSet();

  final scored =
      <({WorkspaceQaSource source, String plainText, int score})>[];
  for (final page in pages) {
    final plain = extractPlainTextFromContentJson(page.contentJson);
    final combined = '${page.title}\n$plain'.trim();
    if (combined.isEmpty) continue;

    final lowerTitle = page.title.toLowerCase();
    final lowerPlain = plain.toLowerCase();
    var score = 0;

    if (cleanQ.isNotEmpty) {
      if (lowerTitle.contains(cleanQ)) score += 6;
      if (lowerPlain.contains(cleanQ)) score += 4;
    }
    for (final term in terms) {
      if (lowerTitle.contains(term)) score += 3;
      if (lowerPlain.contains(term)) score += 2;
    }

    final excerptSource = plain.isNotEmpty ? plain : page.title;
    final excerpt = excerptSource.length > 200
        ? '${excerptSource.substring(0, 200)}...'
        : excerptSource;

    scored.add((
      source: WorkspaceQaSource(
        pageId: page.id,
        pageTitle: page.title,
        excerpt: excerpt,
      ),
      plainText: plain,
      score: score,
    ));
  }

  scored.sort((a, b) => b.score.compareTo(a.score));
  final matches = scored.where((e) => e.score > 0).take(limit).toList();
  final selected = matches.isNotEmpty ? matches : scored.take(limit).toList();
  return selected
      .map((e) => (source: e.source, plainText: e.plainText))
      .toList(growable: false);
}

/// Mengambil top-[limit] halaman paling relevan terhadap [question] dari data lokal Drift.
List<WorkspaceQaSource> rankRelevantPages({
  required List<PageNode> pages,
  required String question,
  int limit = 4,
}) {
  return _rankPagesWithText(pages: pages, question: question, limit: limit)
      .map((e) => e.source)
      .toList(growable: false);
}

/// Implementasi RAG lokal (mengambil potongan relevan dari Drift + [AiGateway] Gemini).
class LocalRagWorkspaceQaGateway implements WorkspaceQaGateway {
  const LocalRagWorkspaceQaGateway(this._aiGateway);

  final AiGateway _aiGateway;

  @override
  bool get isConfigured => _aiGateway.isConfigured;

  @override
  bool get isCloudIndexSupported => false;

  @override
  Future<WorkspaceQaAnswer> ask({
    required String workspaceId,
    required String question,
    required List<PageNode> localPages,
  }) async {
    final ranked = _rankPagesWithText(pages: localPages, question: question);
    if (ranked.isEmpty) {
      return const WorkspaceQaAnswer(
        answer:
            'Workspace ini belum memiliki catatan untuk dijadikan referensi jawaban.',
      );
    }

    final contextBuffer = StringBuffer();
    for (var i = 0; i < ranked.length; i++) {
      final src = ranked[i].source;
      final plain = ranked[i].plainText;
      final snippet = plain.length > 1200 ? plain.substring(0, 1200) : plain;
      contextBuffer.writeln('[${i + 1}] Halaman "${src.pageTitle}":');
      contextBuffer.writeln(snippet.isEmpty ? src.pageTitle : snippet);
      contextBuffer.writeln('---');
    }

    final answer = await _aiGateway.generate(
      action: AiAction.custom,
      contextText: contextBuffer.toString(),
      customPrompt:
          'Jawab pertanyaan berikut secara akurat, profesional, dan mudah dipindai '
          'dalam bahasa Indonesia berdasarkan catatan workspace di atas. '
          'Awali dengan jawaban langsung 1-2 kalimat, lalu gunakan bullet (-) dengan '
          'label **tebal** jika ada beberapa poin, serta sebutkan judul halaman sumbernya '
          'secara alami tanpa kalimat basa-basi pembuka/penutup.\n\nPertanyaan: $question',
    );

    return WorkspaceQaAnswer(
      answer: answer,
      sources: ranked.map((e) => e.source).toList(growable: false),
    );
  }

  @override
  Future<int> indexWorkspace({
    required String workspaceId,
    required List<PageNode> pages,
  }) async {
    return pages.length;
  }
}

/// Implementasi RAG cloud menggunakan Supabase Edge Function `workspace-qa` & `pgvector`.
class SupabaseEdgeWorkspaceQaGateway implements WorkspaceQaGateway {
  const SupabaseEdgeWorkspaceQaGateway(this._client);

  final SupabaseClient _client;

  @override
  bool get isConfigured => true;

  @override
  bool get isCloudIndexSupported => true;

  @override
  Future<WorkspaceQaAnswer> ask({
    required String workspaceId,
    required String question,
    required List<PageNode> localPages,
  }) async {
    final response = await _client.functions.invoke(
      'workspace-qa',
      body: {
        'mode': 'ask',
        'workspace_id': workspaceId,
        'question': question,
      },
    );

    final data = response.data;
    if (data is Map) {
      if (data['error'] != null) {
        throw StateError(data['error'].toString());
      }
      final answer = data['answer']?.toString().trim() ?? '';
      final rawSources = data['sources'];
      final sources = <WorkspaceQaSource>[];
      if (rawSources is List) {
        for (final item in rawSources) {
          if (item is Map) {
            sources.add(
              WorkspaceQaSource(
                pageId: item['page_id']?.toString() ?? '',
                pageTitle: item['page_title']?.toString() ?? 'Untitled',
                excerpt: item['excerpt']?.toString() ?? '',
                similarity: (item['similarity'] as num?)?.toDouble(),
              ),
            );
          }
        }
      }
      if (answer.isNotEmpty) {
        return WorkspaceQaAnswer(answer: answer, sources: sources);
      }
    }
    throw StateError('Respons kosong dari Edge Function workspace-qa.');
  }

  @override
  Future<int> indexWorkspace({
    required String workspaceId,
    required List<PageNode> pages,
  }) async {
    var totalChunks = 0;
    for (final page in pages) {
      final plain = extractPlainTextFromContentJson(page.contentJson);
      final response = await _client.functions.invoke(
        'workspace-qa',
        body: {
          'mode': 'index_page',
          'workspace_id': workspaceId,
          'page_id': page.id,
          'title': page.title,
          'content_text': plain,
        },
      );
      final data = response.data;
      if (data is Map) {
        if (data['error'] != null) {
          throw StateError(data['error'].toString());
        }
        totalChunks += (data['indexed_chunks'] as num?)?.toInt() ?? 0;
      }
    }
    return totalChunks;
  }
}

class WorkspaceQaRepository {
  const WorkspaceQaRepository(this._gateway);

  final WorkspaceQaGateway _gateway;

  bool get isConfigured => _gateway.isConfigured;
  bool get isCloudIndexSupported => _gateway.isCloudIndexSupported;

  Future<WorkspaceQaAnswer> ask({
    required String workspaceId,
    required String question,
    required List<PageNode> localPages,
  }) {
    return _gateway.ask(
      workspaceId: workspaceId,
      question: question,
      localPages: localPages,
    );
  }

  Future<int> indexWorkspace({
    required String workspaceId,
    required List<PageNode> pages,
  }) {
    return _gateway.indexWorkspace(workspaceId: workspaceId, pages: pages);
  }
}

final workspaceQaGatewayProvider = Provider<WorkspaceQaGateway>((ref) {
  final personalKey = ref.watch(geminiApiKeyProvider).trim();
  final aiGateway = ref.watch(aiGatewayProvider);
  if (personalKey.isNotEmpty || aiGateway is! SupabaseEdgeAiGateway) {
    return LocalRagWorkspaceQaGateway(aiGateway);
  }
  final user = ref.watch(currentUserProvider);
  if (SupabaseConfig.isConfigured && user != null) {
    return SupabaseEdgeWorkspaceQaGateway(Supabase.instance.client);
  }
  return LocalRagWorkspaceQaGateway(aiGateway);
});

final workspaceQaRepositoryProvider = Provider<WorkspaceQaRepository>((ref) {
  return WorkspaceQaRepository(ref.watch(workspaceQaGatewayProvider));
});
