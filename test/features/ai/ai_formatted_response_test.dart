import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/features/ai/presentation/widgets/ai_formatted_response.dart';

void main() {
  group('parseAiMarkdownBlocks', () {
    test('parses headings, bullets, numbers, checklists, quotes, dividers, and paragraphs',
        () {
      const sample = '''
### Ringkasan Eksekutif
Progres sprint berjalan baik dengan capaian **75%** selesai.

- **Proyek Notify** — Status In Progress
* Tugas `Audit API` hampir selesai
1. Selesaikan review keamanan
2) Deploy versi terbaru ke produksi
- [x] Setup CI pipeline
- [ ] Siapkan catatan rilis
> Prioritaskan tugas terlambat terlebih dahulu.
---
Catatan penutup.
''';

      final blocks = parseAiMarkdownBlocks(sample);
      expect(blocks.map((b) => b.type).toList(), [
        AiMarkdownBlockType.heading,
        AiMarkdownBlockType.paragraph,
        AiMarkdownBlockType.bullet,
        AiMarkdownBlockType.bullet,
        AiMarkdownBlockType.numbered,
        AiMarkdownBlockType.numbered,
        AiMarkdownBlockType.checklist,
        AiMarkdownBlockType.checklist,
        AiMarkdownBlockType.quote,
        AiMarkdownBlockType.divider,
        AiMarkdownBlockType.paragraph,
      ]);

      expect(blocks[0].level, 3);
      expect(blocks[0].text, 'Ringkasan Eksekutif');
      expect(blocks[4].numberLabel, '1');
      expect(blocks[5].numberLabel, '2');
      expect(blocks[6].checked, isTrue);
      expect(blocks[7].checked, isFalse);
      expect(blocks[8].text, 'Prioritaskan tugas terlambat terlebih dahulu.');
    });
  });

  group('buildAiInlineSpans', () {
    test('styles bold, italic, and inline code without raw markers', () {
      const base = TextStyle(fontSize: 13.5);
      final spans = buildAiInlineSpans(
        'Status **Selesai**, *tepat waktu*, dan `v2.0`.',
        baseStyle: base,
        codeBg: Colors.grey.shade200,
        codeFg: Colors.purple,
      ).cast<TextSpan>();

      final combined = spans.map((s) => s.text ?? '').join();
      expect(combined, isNot(contains('**')));
      expect(combined, isNot(contains('`')));
      expect(combined, contains('Selesai'));
      expect(combined, contains('tepat waktu'));
      expect(combined, contains('v2.0'));

      final boldSpan = spans.firstWhere((s) => s.text == 'Selesai');
      expect(boldSpan.style?.fontWeight, FontWeight.w700);

      final italicSpan = spans.firstWhere((s) => s.text == 'tepat waktu');
      expect(italicSpan.style?.fontStyle, FontStyle.italic);

      final codeSpan = spans.firstWhere((s) => (s.text ?? '').contains('v2.0'));
      expect(codeSpan.style?.fontFamily, 'monospace');
    });
  });

  group('AiFormattedResponse widget', () {
    testWidgets('renders structured Markdown elements cleanly',
        (WidgetTester tester) async {
      const markdown = '''
### Fokus Minggu Ini
- **Audit Keamanan** sedang berjalan
1. Verifikasi token sesi
- [x] Migrasi database selesai
- [ ] Uji build Android
> Semua proyek aktif tetap terpantau.
---
''';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiFormattedResponse(text: markdown),
            ),
          ),
        ),
      );

      expect(find.text('Fokus Minggu Ini'), findsOneWidget);
      expect(find.text('Audit Keamanan sedang berjalan'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('Verifikasi token sesi'), findsOneWidget);
      expect(find.byIcon(Icons.check_box_rounded), findsOneWidget);
      expect(
        find.byIcon(Icons.check_box_outline_blank_rounded),
        findsOneWidget,
      );
      expect(find.byType(Divider), findsOneWidget);
      expect(find.text('Semua proyek aktif tetap terpantau.'), findsOneWidget);
    });

    testWidgets('preserves plain-text lookup for single paragraph responses',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AiFormattedResponse(
              text: 'Berdasarkan halaman Rencana Rilis, deadline adalah 25 Mei.',
            ),
          ),
        ),
      );

      expect(
        find.text('Berdasarkan halaman Rencana Rilis, deadline adalah 25 Mei.'),
        findsOneWidget,
      );
    });
  });
}
