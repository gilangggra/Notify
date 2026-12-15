import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/ai/data/ai_repository.dart';
import 'package:notify/features/ai/domain/ai_models.dart';

/// Service / UseCase untuk memvalidasi input dan menjalankan perintah AI di Editor.
class AiService {
  const AiService(this._repository);

  final AiRepository _repository;

  bool get isConfigured => _repository.isConfigured;

  Future<AiGenerationResult> runAction({
    required AiAction action,
    required String contextText,
    String? customPrompt,
    String? targetLanguage,
  }) async {
    final cleanContext = contextText.trim();
    final cleanPrompt = customPrompt?.trim() ?? '';

    if (action == AiAction.custom) {
      if (cleanPrompt.isEmpty) {
        throw const FormatException('Prompt AI tidak boleh kosong.');
      }
    } else if (cleanContext.isEmpty) {
      throw const FormatException(
        'Halaman masih kosong. Tulis catatan terlebih dahulu untuk diproses AI.',
      );
    }

    final output = await _repository.generate(
      action: action,
      contextText: cleanContext,
      customPrompt: cleanPrompt.isEmpty ? null : cleanPrompt,
      targetLanguage: targetLanguage,
    );

    return AiGenerationResult(action: action, text: output);
  }
}

final aiServiceProvider = Provider<AiService>((ref) {
  return AiService(ref.watch(aiRepositoryProvider));
});
