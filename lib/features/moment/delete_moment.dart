import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/black_hole.dart';

/// Red used for destructive actions (spec 016).
const deleteRed = Color(0xFFE53935);

/// Confirms, then deletes [moment] behind the black-hole animation
/// (spec 017). Returns `true` when it was deleted.
///
/// The moment loses its diary page and voice notes; its [items] stay in
/// Gallery with their tags, and in the phone's gallery (spec 022).
///
/// [whileCovered] runs after the delete while the screen is still covered,
/// e.g. to close the moment's screen.
Future<bool> confirmDeleteMoment(
  BuildContext context,
  Moment moment, {
  required int items,
  VoidCallback? whileCovered,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) {
      final body = Theme.of(context).textTheme.bodyMedium;
      const bold = TextStyle(fontWeight: FontWeight.w600);
      return AlertDialog(
        title: const Text('Delete moment?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('"${moment.name}" and its diary page will be deleted.'),
            if (items > 0) ...[
              const SizedBox(height: 12),
              Text.rich(
                TextSpan(
                  style: body,
                  children: [
                    const TextSpan(text: 'Its '),
                    TextSpan(
                      text: '${itemCount(items)} stay in Gallery',
                      style: bold,
                    ),
                    const TextSpan(
                      text: " with their tags, and in your phone's gallery.",
                    ),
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
  await playBlackHole(
    context,
    whileCovered: () async {
      await repo.deleteMoment(moment.id);
      whileCovered?.call();
    },
  );
  showAppMessage('Moment deleted');
  return true;
}

/// Asks whether to remove [count] items from their moment (spec 022). Only
/// the links go: the items stay in Gallery with their tags, and in the
/// phone's gallery. Resolves to `true` when confirmed.
Future<bool> confirmRemoveFromMoment(BuildContext context, int count) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) {
      final body = Theme.of(context).textTheme.bodyMedium;
      return AlertDialog(
        title: Text(
          count == 1
              ? 'Remove this item from this moment?'
              : 'Remove $count items from this moment?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                style: body,
                children: const [
                  TextSpan(text: 'They stay in '),
                  TextSpan(
                    text: 'Gallery with their tags',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: ", and in your phone's gallery."),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text('Only this moment changes.'),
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
            child: const Text('Remove'),
          ),
        ],
      );
    },
  );
  return ok == true;
}
