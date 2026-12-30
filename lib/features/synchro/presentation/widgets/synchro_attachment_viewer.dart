import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';

bool _isRemoteFileUrl(String? path) =>
    path != null && (path.startsWith('http://') || path.startsWith('https://'));

/// Mengunggah file ke Supabase Storage bucket `workspace-assets` (jika online & login).
/// Jika offline / mode guest / gagal upload, fallback menyimpan di direktori internal aplikasi.
Future<String?> persistPickedAttachmentPath(
  PlatformFile picked, {
  String? workspaceId,
}) async {
  Uint8List? fileBytes = picked.bytes;
  if ((fileBytes == null || fileBytes.isEmpty) &&
      !kIsWeb &&
      picked.path != null &&
      picked.path!.isNotEmpty) {
    try {
      final src = File(picked.path!);
      if (src.existsSync()) {
        fileBytes = await src.readAsBytes();
      }
    } catch (_) {}
  }

  // 1. Prioritas utama: upload langsung ke Supabase Storage (seperti Google Drive)
  if (workspaceId != null &&
      workspaceId.isNotEmpty &&
      fileBytes != null &&
      fileBytes.isNotEmpty) {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser != null) {
        final ext = picked.extension?.toLowerCase() ??
            (picked.name.contains('.')
                ? picked.name.split('.').last.toLowerCase()
                : 'bin');
        final objectPath = '$workspaceId/synchro/${const Uuid().v4()}.$ext';
        await client.storage.from('workspace-assets').uploadBinary(
              objectPath,
              fileBytes,
              fileOptions: const FileOptions(upsert: true),
            );
        return client.storage.from('workspace-assets').getPublicUrl(objectPath);
      }
    } catch (_) {
      // Fallback ke penyimpanan internal aplikasi bila offline atau Supabase belum siap.
    }
  }

  // 2. Fallback: simpan di cache internal aplikasi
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

    if (fileBytes != null && fileBytes.isNotEmpty) {
      await File(destPath).writeAsBytes(fileBytes);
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
    if (_isRemoteFileUrl(filePath)) {
      final resp = await http.get(Uri.parse(filePath!));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        bytes = resp.bodyBytes;
      } else {
        throw Exception('HTTP ${resp.statusCode}');
      }
    } else if (!kIsWeb && filePath != null && File(filePath).existsSync()) {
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
        await Process.run('explorer', [filePath]);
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

const _synchroImageExts = ['.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp'];
const _synchroTextExts = [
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

String synchroFileExtensionLabel(String fileName) {
  if (!fileName.contains('.')) return 'FILE';
  final ext = fileName.split('.').last.toUpperCase();
  return ext.length > 4 ? ext.substring(0, 4) : ext;
}

IconData synchroFileIcon(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.pdf')) return Icons.picture_as_pdf_rounded;
  if (_synchroImageExts.any(lower.endsWith)) return Icons.image_rounded;
  if (_synchroTextExts.any(lower.endsWith)) return Icons.description_rounded;
  return Icons.insert_drive_file_rounded;
}

Color synchroFileAccentColor(String fileName, {required bool isDark}) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.pdf')) {
    return isDark ? AppPalette.synchroRedFgDark : AppPalette.synchroRedFg;
  }
  if (_synchroImageExts.any(lower.endsWith)) {
    return isDark ? AppPalette.synchroBlueFgDark : AppPalette.synchroBlueFg;
  }
  if (_synchroTextExts.any(lower.endsWith)) {
    return isDark ? AppPalette.synchroPurpleFgDark : AppPalette.synchroPurpleFg;
  }
  return isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;
}

Color synchroFileAccentBg(String fileName, {required bool isDark}) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.pdf')) {
    return isDark ? AppPalette.synchroRedBgDark : AppPalette.synchroRedBg;
  }
  if (_synchroImageExts.any(lower.endsWith)) {
    return isDark ? AppPalette.synchroBlueBgDark : AppPalette.synchroBlueBg;
  }
  if (_synchroTextExts.any(lower.endsWith)) {
    return isDark ? AppPalette.synchroPurpleBgDark : AppPalette.synchroPurpleBg;
  }
  return isDark ? AppPalette.synchroSoftFillDark : AppPalette.synchroSoftFillLight;
}

class _SynchroFileViewerScreenState extends State<SynchroFileViewerScreen> {
  String? _textPreview;
  String? _readError;
  bool _loadingRemoteText = false;
  int _currentPdfPage = 1;
  int _totalPdfPages = 0;

  String get _lower => widget.fileName.toLowerCase();
  bool get _isPdf => _lower.endsWith('.pdf');
  bool get _isImage => _synchroImageExts.any(_lower.endsWith);
  bool get _isText => _synchroTextExts.any(_lower.endsWith);
  bool get _isRemote => _isRemoteFileUrl(widget.filePath);
  bool get _hasLocalFile =>
      !kIsWeb &&
      !_isRemote &&
      widget.filePath != null &&
      File(widget.filePath!).existsSync();
  bool get _hasReadableFile => _isRemote || _hasLocalFile;

  String get _extLabel => synchroFileExtensionLabel(widget.fileName);

  @override
  void initState() {
    super.initState();
    if (_isRemote && _isText) {
      _loadRemoteText();
    } else if (_hasLocalFile && _isText) {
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

  Future<void> _loadRemoteText() async {
    setState(() => _loadingRemoteText = true);
    try {
      final resp = await http.get(Uri.parse(widget.filePath!));
      if (!mounted) return;
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final rawBytes = resp.bodyBytes;
        final slice = rawBytes.length > 250 * 1024
            ? rawBytes.sublist(0, 250 * 1024)
            : rawBytes;
        setState(() {
          _textPreview = utf8.decode(slice, allowMalformed: true);
          _loadingRemoteText = false;
        });
      } else {
        setState(() {
          _readError = 'Gagal memuat file dari Supabase (HTTP ${resp.statusCode}).';
          _loadingRemoteText = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _readError = 'Gagal memuat file: $e';
        _loadingRemoteText = false;
      });
    }
  }

  IconData _fileIcon() => synchroFileIcon(widget.fileName);

  Color _fileAccentColor({required bool isDark}) =>
      synchroFileAccentColor(widget.fileName, isDark: isDark);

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
                    _isRemote
                        ? 'Tersimpan di Supabase'
                        : (_hasLocalFile
                            ? 'Tersedia di aplikasi'
                            : 'Metadata saja'),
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
    final useDarkCanvas = _isImage && _hasReadableFile;
    final canvasBg = useDarkCanvas
        ? AppPalette.synchroBgDark
        : (isDark ? AppPalette.synchroBgDark : AppPalette.synchroBgLight);
    final appBarBg = useDarkCanvas
        ? AppPalette.synchroSidebarDark
        : (isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight);
    final barFg = useDarkCanvas || isDark
        ? AppPalette.synchroWhite
        : AppPalette.synchroBlack;
    final barMuted = useDarkCanvas || isDark
        ? AppPalette.synchroMutedDark
        : AppPalette.synchroMutedLight;
    final borderColor = useDarkCanvas
        ? AppPalette.synchroBorderDark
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
            Icon(
              _fileIcon(),
              size: 20,
              color: _fileAccentColor(isDark: useDarkCanvas || isDark),
            ),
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

    // 1. Gambar: layar penuh zoomable langsung dari Supabase atau lokal
    if (_hasReadableFile && _isImage) {
      return Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5.0,
          child: _isRemote
              ? Image.network(
                  widget.filePath!,
                  fit: BoxFit.contain,
                  loadingBuilder: (_, child, progress) => progress == null
                      ? child
                      : const Center(child: CircularProgressIndicator()),
                  errorBuilder: (_, _, _) => Center(
                    child: Text(
                      'Tidak dapat memuat gambar dari Supabase.',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                )
              : Image.file(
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

    // 2. PDF: renderer langsung di dalam aplikasi dari Supabase URL atau lokal
    if (_hasReadableFile && _isPdf) {
      final params = PdfViewerParams(
        backgroundColor: isDark
            ? AppPalette.synchroBgDark
            : AppPalette.synchroBarTrackLight,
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
      );
      return Stack(
        children: [
          _isRemote
              ? PdfViewer.uri(Uri.parse(widget.filePath!), params: params)
              : PdfViewer.file(widget.filePath!, params: params),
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

    if (_loadingRemoteText) {
      return const Center(child: CircularProgressIndicator());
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
                  color: synchroFileAccentBg(widget.fileName, isDark: isDark),
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: Icon(
                  _fileIcon(),
                  size: 32,
                  color: _fileAccentColor(isDark: isDark),
                ),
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
