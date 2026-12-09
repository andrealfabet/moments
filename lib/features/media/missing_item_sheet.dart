import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';
import '../../widgets/media_thumb.dart';

/// "Photo not found" sheet for an item deleted from the phone's gallery
/// (spec 022). **Remove from moment** drops it from its moment; **Keep as
/// missing** just closes. A restore from the gallery's trash brings it back
/// by itself.
Future<void> showMissingItemSheet(BuildContext context, MediaItem item) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _MissingItemSheet(item: item),
  );
}

class _MissingItemSheet extends StatelessWidget {
  const _MissingItemSheet({required this.item});

  final MediaItem item;

  Future<void> _remove(BuildContext context) async {
    Navigator.pop(context);
    await MomentsRepository.instance.removeFromMoment([item]);
    showAppMessage('${itemCount(1)} removed');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant, fontSize: 14);
    final name =
        item.originalName ?? (item.type == MediaType.video ? 'Video' : 'Photo');
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox.square(
                  dimension: 72,
                  child: MissingTile(radius: 8),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Photo not found',
                        style: TextStyle(
                          fontFamily: displayFont,
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.3,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: scheme.onSurface),
                      ),
                      Text(
                        'Taken ${formatTakenAt(item.capturedAt)}',
                        style: muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              "It was deleted from your phone's gallery and is no longer in "
              'any tag.',
            ),
            const SizedBox(height: 8),
            Text(
              "Restored it from the gallery's trash? It comes back here by "
              'itself, without its tags.',
              style: muted,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => _remove(context),
              child: const Text('Remove from moment'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSurface,
                minimumSize: const Size.fromHeight(44),
              ),
              child: const Text('Keep as missing'),
            ),
          ],
        ),
      ),
    );
  }
}
