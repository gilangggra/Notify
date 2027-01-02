import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';

/// Bagian Cover Banner (preset gradien atau gambar lokal/URL) untuk Detail Tugas.
class SynchroTaskCoverSection extends ConsumerWidget {
  const SynchroTaskCoverSection({
    super.key,
    required this.task,
    required this.coverValue,
    required this.canEdit,
    required this.softFill,
    required this.borderColor,
    required this.mutedInk,
  });

  final SynchroTaskModel task;
  final String? coverValue;
  final bool canEdit;
  final Color softFill;
  final Color borderColor;
  final Color mutedInk;

  Future<void> _pickCoverImage(WidgetRef ref) async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final picked = res.files.first;
    final savedPath = await persistPickedAttachmentPath(
      picked,
      workspaceId: task.workspaceId,
    );
    if (savedPath == null || savedPath.isEmpty) return;
    await ref
        .read(taskCoverImagesProvider.notifier)
        .setCover(task.id, savedPath);
  }

  Widget _buildMenuButton(WidgetRef ref, {required Widget child}) {
    return PopupMenuButton<String>(
      tooltip: 'Atur Cover',
      onSelected: (value) async {
        if (value == 'upload') {
          await _pickCoverImage(ref);
        } else if (value == 'remove') {
          await ref
              .read(taskCoverImagesProvider.notifier)
              .removeCover(task.id);
        } else if (value.startsWith('preset:')) {
          await ref
              .read(taskCoverImagesProvider.notifier)
              .setCover(task.id, value);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'upload',
          child: Row(
            children: [
              Icon(Icons.upload_outlined, size: 17),
              SizedBox(width: 8),
              Text('Unggah Gambar Cover'),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'preset:synchro_wave',
          child: Text('Preset: Synchro Dark Wave'),
        ),
        const PopupMenuItem(
          value: 'preset:coral_dusk',
          child: Text('Preset: Coral Dusk'),
        ),
        const PopupMenuItem(
          value: 'preset:slate_grid',
          child: Text('Preset: Slate Minimal'),
        ),
        if (coverValue != null) ...[
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'remove',
            child: Text('Hapus Cover'),
          ),
        ],
      ],
      child: child,
    );
  }

  Widget _buildCoverBackdrop(String value) {
    if (value.startsWith('preset:')) {
      final colors = switch (value) {
        'preset:coral_dusk' => const [
            Color(0xFF1F1624),
            Color(0xFF7C2D12),
            Color(0xFFFF6B35),
          ],
        'preset:slate_grid' => const [
            Color(0xFF18181B),
            Color(0xFF3F3F46),
            Color(0xFF52525B),
          ],
        _ => const [
            Color(0xFF0A1926),
            Color(0xFF164E63),
            Color(0xFF9A3412),
          ],
      };
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -24,
              top: -28,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              left: 36,
              bottom: -36,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppPalette.synchroOrange.withValues(alpha: 0.16),
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return Image.network(
        value,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(color: softFill),
      );
    }
    if (!kIsWeb && File(value).existsSync()) {
      return Image.file(
        File(value),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(color: softFill),
      );
    }
    return Container(color: softFill);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = coverValue;
    if (value == null || value.isEmpty) {
      if (!canEdit) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.centerLeft,
        child: _buildMenuButton(
          ref,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: softFill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 18,
                  color: mutedInk,
                ),
                const SizedBox(width: 6),
                Text(
                  'Add cover',
                  style: TextStyle(
                    color: mutedInk,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 132,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildCoverBackdrop(value),
            if (canEdit)
              Positioned(
                right: 10,
                top: 10,
                child: _buildMenuButton(
                  ref,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.photo_camera_outlined,
                          size: 14,
                          color: Colors.white,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Cover',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
