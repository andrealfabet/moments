import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/black_hole.dart';

/// Red used for destructive actions (spec 016).
const deleteRed = Color(0xFFE53935);

/// Icon of the Unsorted moment (spec 021).
const unsortedIcon = Icons.inbox_outlined;

/// Confirms, then deletes [moment] behind the black-hole animation
/// (spec 017). Returns `true` when it was deleted.
///
/// A normal moment loses its diary page; its [items] move into the Unsorted
/// moment with their tags. The Unsorted moment itself is deleted with its
/// items, and with the tags no other item uses (spec 021).
///
/// [whileCovered] runs after the delete while the screen is still covered,
/// e.g. to close the moment's screen.
Future<bool> confirmDeleteMoment(
  BuildContext context,
  Moment moment, {
  required int items,
  VoidCallback? whileCovered,
}) async {
  final unsorted = moment.isUnsorted;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) {
      final body = Theme.of(context).textTheme.bodyMedium;
      const bold = TextStyle(fontWeight: FontWeight.w600);
      return AlertDialog(
        title: Text(unsorted ? 'Delete Unsorted?' : 'Delete moment?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: unsorted
              ? [
                  Text.rich(
                    TextSpan(
                      style: body,
                      children: [
                        const TextSpan(text: 'Its '),
                        TextSpan(
                          text:
                              '${itemCount(items)} will be deleted permanently',
                          style: bold,
                        ),
                        const TextSpan(text: '.'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Tags used only by these items are deleted too. '
                    'Tags still used in other moments stay.',
                  ),
                ]
              : [
                  Text('"${moment.name}" and its diary page will be deleted.'),
                  if (items > 0) ...[
                    const SizedBox(height: 12),
                    Text.rich(
                      TextSpan(
                        style: body,
                        children: [
                          const TextSpan(text: 'Its '),
                          TextSpan(
                            text: '${itemCount(items)} move to Unsorted',
                            style: bold,
                          ),
                          const TextSpan(text: ' with their tags.'),
                        ],
                      ),
                    ),
                  ],
                ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: deleteRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 40),
            ),
            child: const Text('Delete'),
          ),
        ],
      );
    },
  );
  if (ok != true || !context.mounted) return false;
  final repo = MomentsRepository.instance;
  var moved = 0;
  await playBlackHole(
    context,
    whileCovered: () async {
      if (unsorted) {
        await repo.deleteMoment(moment.id);
      } else {
        moved = await repo.deleteMomentToUnsorted(moment.id);
      }
      whileCovered?.call();
    },
  );
  showAppMessage(
    unsorted
        ? 'Unsorted deleted'
        : moved > 0
        ? 'Moment deleted · ${itemCount(moved)} moved to Unsorted'
        : 'Moment deleted',
  );
  return true;
}
