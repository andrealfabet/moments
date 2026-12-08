import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';

/// Square-ish thumbnail that decodes images at display size only (NFR-13).
/// Videos and files show a light placeholder instead of decoding frames.
class MediaThumb extends StatelessWidget {
  const MediaThumb({
    super.key,
    required this.path,
    required this.type,
    this.radius = 8,
  });

  final String? path;
  final MediaType? type;
  final double radius;

  @override
  Widget build(BuildContext context) {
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
