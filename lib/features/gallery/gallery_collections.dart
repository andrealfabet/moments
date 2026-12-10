import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/dashed_border.dart';
import '../tag/tag_detail_screen.dart';
import 'gallery_feed.dart';
import 'gallery_grid_screen.dart';
import 'gallery_widgets.dart';

/// Gallery › group by Tags (spec 022): the dashed "Untagged" card with
/// **Tag now**, then every tag as an album (2 × 2 mosaic, name, count);
/// a tag opens Tag detail.
class TagAlbumsSliver extends StatefulWidget {
  const TagAlbumsSliver({super.key});

  @override
  State<TagAlbumsSliver> createState() => _TagAlbumsSliverState();
}

class _TagAlbumsSliverState extends State<TagAlbumsSliver> {
  final _repo = MomentsRepository.instance;
  late Future<(GalleryCounts, List<TagAlbum>)> _data = _load();

  @override
  void initState() {
    super.initState();
    _repo.revision.addListener(_reload);
  }

  @override
  void dispose() {
    _repo.revision.removeListener(_reload);
    super.dispose();
  }

  Future<(GalleryCounts, List<TagAlbum>)> _load() async =>
      (await _repo.galleryCounts(), await _repo.tagAlbums());

  void _reload() => setState(() => _data = _load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(GalleryCounts, List<TagAlbum>)>(
      future: _data,
      builder: (context, snap) {
        final data = snap.data;
        if (data == null) {
          return snap.hasError
              ? const GalleryEmpty(text: 'Could not read your tags.')
              : const GalleryEmpty(progress: true);
        }
        final (counts, tags) = data;
        return SliverMainAxisGroup(
          slivers: [
            if (counts.untagged > 0)
              SliverToBoxAdapter(
                child: _UntaggedCard(
                  count: counts.untagged,
                  onTagNow: () => openUntagged(context),
                ),
              ),
            if (tags.isEmpty)
              const GalleryEmpty(text: 'No tags yet.')
            else
              CollectionGridSliver(
                itemCount: tags.length,
                itemBuilder: (context, i) {
                  final tag = tags[i];
                  return CollectionCard(
                    name: tag.name,
                    count: tag.count,
                    covers: tag.covers,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TagDetailScreen(tag: tag.name),
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

/// "Untagged — 1,204 items without a tag" + **Tag now**, dashed.
class _UntaggedCard extends StatelessWidget {
  const _UntaggedCard({required this.count, required this.onTagNow});

  final int count;
  final VoidCallback onTagNow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(12);
    final items = galleryItemCount(count);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: DashedBorder(
        color: galleryDash(context),
        radius: radius,
        width: 1.5,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTagNow,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Icon(Icons.sell_outlined, size: 22, color: scheme.onSurface),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Untagged',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$items without a tag',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: onTagNow,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    child: const Text('Tag now'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Gallery › group by Albums (spec 022): the phone's folders as 2-column
/// album cards; an album opens its grid.
class GalleryAlbumsSliver extends StatefulWidget {
  const GalleryAlbumsSliver({super.key});

  @override
  State<GalleryAlbumsSliver> createState() => _GalleryAlbumsSliverState();
}

class _GalleryAlbumsSliverState extends State<GalleryAlbumsSliver> {
  final _repo = MomentsRepository.instance;
  late Future<List<GalleryAlbum>> _data = _repo.galleryAlbums();

  @override
  void initState() {
    super.initState();
    _repo.revision.addListener(_reload);
  }

  @override
  void dispose() {
    _repo.revision.removeListener(_reload);
    super.dispose();
  }

  void _reload() => setState(() => _data = _repo.galleryAlbums());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<GalleryAlbum>>(
      future: _data,
      builder: (context, snap) {
        final albums = snap.data;
        if (albums == null) {
          return snap.hasError
              ? const GalleryEmpty(text: 'Could not read your albums.')
              : const GalleryEmpty(progress: true);
        }
        if (albums.isEmpty) {
          return const GalleryEmpty(text: 'No photos or videos here yet.');
        }
        return CollectionGridSliver(
          itemCount: albums.length,
          itemBuilder: (context, i) {
            final album = albums[i];
            return CollectionCard(
              name: album.name,
              count: album.count,
              covers: album.covers,
              semanticKind: 'Album',
              onTap: () => openGalleryAlbum(context, album.name),
            );
          },
        );
      },
    );
  }
}
