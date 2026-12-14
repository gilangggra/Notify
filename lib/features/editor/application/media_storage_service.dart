import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:notify/features/editor/data/media_storage_repository.dart';

/// Hasil unggah media/lampiran yang siap disisipkan ke dokumen editor.
class MediaUploadResult {
  const MediaUploadResult({
    required this.url,
    required this.fileName,
    required this.isImage,
  });

  final String url;
  final String fileName;
  final bool isImage;
}

/// Service / UseCase untuk memvalidasi, menentukan path/MIME, dan mengunggah media.
class MediaStorageService {
  const MediaStorageService(
    this._repository, {
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final MediaStorageRepository _repository;
  final Uuid _uuid;

  static const Set<String> _imageExtensions = {
    'png',
    'jpg',
    'jpeg',
    'gif',
    'webp',
    'bmp',
  };

  static const Map<String, String> _mimeTypes = {
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'bmp': 'image/bmp',
    'pdf': 'application/pdf',
    'txt': 'text/plain',
    'md': 'text/markdown',
    'json': 'application/json',
    'csv': 'text/csv',
    'zip': 'application/zip',
  };

  bool isImageExtension(String ext) =>
      _imageExtensions.contains(ext.toLowerCase());

  String resolveExtension(String fileName) {
    final idx = fileName.lastIndexOf('.');
    if (idx == -1 || idx == fileName.length - 1) return 'bin';
    return fileName.substring(idx + 1).toLowerCase();
  }

  String resolveContentType(String ext) =>
      _mimeTypes[ext.toLowerCase()] ?? 'application/octet-stream';

  Future<MediaUploadResult> uploadFile({
    required String workspaceId,
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty) {
      throw const FormatException('File kosong tidak dapat diunggah.');
    }
    final cleanName = fileName.trim();
    if (cleanName.isEmpty) {
      throw const FormatException('Nama file tidak valid.');
    }

    final ext = resolveExtension(cleanName);
    final storagePath = '$workspaceId/${_uuid.v4()}.$ext';
    final url = await _repository.upload(
      path: storagePath,
      bytes: bytes,
      contentType: resolveContentType(ext),
    );

    return MediaUploadResult(
      url: url,
      fileName: cleanName,
      isImage: isImageExtension(ext),
    );
  }
}

final mediaStorageServiceProvider = Provider<MediaStorageService>((ref) {
  return MediaStorageService(ref.watch(mediaStorageRepositoryProvider));
});
