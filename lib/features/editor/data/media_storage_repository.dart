import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:notify/core/config/supabase_config.dart';

/// Abstraksi penyimpanan file/gambar agar mudah diuji tanpa Supabase Storage.
abstract class MediaStorageGateway {
  Future<String> uploadBytes({
    required String path,
    required Uint8List bytes,
    required String contentType,
  });
}

/// Implementasi penyimpanan media menggunakan Supabase Storage (`workspace-assets`).
class SupabaseMediaStorageGateway implements MediaStorageGateway {
  SupabaseMediaStorageGateway(this._client);

  final SupabaseClient _client;
  static const String bucket = 'workspace-assets';

  @override
  Future<String> uploadBytes({
    required String path,
    required Uint8List bytes,
    required String contentType,
  }) async {
    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    return _client.storage.from(bucket).getPublicUrl(path);
  }
}

/// Fallback lokal saat offline atau Supabase belum dikonfigurasi.
class LocalMediaStorageGateway implements MediaStorageGateway {
  @override
  Future<String> uploadBytes({
    required String path,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final target = File('${docsDir.path}/notify_media/$path');
    await target.parent.create(recursive: true);
    await target.writeAsBytes(bytes, flush: true);
    return target.path;
  }
}

class MediaStorageRepository {
  const MediaStorageRepository(this._gateway);

  final MediaStorageGateway _gateway;

  Future<String> upload({
    required String path,
    required Uint8List bytes,
    required String contentType,
  }) {
    return _gateway.uploadBytes(
      path: path,
      bytes: bytes,
      contentType: contentType,
    );
  }
}

final mediaStorageGatewayProvider = Provider<MediaStorageGateway>((ref) {
  if (SupabaseConfig.isConfigured &&
      Supabase.instance.client.auth.currentUser != null) {
    return SupabaseMediaStorageGateway(Supabase.instance.client);
  }
  return LocalMediaStorageGateway();
});

final mediaStorageRepositoryProvider = Provider<MediaStorageRepository>((ref) {
  return MediaStorageRepository(ref.watch(mediaStorageGatewayProvider));
});
