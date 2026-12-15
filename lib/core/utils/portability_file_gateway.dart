import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// File teks hasil pilihan user dari penyimpanan perangkat.
class PickedTextFile {
  const PickedTextFile({
    required this.name,
    required this.content,
  });

  final String name;
  final String content;
}

/// Abstraksi akses picker/saver file teks agar Import/Export mudah diuji.
abstract class PortabilityFileGateway {
  Future<PickedTextFile?> pickTextFile();
  Future<String?> saveTextFile({
    required String dialogTitle,
    required String fileName,
    required String content,
  });
}

class FilePickerPortabilityGateway implements PortabilityFileGateway {
  const FilePickerPortabilityGateway();

  @override
  Future<PickedTextFile?> pickTextFile() async {
    // Gunakan FileType.any agar file .md dan .csv tidak ter-filter abu-abu
    // di beberapa file manager Android.
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('File kosong atau gagal dibaca.');
    }
    return PickedTextFile(
      name: file.name,
      content: utf8.decode(bytes, allowMalformed: true),
    );
  }

  @override
  Future<String?> saveTextFile({
    required String dialogTitle,
    required String fileName,
    required String content,
  }) {
    return FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(content)),
    );
  }
}

final portabilityFileGatewayProvider = Provider<PortabilityFileGateway>((ref) {
  return const FilePickerPortabilityGateway();
});
