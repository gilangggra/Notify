import 'package:material_ui/material_ui.dart';

import 'package:notify/core/theme/app_theme.dart';

/// Menampilkan dialog input teks tunggal dengan lifecycle `TextEditingController`
/// yang aman (di-dispose saat widget dialog benar-benar unmount setelah animasi tutup).
Future<String?> showTextPromptDialog({
  required BuildContext context,
  required String title,
  required String labelText,
  String? hintText,
  String initialValue = '',
  String confirmLabel = 'Simpan',
  TextInputType keyboardType = TextInputType.text,
  int maxLines = 1,
  int? minLines,
  bool obscureText = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _TextPromptDialog(
      title: title,
      labelText: labelText,
      hintText: hintText,
      initialValue: initialValue,
      confirmLabel: confirmLabel,
      keyboardType: keyboardType,
      maxLines: maxLines,
      minLines: minLines,
      obscureText: obscureText,
    ),
  );
}

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.labelText,
    this.hintText,
    required this.initialValue,
    required this.confirmLabel,
    required this.keyboardType,
    required this.maxLines,
    this.minLines,
    this.obscureText = false,
  });

  final String title;
  final String labelText;
  final String? hintText;
  final String initialValue;
  final String confirmLabel;
  final TextInputType keyboardType;
  final int maxLines;
  final int? minLines;
  final bool obscureText;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.cardBackgroundOf(context),
      surfaceTintColor: Colors.transparent,
      shape: AppTheme.dialogShapeOf(context),
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.labelText.trim().isNotEmpty) ...[
            Text(
              widget.labelText,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 6),
          ],
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: widget.obscureText,
            keyboardType: widget.keyboardType,
            maxLines: widget.maxLines,
            minLines: widget.minLines,
            decoration: InputDecoration(
              hintText: widget.hintText ?? widget.labelText,
            ),
            onSubmitted: widget.maxLines == 1
                ? (value) => Navigator.of(context).pop(value)
                : null,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
