import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:notify/core/preferences/app_preferences.dart';
import 'package:notify/core/theme/app_theme.dart';
import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_attachment_viewer.dart';

Future<void> _pickAndSaveCoverImage(WidgetRef ref, SynchroTaskModel task) async {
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

/// Membuka bottom sheet ringkas untuk memilih/mengunggah/menghapus Cover Tugas
/// (dipanggil dari menu `⋮` di AppBar atau tombol `Cover` pada banner aktif).
Future<void> showSynchroTaskCoverPickerSheet({
  required BuildContext context,
  required WidgetRef ref,
  required SynchroTaskModel task,
  required String? currentCover,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final cardBg =
      isDark ? AppPalette.synchroCardDark : AppPalette.synchroCardLight;
  final borderColor =
      isDark ? AppPalette.synchroBorderDark : AppPalette.synchroBorderLight;
  final mutedInk =
      isDark ? AppPalette.synchroMutedDark : AppPalette.synchroMutedLight;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: cardBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: borderColor,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Atur Cover Tugas',
              style: Theme.of(sheetCtx).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
            ),
            const SizedBox(height: 10),
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: const Icon(Icons.upload_outlined, size: 20),
              title: const Text('Unggah Gambar dari Perangkat'),
              onTap: () async {
                Navigator.of(sheetCtx).pop();
                await _pickAndSaveCoverImage(ref, task);
              },
            ),
            Divider(height: 1, color: borderColor),
            const SizedBox(height: 10),
            Text(
              'Preset Gradien',
              style: TextStyle(
                color: mutedInk,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _CoverPresetTile(
                  label: 'Dark Wave',
                  colors: const [
                    Color(0xFF0A1926),
                    Color(0xFF164E63),
                    Color(0xFF9A3412),
                  ],
                  selected: currentCover == 'preset:synchro_wave',
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await ref
                        .read(taskCoverImagesProvider.notifier)
                        .setCover(task.id, 'preset:synchro_wave');
                  },
                ),
                const SizedBox(width: 8),
                _CoverPresetTile(
                  label: 'Coral Dusk',
                  colors: const [
                    Color(0xFF1F1624),
                    Color(0xFF7C2D12),
                    Color(0xFFFF6B35),
                  ],
                  selected: currentCover == 'preset:coral_dusk',
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await ref
                        .read(taskCoverImagesProvider.notifier)
                        .setCover(task.id, 'preset:coral_dusk');
                  },
                ),
                const SizedBox(width: 8),
                _CoverPresetTile(
                  label: 'Slate',
                  colors: const [
                    Color(0xFF18181B),
                    Color(0xFF3F3F46),
                    Color(0xFF52525B),
                  ],
                  selected: currentCover == 'preset:slate_grid',
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await ref
                        .read(taskCoverImagesProvider.notifier)
                        .setCover(task.id, 'preset:slate_grid');
                  },
                ),
              ],
            ),
            if (currentCover != null && currentCover.isNotEmpty) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: isDark
                      ? AppPalette.synchroRedFgDark
                      : AppPalette.synchroRedFg,
                  side: BorderSide(color: borderColor),
                ),
                onPressed: () async {
                  Navigator.of(sheetCtx).pop();
                  await ref
                      .read(taskCoverImagesProvider.notifier)
                      .removeCover(task.id);
                },
                icon: const Icon(Icons.delete_outline_rounded, size: 17),
                label: const Text('Hapus Cover'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _CoverPresetTile extends StatelessWidget {
  const _CoverPresetTile({
    required this.label,
    required this.colors,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final List<Color> colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
            border: selected
                ? Border.all(color: Colors.white, width: 2)
                : null,
          ),
          alignment: Alignment.bottomLeft,
          padding: const EdgeInsets.all(6),
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cover Banner untuk Detail Tugas. Hanya ditampilkan bila cover aktif
/// (tidak memakan ruang di atas judul bila belum dipasang; cover diatur lewat menu `⋮`).
class SynchroTaskCoverSection extends ConsumerWidget {
  const SynchroTaskCoverSection({
    super.key,
    required this.task,
    required this.coverValue,
    required this.canEdit,
    required this.softFill,
  });

  final SynchroTaskModel task;
  final String? coverValue;
  final bool canEdit;
  final Color softFill;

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
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 124,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildCoverBackdrop(value),
              if (canEdit)
                Positioned(
                  right: 10,
                  top: 10,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => showSynchroTaskCoverPickerSheet(
                      context: context,
                      ref: ref,
                      task: task,
                      currentCover: value,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.58),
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
      ),
    );
  }
}
