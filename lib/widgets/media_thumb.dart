import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/gallery/media_source.dart';
import '../data/models.dart';
import '../theme.dart';
import 'dashed_border.dart';

/// Square-ish thumbnail that decodes images at display size only (NFR-13).
/// Photos of the app and photos and videos of the phone's gallery
/// ([storeId], spec 022) show a real thumbnail; gallery videos get a play
/// icon on top. App videos and files show a light placeholder instead of
/// decoding frames. A [missing] item (deleted from the phone's gallery)
/// shows a [MissingTile] instead.
class MediaThumb extends StatelessWidget {
  const MediaThumb({
    super.key,
    required this.path,
    required this.type,
    this.storeId,
    this.radius = 8,
    this.missing = false,
  });

  /// File of an app item; empty (or `null`) for a gallery item.
  final String? path;
  final MediaType? type;

  /// MediaStore id of a gallery item (spec 022).
  final int? storeId;
  final double radius;
  final bool missing;

  @override
  Widget build(BuildContext context) {
    if (missing) return MissingTile(radius: radius);
    final scheme = Theme.of(context).colorScheme;
    final path = this.path ?? '';
    final gallery = storeId != null && path.isEmpty;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (path.isEmpty && !gallery) {
            return ColoredBox(color: scheme.outline.withValues(alpha: 0.4));
          }
          final video = type == MediaType.video;
          if (type == MediaType.photo || (video && gallery)) {
            final dpr = MediaQuery.devicePixelRatioOf(context);
            final side = math.max(
              constraints.maxWidth.isFinite ? constraints.maxWidth : 0.0,
              constraints.maxHeight.isFinite ? constraints.maxHeight : 0.0,
            );
            final px = side > 0 ? (side * dpr).round() : 600;
            final image = Image(
              image: mediaImage(
                path: path,
                storeId: storeId,
                type: type!,
                px: px,
              ),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => _Placeholder(
                icon: video
                    ? Icons.play_arrow_rounded
                    : Icons.broken_image_outlined,
              ),
            );
            if (!video) return image;
            return Stack(
              fit: StackFit.expand,
              children: [
                image,
                const Center(child: _PlayBadge()),
              ],
            );
          }
          return _Placeholder(
            icon: video
                ? Icons.play_arrow_rounded
                : Icons.insert_drive_file_outlined,
          );
        },
      ),
    );
  }
}

/// Play icon on a video thumbnail: a small dark circle, readable on any
/// frame.
class _PlayBadge extends StatelessWidget {
  const _PlayBadge();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        final size = (side.isFinite ? side * 0.36 : 32.0).clamp(16.0, 40.0);
        return Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            color: Colors.black45,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.play_arrow_rounded,
            color: Colors.white,
            size: size * 0.7,
          ),
        );
      },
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
