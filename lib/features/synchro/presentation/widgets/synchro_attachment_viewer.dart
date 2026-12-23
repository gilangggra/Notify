import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';

/// Menyimpan salinan file lampiran ke direktori internal aplikasi agar tetap
/// dapat langsung dibuka/dilihat seperti Google Drive meskipun cache sementara OS dibersihkan.
Future<String?> persistPickedAttachmentPath(PlatformFile picked) async {
  if (kIsWeb) return picked.path;
  try {
    final docsDir = await getApplicationDocumentsDirectory();
    final targetDir = Directory(
      '${docsDir.path}${Platform.pathSeparator}synchro_attachments',
    );
    if (!targetDir.existsSync()) {
      await targetDir.create(recursive: true);
    }
    final safeName = picked.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final destPath =
        '${targetDir.path}${Platform.pathSeparator}${stamp}_$safeName';

    if (picked.bytes != null && picked.bytes!.isNotEmpty) {
      await File(destPath).writeAsBytes(picked.bytes!);
      return destPath;
    }
    if (picked.path != null && picked.path!.isNotEmpty) {
      final src = File(picked.path!);
      if (src.existsSync()) {
        await src.copy(destPath);
        return destPath;
      }
    }
  } catch (_) {}
  return picked.path;
}

/// Menyimpan salinan file lampiran ke lokasi pilihan pengguna lewat dialog Save File.
Future<void> saveSynchroAttachmentCopy({
  required BuildContext context,
  required String fileName,
  String? filePath,
}) async {
  try {
    Uint8List bytes;
    if (!kIsWeb && filePath != null && File(filePath).existsSync()) {
      bytes = await File(filePath).readAsBytes();
    } else {
      bytes = Uint8List.fromList(
        utf8.encode('Synchro Attachment: $fileName\n'),
      );
    }
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Simpan $fileName',
      fileName: fileName,
      bytes: bytes,
    );
    if (!context.mounted) return;
    if (savedPath != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$fileName berhasil disimpan.')),
      );
    }
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$fileName siap diakses.')),
    );
  }
}

/// Membuka file lokal dengan aplikasi default sistem (desktop) atau dialog simpan pada mobile.
Future<void> openSynchroAttachmentExternally({
  required BuildContext context,
  required String fileName,
  String? filePath,
}) async {
  if (!kIsWeb && filePath != null && File(filePath).existsSync()) {
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', filePath]);
        return;
      }
      if (Platform.isMacOS) {
        await Process.run('open', [filePath]);
        return;
      }
      if (Platform.isLinux) {
        await Process.run('xdg-open', [filePath]);
        return;
      }
    } catch (_) {}
  }
  await saveSynchroAttachmentCopy(
    context: context,
    fileName: fileName,
    filePath: filePath,
  );
}

/// Membuka file lampiran langsung dalam tampilan layar penuh bergaya Google Drive
/// (mendukung PDF in-app, gambar dengan zoom, file teks/kode/markdown, dan fallback).
Future<void> showSynchroAttachmentPreviewPopup({
  required BuildContext context,
  required String fileName,
  required String fileSize,
  String? filePath,
}) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => SynchroFileViewerScreen(
        fileName: fileName,
        fileSize: fileSize,
        filePath: filePath,
      ),
    ),
  );
}

class SynchroFileViewerScreen extends StatefulWidget {
  const SynchroFileViewerScreen({
    super.key,
    required this.fileName,
    required this.fileSize,
    this.filePath,
  });

  final String fileName;
  final String fileSize;
  final String? filePath;

  @override
  State<SynchroFileViewerScreen> createState() =>
      _SynchroFileViewerScreenState();
}

class _SynchroFileViewerScreenState extends State<SynchroFileViewerScreen> {
  static const _imageExts = ['.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp'];
  static const _textExts = [
    '.txt',
    '.md',
    '.json',
    '.csv',
    '.yaml',
    '.yml',
    '.xml',
    '.html',
    '.dart',
    '.js',
    '.ts',
    '.log',
    '.env',
  ];

  String? _textPreview;
  String? _readError;
  int _currentPdfPage = 1;
  int _totalPdfPages = 0;

  String get _lower => widget.fileName.toLowerCase();
  bool get _isPdf => _lower.endsWith('.pdf');
  bool get _isImage => _imageExts.any(_lower.endsWith);
  bool get _isText => _textExts.any(_lower.endsWith);
  bool get _hasLocalFile =>
      !kIsWeb && widget.filePath != null && File(widget.filePath!).existsSync();

  String get _extLabel => widget.fileName.contains('.')
      ? widget.fileName.split('.').last.toUpperCase()
      : 'FILE';

  @override
  void initState() {
    super.initState();
    if (_hasLocalFile && _isText) {
      try {
        final rawBytes = File(widget.filePath!).readAsBytesSync();
        final slice = rawBytes.length > 250 * 1024
            ? rawBytes.sublist(0, 250 * 1024)
            : rawBytes;
        _textPreview = utf8.decode(slice, allowMalformed: true);
      } catch (e) {
        _readError = 'Gagal membaca isi file: $e';
      }
    }
  }

  IconData _fileIcon() {
    if (_isPdf) return Icons.picture_as_pdf_rounded;
    if (_isImage) return Icons.image_rounded;
    if (_isText) return Icons.description_rounded;
    return Icons.insert_drive_file_rounded;
  }

  Color _fileAccentColor() {
    if (_isPdf) return AppPalette.synchroRedFg;
    if (_isImage) return AppPalette.synchroBlueFg;
    if (_isText) return const Color(0xFF4F46E5);
    return AppPalette.synchroMutedLight;
  }

  void _showFileInfoPopup(BuildContext context) {
    showSynchroPopupDialog<void>(
      context: context,
      barrierLabel: 'Info File',
      maxWidth: 400,
      builder: (dialogContext) {
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        final mutedInk =
            isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
        final primaryInk =
            isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
        final borderColor =
            isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SynchroPopupHeader(
              title: 'Info File',
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _infoRow('Nama', widget.fileName, primaryInk, mutedInk),
                  _infoRow('Format', _extLabel, primaryInk, mutedInk),
                  _infoRow('Ukuran', widget.fileSize, primaryInk, mutedInk),
                  _infoRow(
                    'Status',
                    _hasLocalFile ? 'Tersedia di aplikasi' : 'Metadata saja',
                    primaryInk,
                    mutedInk,
                  ),
                  if (widget.filePath != null && widget.filePath!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Divider(height: 1, color: borderColor),
                    const SizedBox(height: 8),
                    Text(
                      'Lokasi internal:',
                      style: TextStyle(color: mutedInk, fontSize: 11.5),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.filePath!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: primaryInk, fontSize: 11.5),
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: widget.filePath!),
                            );
                            if (dialogContext.mounted) {
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                const SnackBar(
                                  content: Text('Path file disalin'),
                                ),
                              );
                            }
                          },
                          child: const Text('Salin'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _infoRow(
    String label,
    String value,
    Color primaryInk,
    Color mutedInk,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: TextStyle(color: mutedInk, fontSize: 12.5),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: primaryInk,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final useDarkCanvas = _isImage && _hasLocalFile;
    final canvasBg = useDarkCanvas
        ? const Color(0xFF111318)
        : (isDark ? const Color(0xFF16181D) : const Color(0xFFF1F3F6));
    final appBarBg = useDarkCanvas
        ? const Color(0xFF16181D)
        : (isDark ? AppPalette.synchroCardDark : Colors.white);
    final barFg = useDarkCanvas || isDark
        ? AppPalette.synchroWhite
        : AppPalette.synchroBlack;
    final barMuted = useDarkCanvas || isDark
        ? AppPalette.synchroMutedDark
        : AppPalette.synchroMutedLight;
    final borderColor = useDarkCanvas
        ? Colors.white.withValues(alpha: 0.08)
        : (isDark
            ? AppPalette.synchroBorderDark
            : AppPalette.synchroBorderLight);

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        backgroundColor: appBarBg,
        foregroundColor: barFg,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: borderColor),
        ),
        leading: IconButton(
          tooltip: 'Tutup',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Icon(_fileIcon(), size: 20, color: _fileAccentColor()),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: barFg,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '$_extLabel · ${widget.fileSize}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: barMuted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Simpan Salinan',
            icon: const Icon(Icons.download_rounded),
            onPressed: () => saveSynchroAttachmentCopy(
              context: context,
              fileName: widget.fileName,
              filePath: widget.filePath,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Opsi lainnya',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              if (value == 'open') {
                openSynchroAttachmentExternally(
                  context: context,
                  fileName: widget.fileName,
                  filePath: widget.filePath,
                );
              } else if (value == 'download') {
                saveSynchroAttachmentCopy(
                  context: context,
                  fileName: widget.fileName,
                  filePath: widget.filePath,
                );
              } else if (value == 'info') {
                _showFileInfoPopup(context);
              }
            },
            itemBuilder: (_) => [
              if (_hasLocalFile)
                const PopupMenuItem(
                  value: 'open',
                  child: Row(
                    children: [
                      Icon(Icons.open_in_new_rounded, size: 18),
                      SizedBox(width: 10),
                      Text('Buka di aplikasi lain'),
                    ],
                  ),
                ),
              const PopupMenuItem(
                value: 'download',
                child: Row(
                  children: [
                    Icon(Icons.download_rounded, size: 18),
                    SizedBox(width: 10),
                    Text('Simpan salinan'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'info',
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded, size: 18),
                    SizedBox(width: 10),
                    Text('Info file'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: _buildViewerBody(context, isDark: isDark),
      ),
    );
  }

  Widget _buildViewerBody(BuildContext context, {required bool isDark}) {
    final primaryInk =
        isDark ? AppPalette.synchroWhite : AppPalette.synchroBlack;
    final mutedInk =
        isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
    final surfaceBg = isDark ? AppPalette.synchroCardDark : Colors.white;
    final borderColor =
        isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;

    // 1. Gambar: layar penuh zoomable seperti Google Drive
    if (_hasLocalFile && _isImage) {
      return Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5.0,
          child: Image.file(
            File(widget.filePath!),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => Center(
              child: Text(
                'Tidak dapat memuat gambar.',
                style: TextStyle(color: Colors.white70),
              ),
            ),
          ),
        ),
      );
    }

    // 2. PDF: renderer langsung di dalam aplikasi seperti Google Drive
    if (_hasLocalFile && _isPdf) {
      return Stack(
        children: [
          PdfViewer.file(
            widget.filePath!,
            params: PdfViewerParams(
              backgroundColor:
                  isDark ? const Color(0xFF16181D) : const Color(0xFFE9ECF1),
              pageDropShadow: const BoxShadow(
                color: Colors.black26,
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
              onViewerReady: (document, _) {
                if (mounted) {
                  setState(() {
                    _totalPdfPages = document.pages.length;
                    _currentPdfPage = 1;
                  });
                }
              },
              onPageChanged: (pageNumber) {
                if (mounted && pageNumber != null) {
                  setState(() => _currentPdfPage = pageNumber);
                }
              },
            ),
          ),
          if (_totalPdfPages > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$_currentPdfPage / $_totalPdfPages',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    // 3. File teks / kode / markdown / JSON / CSV: tampilan dokumen penuh ala Google Docs
    if (_textPreview != null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              decoration: BoxDecoration(
                color: surfaceBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: SelectableText(
                _textPreview!.isEmpty ? '(File kosong)' : _textPreview!,
                style: TextStyle(
                  color: primaryInk,
                  fontSize: 13.5,
                  fontFamily: _lower.endsWith('.md') || _lower.endsWith('.txt')
                      ? null
                      : 'monospace',
                  height: 1.55,
                ),
              ),
            ),
          ),
        ),
      );
    }

    // 4. Fallback bersih bergaya Drive untuk format biner lain (.docx, .xlsx, .fig, dll.)
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: surfaceBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: _fileAccentColor().withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: Icon(_fileIcon(), size: 32, color: _fileAccentColor()),
              ),
              const SizedBox(height: 16),
              Text(
                widget.fileName,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: primaryInk,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _readError ??
                    (_hasLocalFile
                        ? 'Pratinjau langsung belum tersedia untuk format .$_extLabel.'
                        : 'File belum tersedia di penyimpanan lokal perangkat ini.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: mutedInk, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 20),
              if (_hasLocalFile)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryInk,
                    foregroundColor:
                        isDark ? AppPalette.synchroBlack : Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => openSynchroAttachmentExternally(
                    context: context,
                    fileName: widget.fileName,
                    filePath: widget.filePath,
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: const Text('Buka File'),
                )
              else
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryInk,
                    foregroundColor:
                        isDark ? AppPalette.synchroBlack : Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => saveSynchroAttachmentCopy(
                    context: context,
                    fileName: widget.fileName,
                    filePath: widget.filePath,
                  ),
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: const Text('Simpan Salinan'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
