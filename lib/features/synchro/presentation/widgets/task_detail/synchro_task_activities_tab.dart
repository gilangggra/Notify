import 'package:material_ui/material_ui.dart';

import 'package:notify/features/synchro/domain/synchro_models.dart';
import 'package:notify/features/synchro/presentation/widgets/synchro_style_tokens.dart';

/// Tab Activities pada halaman Detail Tugas.
class SynchroTaskActivitiesTab extends StatelessWidget {
  const SynchroTaskActivitiesTab({
    super.key,
    required this.activities,
    required this.cardBg,
    required this.borderColor,
    required this.primaryInk,
    required this.mutedInk,
  });

  final List<SynchroActivityModel> activities;
  final Color cardBg;
  final Color borderColor;
  final Color primaryInk;
  final Color mutedInk;

  @override
  Widget build(BuildContext context) {
    if (activities.isEmpty) {
      return Container(
        key: const ValueKey('activities_tab'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Text(
          'Belum ada aktivitas tercatat untuk tugas ini.',
          style: TextStyle(color: mutedInk, fontSize: 13),
        ),
      );
    }

    return Column(
      key: const ValueKey('activities_tab'),
      children: [
        for (final act in activities)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                SynchroAvatarStack(
                  names: [act.actorName],
                  size: 24,
                  maxVisible: 1,
                  showOverflowCount: false,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: TextStyle(color: primaryInk, fontSize: 12.5),
                      children: [
                        TextSpan(
                          text: act.actorName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: ' ${act.actionText} '),
                        TextSpan(
                          text: act.targetTitle,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
