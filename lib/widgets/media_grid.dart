import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../features/media/media_viewer_screen.dart';
import 'media_thumb.dart';

/// 3-column sliver grid of media; tap opens the viewer at that item.
class MediaGrid extends StatelessWidget {
  const MediaGrid({super.key, required this.items});

  final List<MediaItem> items;

  @override
  Widget build(BuildContext context) {
    return SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        return Semantics(
          button: true,
          label: item.type == MediaType.video ? 'Video' : 'Photo',
          child: GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    MediaViewerScreen(items: items, initialIndex: i),
              ),
            ),
            child: MediaThumb(path: item.path, type: item.type, radius: 4),
          ),
        );
      },
    );
  }
}
