import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/gallery/gallery_channel.dart';
import '../../data/gallery/media_source.dart';
import 'gallery_widgets.dart';

/// The current gallery access; [GalleryAccess.none] when the platform has no
/// gallery channel (tests, other platforms).
Future<GalleryAccess> readGalleryAccess() async {
  try {
    return await galleryChannel.permissionState();
  } on PlatformException {
    return GalleryAccess.none;
  } on MissingPluginException {
    return GalleryAccess.none;
  }
}

/// Shows the Android permission dialog and returns the access afterwards.
Future<GalleryAccess> askGalleryAccess() async {
  try {
    return await galleryChannel.requestPermission();
  } on PlatformException {
    return GalleryAccess.none;
  } on MissingPluginException {
    return GalleryAccess.none;
  }
}

/// Gallery tab before the permission (spec 022): tag icon, "Tag your whole
/// gallery", three points, the partial-access note and **Allow access**.
class GalleryAccessSliver extends StatelessWidget {
  const GalleryAccessSliver({super.key, required this.onAllow});

  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final soft = gallerySoft(context);
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: soft, shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: scheme.onSurface),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 15, height: 1.45),
            ),
          ),
        ],
      ),
    );
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 40, 28, 0),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: soft, shape: BoxShape.circle),
              child: Icon(
                Icons.sell_outlined,
                size: 30,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(
                'Tag your whole gallery',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontSize: 26),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Your phone's gallery sorts photos only by date and album. "
              'Let moments see them and you can add your own tags.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 15,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 28),
            point(
              Icons.sell_outlined,
              'Tag any photo or video — one at a time or many at once.',
            ),
            point(
              Icons.search,
              'Find them again by tag, not only by date or album.',
            ),
            point(
              Icons.photo_library_outlined,
              'Nothing is copied: photos stay in your gallery, moments keeps '
              'only the tags.',
            ),
            const Spacer(),
            const SizedBox(height: 16),
            Text(
              'If you allow only some photos, the Gallery tab shows only '
              'those.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onAllow, child: const Text('Allow access')),
            // Keeps the button clear of the capture button.
            const SizedBox(height: 120),
          ],
        ),
      ),
    );
  }
}

/// Partial access (spec 022): a small note and the button again, to change
/// which photos moments may see.
class PartialAccessNote extends StatelessWidget {
  const PartialAccessNote({super.key, required this.onChange});

  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Showing only the photos you allowed.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: onChange,
            style: TextButton.styleFrom(
              foregroundColor: scheme.onSurface,
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Allow access'),
          ),
        ],
      ),
    );
  }
}
