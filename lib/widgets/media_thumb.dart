import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../theme.dart';
import 'dashed_border.dart';

/// Square-ish thumbnail that decodes images at display size only (NFR-13).
/// Videos and files show a light placeholder instead of decoding frames.
/// A [missing] item (deleted from the phone's gallery, spec 022) shows a
/// [MissingTile] instead.
class MediaThumb extends StatelessWidget {
  const MediaThumb({
    super.key,
    required this.path,
    required this.type,
    this.radius = 8,
    this.missing = false,
  });

  final String? path;
  final MediaType? type;
  final double radius;
  final bool missing;

  @override
  Widget build(BuildContext context) {
    if (missing) return MissingTile(radius: radius);
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (path == null) {
            return ColoredBox(color: scheme.outline.withValues(alpha: 0.4));
          }
          if (type == MediaType.photo) {
            final dpr = MediaQuery.devicePixelRatioOf(context);
            final width = constraints.maxWidth.isFinite
                ? (constraints.maxWidth * dpr).round()
                : 600;
            return Image.file(
              File(path!),
              fit: BoxFit.cover,
              cacheWidth: width,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) =>
                  _Placeholder(icon: Icons.broken_image_outlined),
            );
          }
          return _Placeholder(
            icon: type == MediaType.video
                ? Icons.play_arrow_rounded
                : Icons.insert_drive_file_outlined,
          );
        },
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: dark ? const Color(0xFF2A2927) : const Color(0xFF1F1E1C),
      child: Center(child: Icon(icon, color: Colors.white, size: 28)),
    );
  }
}

/// Screen-reader label of a missing item (spec 022).
const missingSemanticLabel = 'Missing photo — deleted from the gallery';

/// Tile of an item deleted from the phone's gallery (spec 022): soft
/// background, 1.5 px dashed border, crossed-image icon and "Missing".
///
/// Its content is excluded from semantics; the caller labels the tile with
/// [missingSemanticLabel] where it is tappable.
class MissingTile extends StatelessWidget {
  const MissingTile({super.key, this.radius = 8});

  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final shape = BorderRadius.circular(radius);
    return ExcludeSemantics(
      child: DashedBorder(
        color: dark ? const Color(0xFF77736C) : const Color(0xFFA8A39A),
        radius: shape,
        width: 1.5,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: dark ? AppColors.darkRaised : const Color(0xFFF1EFEA),
            borderRadius: shape,
          ),
          child: SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.hide_image_outlined, color: muted, size: 24),
                    const SizedBox(height: 4),
                    Text(
                      'Missing',
                      style: TextStyle(
                        color: muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
