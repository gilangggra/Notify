import 'package:material_ui/material_ui.dart';

/// Aksi AI yang didukung pada editor catatan Notify.
enum AiAction {
  summarize(
    apiValue: 'summarize',
    label: 'Ringkas',
    description: 'Buat ringkasan poin-poin utama catatan',
    icon: Icons.summarize_outlined,
  ),
  rewrite(
    apiValue: 'rewrite',
    label: 'Perbaiki Teks',
    description: 'Rapikan tata bahasa & kejelasan tulisan',
    icon: Icons.auto_fix_high_outlined,
  ),
  continueWriting(
    apiValue: 'continue_writing',
    label: 'Lanjutkan',
    description: 'Lanjutkan tulisan mengikuti konteks halaman',
    icon: Icons.edit_note_outlined,
  ),
  checklist(
    apiValue: 'checklist',
    label: 'Buat Checklist',
    description: 'Ekstrak action items menjadi daftar tugas',
    icon: Icons.checklist_outlined,
  ),
  translate(
    apiValue: 'translate',
    label: 'Terjemahkan',
    description: 'Terjemahkan catatan ke bahasa pilihan',
    icon: Icons.translate_outlined,
  ),
  custom(
    apiValue: 'custom',
    label: 'Prompt Bebas',
    description: 'Berikan instruksi khusus ke Gemini AI',
    icon: Icons.chat_bubble_outline,
  );

  const AiAction({
    required this.apiValue,
    required this.label,
    required this.description,
    required this.icon,
  });

  final String apiValue;
  final String label;
  final String description;
  final IconData icon;
}

/// Hasil generasi teks/Markdown dari AI Assistant.
class AiGenerationResult {
  const AiGenerationResult({
    required this.action,
    required this.text,
  });

  final AiAction action;
  final String text;
}
