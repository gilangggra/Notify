import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/core/config/supabase_config.dart';
import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/features/ai/domain/ai_models.dart';
import 'package:notify/features/auth/data/auth_repository.dart';

/// Membangun prompt terstruktur untuk Gemini berdasarkan [AiAction].
String buildAiPrompt({
  required AiAction action,
  required String contextText,
  String? customPrompt,
  String? targetLanguage,
}) {
  final body = contextText.trim();
  switch (action) {
    case AiAction.summarize:
      return 'Ringkas catatan berikut dalam poin-poin Markdown yang jelas dan padat '
          '(gunakan bahasa yang sama dengan catatan):\n\n$body';
    case AiAction.rewrite:
      return 'Perbaiki tata bahasa, struktur, dan kejelasan tulisan berikut tanpa '
          'mengubah maksud aslinya. Kembalikan dalam Markdown:\n\n$body';
    case AiAction.continueWriting:
      return 'Lanjutkan tulisan berikut secara alami dan relevan (2-4 paragraf atau '
          'poin yang cocok). Kembalikan hanya kelanjutannya dalam Markdown:\n\n$body';
    case AiAction.checklist:
      return 'Ekstrak action items dari catatan berikut menjadi daftar checklist '
          'Markdown (- [ ] ...):\n\n$body';
    case AiAction.translate:
      final lang = (targetLanguage ?? 'Inggris').trim().isEmpty
          ? 'Inggris'
          : targetLanguage!.trim();
      return 'Terjemahkan catatan berikut ke bahasa $lang secara alami dengan '
          'tetap mempertahankan struktur Markdown:\n\n$body';
    case AiAction.custom:
      final prompt = (customPrompt ?? '').trim();
      if (body.isEmpty) return prompt;
      return 'Instruksi pengguna: $prompt\n\nKonteks catatan:\n$body';
  }
}

/// Abstraksi gateway AI agar mudah diuji & ditukar antara Edge Function / Gemini Direct.
abstract class AiGateway {
  bool get isConfigured;

  Future<String> generate({
    required AiAction action,
    required String contextText,
    String? customPrompt,
    String? targetLanguage,
  });
}

/// Memanggil Supabase Edge Function `ai-assistant` (API key Gemini aman di server).
class SupabaseEdgeAiGateway implements AiGateway {
  const SupabaseEdgeAiGateway(this._client);

  final SupabaseClient _client;

  @override
  bool get isConfigured => true;

  @override
  Future<String> generate({
    required AiAction action,
    required String contextText,
    String? customPrompt,
    String? targetLanguage,
  }) async {
    final response = await _client.functions.invoke(
      'ai-assistant',
      body: {
        'action': action.apiValue,
        'context_text': contextText,
        'custom_prompt': ?customPrompt,
        'target_language': ?targetLanguage,
      },
    );

    final data = response.data;
    if (data is Map) {
      final error = data['error'];
      if (error != null) {
        throw StateError(error.toString());
      }
      final text = data['text']?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    throw StateError('Respons AI kosong dari Edge Function.');
  }
}

/// Memanggil Gemini API (`gemini-2.5-flash`) langsung memakai API key lokal (BYOK).
class GeminiDirectAiGateway implements AiGateway {
  GeminiDirectAiGateway({
    required this.apiKey,
    http.Client? client,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final String apiKey;
  final http.Client _client;
  final bool _ownsClient;

  static const String model = 'gemini-2.5-flash';

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }

  @override
  bool get isConfigured => apiKey.trim().isNotEmpty;

  @override
  Future<String> generate({
    required AiAction action,
    required String contextText,
    String? customPrompt,
    String? targetLanguage,
  }) async {
    final prompt = buildAiPrompt(
      action: action,
      contextText: contextText,
      customPrompt: customPrompt,
      targetLanguage: targetLanguage,
    );

    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$model:generateContent',
      {'key': apiKey.trim()},
    );

    final res = await _client.post(
      uri,
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': prompt},
            ],
          },
        ],
      }),
    );

    Object? decoded;
    try {
      decoded = res.body.trim().isEmpty ? null : jsonDecode(res.body);
    } catch (_) {
      decoded = null;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final errorObj = decoded is Map ? decoded['error'] : null;
      final msg = errorObj is Map ? errorObj['message'] : null;
      throw StateError(
        msg?.toString() ?? 'Gemini API gagal (${res.statusCode}).',
      );
    }

    if (decoded is Map) {
      final candidates = decoded['candidates'];
      if (candidates is List && candidates.isNotEmpty) {
        final content = candidates.first['content'];
        final parts = content is Map ? content['parts'] : null;
        if (parts is List) {
          final text = parts
              .map((p) => p is Map ? (p['text']?.toString() ?? '') : '')
              .join()
              .trim();
          if (text.isNotEmpty) return text;
        }
      }
    }
    throw StateError('Gemini tidak mengembalikan teks.');
  }
}

/// Fallback ketika baik Gemini API key lokal maupun Edge Function belum tersedia.
class UnconfiguredAiGateway implements AiGateway {
  const UnconfiguredAiGateway();

  @override
  bool get isConfigured => false;

  @override
  Future<String> generate({
    required AiAction action,
    required String contextText,
    String? customPrompt,
    String? targetLanguage,
  }) async {
    throw StateError(
      'AI belum dikonfigurasi. Atur Gemini API Key di Pengaturan AI atau '
      'deploy Edge Function ai-assistant di Supabase.',
    );
  }
}

class AiRepository {
  const AiRepository(this._gateway);

  final AiGateway _gateway;

  bool get isConfigured => _gateway.isConfigured;

  Future<String> generate({
    required AiAction action,
    required String contextText,
    String? customPrompt,
    String? targetLanguage,
  }) {
    return _gateway.generate(
      action: action,
      contextText: contextText,
      customPrompt: customPrompt,
      targetLanguage: targetLanguage,
    );
  }
}

final aiGatewayProvider = Provider<AiGateway>((ref) {
  final personalKey = ref.watch(geminiApiKeyProvider).trim();
  if (personalKey.isNotEmpty) {
    final gateway = GeminiDirectAiGateway(apiKey: personalKey);
    ref.onDispose(gateway.close);
    return gateway;
  }
  final user = ref.watch(currentUserProvider);
  if (SupabaseConfig.isConfigured && user != null) {
    return SupabaseEdgeAiGateway(Supabase.instance.client);
  }
  return const UnconfiguredAiGateway();
});

final aiRepositoryProvider = Provider<AiRepository>((ref) {
  return AiRepository(ref.watch(aiGatewayProvider));
});
