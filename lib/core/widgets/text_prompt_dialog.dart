import 'package:material_ui/material_ui.dart';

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
  });

  final String title;
  final String labelText;
  final String? hintText;
  final String initialValue;
  final String confirmLabel;
  final TextInputType keyboardType;
  final int maxLines;
  final int? minLines;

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
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboardType,
        maxLines: widget.maxLines,
        minLines: widget.minLines,
        decoration: InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
        ),
        onSubmitted: widget.maxLines == 1
            ? (value) => Navigator.of(context).pop(value)
            : null,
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
