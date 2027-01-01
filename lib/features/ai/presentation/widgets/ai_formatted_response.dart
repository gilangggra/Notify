import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';

/// Jenis blok Markdown yang didukung oleh [AiFormattedResponse].
enum AiMarkdownBlockType {
  heading,
  bullet,
  numbered,
  checklist,
  quote,
  divider,
  paragraph,
}

/// Representasi satu blok terstruktur hasil parsing teks Markdown dari AI.
class AiMarkdownBlock {
  const AiMarkdownBlock({
    required this.type,
    this.text = '',
    this.level = 0,
    this.numberLabel = '',
    this.checked = false,
  });

  final AiMarkdownBlockType type;
  final String text;
  final int level;
  final String numberLabel;
  final bool checked;
}

/// Mem-parsing respons teks Markdown AI menjadi daftar blok visual yang rapi.
List<AiMarkdownBlock> parseAiMarkdownBlocks(String raw) {
  final blocks = <AiMarkdownBlock>[];
  final lines = raw.replaceAll('\r\n', '\n').split('\n');
  final paragraphBuffer = <String>[];

  void flushParagraph() {
    if (paragraphBuffer.isEmpty) return;
    final joined = paragraphBuffer.join('\n').trim();
    paragraphBuffer.clear();
    if (joined.isNotEmpty) {
      blocks.add(
        AiMarkdownBlock(type: AiMarkdownBlockType.paragraph, text: joined),
      );
    }
  }

  for (final rawLine in lines) {
    final trimmed = rawLine.trim();

    if (trimmed.isEmpty) {
      flushParagraph();
      continue;
    }

    // Garis pemisah horizontal (---, ***, ___)
    if (RegExp(r'^([-*_])\1{2,}$').hasMatch(trimmed)) {
      flushParagraph();
      blocks.add(const AiMarkdownBlock(type: AiMarkdownBlockType.divider));
      continue;
    }

    // Heading (#, ##, ###, ####)
    final headingMatch = RegExp(r'^(#{1,4})\s+(.+)$').firstMatch(trimmed);
    if (headingMatch != null) {
      flushParagraph();
      blocks.add(
        AiMarkdownBlock(
          type: AiMarkdownBlockType.heading,
          level: headingMatch.group(1)!.length,
          text: headingMatch.group(2)!.trim(),
        ),
      );
      continue;
    }

    // Checklist (- [ ] atau - [x])
    final checkMatch =
        RegExp(r'^[-*•]\s+\[([ xX])\]\s+(.+)$').firstMatch(trimmed);
    if (checkMatch != null) {
      flushParagraph();
      blocks.add(
        AiMarkdownBlock(
          type: AiMarkdownBlockType.checklist,
          checked: checkMatch.group(1)!.toLowerCase() == 'x',
          text: checkMatch.group(2)!.trim(),
        ),
      );
      continue;
    }

    // Bullet list (- , * , • )
    final bulletMatch = RegExp(r'^[-*•]\s+(.+)$').firstMatch(trimmed);
    if (bulletMatch != null) {
      flushParagraph();
      blocks.add(
        AiMarkdownBlock(
          type: AiMarkdownBlockType.bullet,
          text: bulletMatch.group(1)!.trim(),
        ),
      );
      continue;
    }

    // Numbered list (1. , 2) )
    final numMatch = RegExp(r'^(\d+)[.)]\s+(.+)$').firstMatch(trimmed);
    if (numMatch != null) {
      flushParagraph();
      blocks.add(
        AiMarkdownBlock(
          type: AiMarkdownBlockType.numbered,
          numberLabel: numMatch.group(1)!,
          text: numMatch.group(2)!.trim(),
        ),
      );
      continue;
    }

    // Blockquote (> ...)
    final quoteMatch = RegExp(r'^>\s*(.+)$').firstMatch(trimmed);
    if (quoteMatch != null) {
      flushParagraph();
      blocks.add(
        AiMarkdownBlock(
          type: AiMarkdownBlockType.quote,
          text: quoteMatch.group(1)!.trim(),
        ),
      );
      continue;
    }

    paragraphBuffer.add(trimmed);
  }

  flushParagraph();
  return blocks;
}

/// Mem-parsing gaya inline (`**bold**`, `*italic*`, `` `code` ``) menjadi [TextSpan].
List<InlineSpan> buildAiInlineSpans(
  String text, {
  required TextStyle baseStyle,
  required Color codeBg,
  required Color codeFg,
}) {
  final pattern = RegExp(
    r'(\*\*[^*]+\*\*|__[^_]+__|`[^`]+`|\*[^*\n]+\*)',
  );
  final spans = <InlineSpan>[];
  var cursor = 0;

  for (final match in pattern.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(
        TextSpan(
          text: text.substring(cursor, match.start),
          style: baseStyle,
        ),
      );
    }
    final token = match.group(0)!;
    if ((token.startsWith('**') && token.endsWith('**')) ||
        (token.startsWith('__') && token.endsWith('__'))) {
      spans.add(
        TextSpan(
          text: token.substring(2, token.length - 2),
          style: baseStyle.copyWith(fontWeight: FontWeight.w700),
        ),
      );
    } else if (token.startsWith('`') && token.endsWith('`')) {
      spans.add(
        TextSpan(
          text: ' ${token.substring(1, token.length - 1)} ',
          style: baseStyle.copyWith(
            fontFamily: 'monospace',
            fontSize: (baseStyle.fontSize ?? 13.5) - 0.8,
            backgroundColor: codeBg,
            color: codeFg,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    } else if (token.startsWith('*') && token.endsWith('*')) {
      spans.add(
        TextSpan(
          text: token.substring(1, token.length - 1),
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
        ),
      );
    } else {
      spans.add(TextSpan(text: token, style: baseStyle));
    }
    cursor = match.end;
  }

  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
  }
  if (spans.isEmpty) {
    spans.add(TextSpan(text: text, style: baseStyle));
  }
  return spans;
}

/// Renderer jawaban AI bergaya rapi & profesional (heading, bold, bullet, nomor,
/// checklist, blockquote, kode inline) tanpa simbol Markdown mentah.
class AiFormattedResponse extends StatelessWidget {
  const AiFormattedResponse({
    super.key,
    required this.text,
  });

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
    final softFill =
        isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroSoftFillLight;
    final accentColor = isDark
        ? AppPalette.synchroPurpleFgDark
        : AppPalette.synchroPurpleFg;
    final codeBg = isDark
        ? AppPalette.synchroPurpleBgDark
        : AppPalette.synchroPurpleBg;

    final baseStyle = (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontSize: 13.5,
      height: 1.5,
      color: primaryInk,
    );

    final blocks = parseAiMarkdownBlocks(text);
    if (blocks.isEmpty) {
      return SelectableText(text.trim(), style: baseStyle);
    }

    Widget richText(String content, {TextStyle? style}) {
      final effective = style ?? baseStyle;
      return SelectableText.rich(
        TextSpan(
          children: buildAiInlineSpans(
            content,
            baseStyle: effective,
            codeBg: codeBg,
            codeFg: accentColor,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0)
            SizedBox(
              height: blocks[i].type == AiMarkdownBlockType.heading ? 12 : 6,
            ),
          switch (blocks[i].type) {
            AiMarkdownBlockType.divider => Divider(
                height: 12,
                thickness: 1,
                color: borderColor,
              ),
            AiMarkdownBlockType.heading => richText(
                blocks[i].text,
                style: baseStyle.copyWith(
                  fontSize: blocks[i].level <= 1
                      ? 16
                      : (blocks[i].level == 2 ? 15 : 14),
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: primaryInk,
                ),
              ),
            AiMarkdownBlockType.bullet => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7, right: 8, left: 2),
                    child: Container(
                      width: 5.5,
                      height: 5.5,
                      decoration: BoxDecoration(
                        color: accentColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Expanded(child: richText(blocks[i].text)),
                ],
              ),
            AiMarkdownBlockType.numbered => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 2, right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: softFill,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: borderColor),
                    ),
                    child: Text(
                      blocks[i].numberLabel,
                      style: TextStyle(
                        color: primaryInk,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(child: richText(blocks[i].text)),
                ],
              ),
            AiMarkdownBlockType.checklist => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2, right: 8),
                    child: Icon(
                      blocks[i].checked
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      size: 17,
                      color: blocks[i].checked
                          ? (isDark
                              ? AppPalette.synchroGreenFgDark
                              : AppPalette.synchroGreenFg)
                          : mutedInk,
                    ),
                  ),
                  Expanded(
                    child: richText(
                      blocks[i].text,
                      style: blocks[i].checked
                          ? baseStyle.copyWith(
                              color: mutedInk,
                              decoration: TextDecoration.lineThrough,
                            )
                          : baseStyle,
                    ),
                  ),
                ],
              ),
            AiMarkdownBlockType.quote => Container(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                decoration: BoxDecoration(
                  color: softFill,
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(8),
                    bottomRight: Radius.circular(8),
                  ),
                  border: Border(
                    left: BorderSide(color: accentColor, width: 3),
                  ),
                ),
                child: richText(
                  blocks[i].text,
                  style: baseStyle.copyWith(
                    color: mutedInk,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            AiMarkdownBlockType.paragraph => richText(blocks[i].text),
          },
        ],
      ],
    );
  }
}
