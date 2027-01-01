import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:notify/features/ai/application/ai_service.dart';
import 'package:notify/features/ai/domain/ai_models.dart';
import 'package:notify/features/ai/domain/workspace_qa_models.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/domain/synchro_task_query.dart';

/// Satu pesan pada percakapan multi-turn Tanya Workspace.
class WorkspaceChatMessage {
  const WorkspaceChatMessage({
    required this.isUser,
    required this.text,
    this.sources = const [],
  });

  final bool isUser;
  final String text;
  final List<WorkspaceQaSource> sources;
}

/// Mem-parsing keluaran daftar subtask dari Gemini AI (bullet, nomor, atau checkbox Markdown)
/// menjadi daftar judul subtask yang bersih dan bebas duplikat.
List<String> parseAiSubtaskLines(
  String rawText, {
  Iterable<String> existingTitles = const [],
  int maxItems = 10,
}) {
  final existingLower = existingTitles
      .map((e) => e.trim().toLowerCase())
      .where((e) => e.isNotEmpty)
      .toSet();
  final seen = <String>{...existingLower};
  final results = <String>[];

  for (final rawLine in rawText.split(RegExp(r'\r?\n'))) {
    var line = rawLine.trim();
    if (line.isEmpty) continue;
    // Lewati baris pembuka/judul generik seperti "Berikut subtask:" atau heading Markdown
    if (line.startsWith('#') || line.endsWith(':')) continue;

    // Bersihkan prefix checkbox / bullet / nomor ("- [ ] ", "* ", "• ", "1. ", "1) ")
    line = line.replaceFirst(
      RegExp(r'^(?:[-*•]\s*(?:\[[ xX]\]\s*)?|\d+[.)]\s+)'),
      '',
    );
    // Bersihkan bold/italic Markdown ringan
    line = line.replaceAll(RegExp(r'\*\*|__|`'), '').trim();
    if (line.length < 3) continue;

    final key = line.toLowerCase();
    if (seen.add(key)) {
      results.add(line);
      if (results.length >= maxItems) break;
    }
  }
  return results;
}

/// Menyusun konteks metrik progress mingguan workspace dari proyek, tugas, dan rapat.
String buildWeeklyProgressContext({
  required List<SynchroProjectModel> projects,
  required List<SynchroTaskModel> tasks,
  required List<SynchroMeetingModel> meetings,
  DateTime? now,
}) {
  final refNow = now ?? DateTime.now();
  final completed =
      tasks.where((t) => t.status == SynchroTaskStatus.done).toList();
  final inProgress =
      tasks.where((t) => t.status == SynchroTaskStatus.inProgress).toList();
  final inReview =
      tasks.where((t) => t.status == SynchroTaskStatus.review).toList();
  final todo = tasks.where((t) => t.status == SynchroTaskStatus.todo).toList();
  final overdue = tasks.where((t) => isTaskOverdue(t, refNow)).toList();
  final dueThisWeek = tasks
      .where(
        (t) =>
            t.status != SynchroTaskStatus.done &&
            matchesSynchroDateFilter(
              t.dueDate,
              dateFilter: SynchroDateFilter.thisWeek,
              now: refNow,
            ),
      )
      .toList();
  final urgentOpen = tasks
      .where(
        (t) =>
            t.status != SynchroTaskStatus.done &&
            t.priority == SynchroPriority.urgent,
      )
      .toList();
  final weekMeetings = meetings
      .where(
        (m) => matchesSynchroDateFilter(
          m.meetingDate,
          dateFilter: SynchroDateFilter.thisWeek,
          now: refNow,
        ),
      )
      .toList();

  final pct =
      tasks.isEmpty ? 0 : ((completed.length / tasks.length) * 100).round();

  final buf = StringBuffer()
    ..writeln('RINGKASAN DATA WORKSPACE MINGGU INI:')
    ..writeln(
      '- Total Tugas: ${tasks.length} | Selesai: ${completed.length} ($pct%) | '
      'In Progress: ${inProgress.length} | In Review: ${inReview.length} | To-do: ${todo.length}',
    )
    ..writeln(
      '- Terlambat (Overdue): ${overdue.length} | Tenggat Minggu Ini: ${dueThisWeek.length} | '
      'Urgent Aktif: ${urgentOpen.length}',
    )
    ..writeln(
      '- Total Proyek: ${projects.length} | Rapat Minggu Ini: ${weekMeetings.length}',
    );

  if (overdue.isNotEmpty) {
    buf.writeln('\nTugas Terlambat (Bottleneck):');
    for (final t in overdue.take(8)) {
      buf.writeln(
        '- ${t.title} [${t.priority.label}, ${t.status.label}, progress ${t.progress}%]',
      );
    }
  }
  if (urgentOpen.isNotEmpty) {
    buf.writeln('\nTugas Prioritas Urgent Aktif:');
    for (final t in urgentOpen.take(8)) {
      buf.writeln('- ${t.title} [${t.status.label}, progress ${t.progress}%]');
    }
  }
  if (projects.isNotEmpty) {
    buf.writeln('\nStatus Proyek:');
    for (final p in projects.take(6)) {
      buf.writeln('- ${p.title}: ${p.progress}% (${p.status.label})');
    }
  }
  if (weekMeetings.isNotEmpty) {
    buf.writeln('\nJadwal Rapat Minggu Ini:');
    for (final m in weekMeetings.take(6)) {
      buf.writeln('- ${m.title} (${m.timeRange})');
    }
  }
  return buf.toString().trim();
}

/// Menyisipkan riwayat percakapan terakhir ke pertanyaan follow-up agar Q&A mendukung multi-turn.
String buildMultiTurnQuestionPrompt({
  required String question,
  required List<WorkspaceChatMessage> history,
  int maxTurns = 6,
}) {
  final cleanQ = question.trim();
  if (history.isEmpty) return cleanQ;

  final recent = history.length > maxTurns
      ? history.sublist(history.length - maxTurns)
      : history;

  final buf = StringBuffer()..writeln('Riwayat percakapan sebelumnya:');
  for (final msg in recent) {
    final role = msg.isUser ? 'Pengguna' : 'Asisten';
    final snippet =
        msg.text.length > 350 ? '${msg.text.substring(0, 350)}...' : msg.text;
    buf.writeln('$role: $snippet');
  }
  buf
    ..writeln()
    ..writeln('Pertanyaan lanjutan pengguna: $cleanQ');
  return buf.toString();
}

/// Layanan aksi AI khusus Synchro (generate subtasks otomatis & ringkasan progress mingguan).
class SynchroAiActionService {
  const SynchroAiActionService(this._aiService);

  final AiService _aiService;

  bool get isConfigured => _aiService.isConfigured;

  /// Menghasilkan usulan daftar subtask actionable untuk suatu [task].
  Future<List<String>> generateSubtasksForTask({
    required SynchroTaskModel task,
    List<SynchroSubtaskModel> existingSubtasks = const [],
  }) async {
    final existingTitles = existingSubtasks.map((s) => s.title).toList();
    final contextBuffer = StringBuffer()
      ..writeln('Judul Tugas: ${task.title}')
      ..writeln('Prioritas: ${task.priority.label}')
      ..writeln('Status: ${task.status.label}');
    if (task.description.trim().isNotEmpty) {
      contextBuffer.writeln('Deskripsi: ${task.description.trim()}');
    }
    if (task.tags.isNotEmpty) {
      contextBuffer.writeln('Tag: ${task.tags.join(', ')}');
    }
    if (existingTitles.isNotEmpty) {
      contextBuffer.writeln(
        'Subtask yang sudah ada (jangan diulang): ${existingTitles.join('; ')}',
      );
    }

    final result = await _aiService.runAction(
      action: AiAction.custom,
      contextText: contextBuffer.toString(),
      customPrompt:
          'Pecah tugas di atas menjadi 5 sampai 7 langkah subtask yang konkret, '
          'singkat, dan langsung bisa dikerjakan. Balas HANYA dalam bentuk daftar '
          'bernomor (1., 2., 3., ...) dalam bahasa Indonesia tanpa paragraf pembuka atau penutup.',
    );

    return parseAiSubtaskLines(
      result.text,
      existingTitles: existingTitles,
      maxItems: 8,
    );
  }

  /// Menghasilkan ringkasan progress mingguan workspace berbasis Gemini AI.
  Future<String> generateWeeklySummary({
    required List<SynchroProjectModel> projects,
    required List<SynchroTaskModel> tasks,
    required List<SynchroMeetingModel> meetings,
    DateTime? now,
  }) async {
    final summaryContext = buildWeeklyProgressContext(
      projects: projects,
      tasks: tasks,
      meetings: meetings,
      now: now,
    );

    if (!_aiService.isConfigured) {
      return summaryContext;
    }

    final result = await _aiService.runAction(
      action: AiAction.custom,
      contextText: summaryContext,
      customPrompt:
          'Buat Ringkasan Progress Mingguan yang profesional, ringkas, dan mudah dipindai '
          'dalam bahasa Indonesia berdasarkan data workspace di atas. Langsung ke isi tanpa '
          'kalimat basa-basi pembuka/penutup. Gunakan format Markdown bersih dengan struktur:\n'
          '### Ringkasan Eksekutif\n'
          '- 2-3 poin singkat dengan **angka capaian & persentase selesai** ditebalkan.\n'
          '### Risiko & Bottleneck\n'
          '- Soroti tugas terlambat atau prioritas urgent beserta progresnya (jika tidak ada, nyatakan kondisi aman).\n'
          '### Fokus Prioritas Berikutnya\n'
          '1. Tiga langkah konkret dan actionable yang paling berdampak.',
    );
    return result.text;
  }
}

final synchroAiActionServiceProvider = Provider<SynchroAiActionService>((ref) {
  return SynchroAiActionService(ref.watch(aiServiceProvider));
});
