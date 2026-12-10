import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../theme.dart';
import '../../widgets/media_thumb.dart';
import '../media/media_viewer_screen.dart';
import 'gallery_feed.dart';

/// Soft fill of the Gallery screens (segmented control, empty mosaic cells,
/// round icon backgrounds).
Color gallerySoft(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF2E2D2A)
    : const Color(0xFFF1EFEA);

/// Dashed outline color (Untagged card).
Color galleryDash(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF77736C)
    : const Color(0xFFA8A39A);

/// Opens the media viewer at [asset], paging through [assets] (spec 022).
void openAssetViewer(BuildContext context, List<Asset> assets, Asset asset) {
  final viewable = [
    for (final a in assets)
      if (!a.missing) a,
  ];
  final index = viewable.indexOf(asset);
  if (index < 0) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MediaViewerScreen(
        items: [for (final a in viewable) a.toMediaItem()],
        initialIndex: index,
      ),
    ),
  );
}

/// The day (or month) sections as one lazy list: a header row per section,
/// then rows of four edge-to-edge tiles with 2 px gaps (spec 022).
///
/// [selection] (asset ids) puts the grid in select mode: every tile shows a
/// check circle and a tap calls [onToggle].
class GalleryGridSliver extends StatelessWidget {
  const GalleryGridSliver({
    super.key,
    required this.sections,
    required this.onTap,
    required this.onLongPress,
    this.selection,
  });

  final List<GallerySection> sections;
  final ValueChanged<Asset> onTap;
  final ValueChanged<Asset> onLongPress;
  final Set<int>? selection;

  static const columns = 4;

  @override
  Widget build(BuildContext context) {
    final rows = <Object>[];
    for (final s in sections) {
      rows.add(s);
      for (var i = 0; i < s.items.length; i += columns) {
        rows.add(s.items.sublist(i, (i + columns).clamp(0, s.items.length)));
      }
    }
    return SliverList.builder(
      itemCount: rows.length,
      itemBuilder: (context, i) {
        final row = rows[i];
        if (row is GallerySection) return GallerySectionHeader(section: row);
        final items = row as List<Asset>;
        return Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
          child: Row(
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: 2),
                Expanded(
                  child: c < items.length
                      ? AspectRatio(
                          aspectRatio: 1,
                          child: GalleryTile(
                            asset: items[c],
                            selected: selection?.contains(items[c].id),
                            onTap: () => onTap(items[c]),
                            onLongPress: () => onLongPress(items[c]),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// "Today" … on the left; moment names (or the item count) on the right.
class GallerySectionHeader extends StatelessWidget {
  const GallerySectionHeader({super.key, required this.section});

  final GallerySection section;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Row(
        children: [
          Semantics(
            header: true,
            child: Text(
              section.label,
              style: TextStyle(
                color: muted,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              section.detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: TextStyle(color: muted, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// A Gallery tile: the thumbnail (decoded at display size by [MediaThumb]),
/// a dark tag pill (tag icon + number of tags) at the bottom-left when the
/// item is tagged, and in select mode ([selected] not `null`) a check
/// circle and a 3 px ink outline when selected.
class GalleryTile extends StatelessWidget {
  const GalleryTile({
    super.key,
    required this.asset,
    required this.onTap,
    required this.onLongPress,
    this.selected,
  });

  final Asset asset;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  /// `null` outside select mode.
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = this.selected;
    final tags = asset.tagCount;
    final label = [
      asset.type == MediaType.video ? 'Video' : 'Photo',
      formatTakenAt(asset.takenAt),
      tags == 0 ? 'untagged' : (tags == 1 ? '1 tag' : '$tags tags'),
    ].join(', ');
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: ExcludeSemantics(
          child: Stack(
            fit: StackFit.expand,
            children: [
              MediaThumb(
                path: asset.path,
                storeId: asset.storeId,
                type: asset.type,
                radius: 0,
                missing: asset.missing,
              ),
              if (tags > 0)
                Positioned(left: 5, bottom: 5, child: _TagPill(count: tags)),
              if (selected == true)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: scheme.primary, width: 3),
                  ),
                ),
              if (selected != null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: selected
                      ? Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: Icon(
                            Icons.check,
                            size: 14,
                            color: scheme.onPrimary,
                          ),
                        )
                      : Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [
                              BoxShadow(color: Colors.black45, blurRadius: 2),
                            ],
                          ),
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 20,
      padding: const EdgeInsets.only(left: 4, right: 6),
      decoration: BoxDecoration(
        color: const Color(0xB8141414),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.sell_outlined, size: 12, color: Colors.white),
          const SizedBox(width: 3),
          Text(
            '$count',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w500,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Loading / end of the grid: a small spinner while the next page loads.
class GalleryLoadingFooter extends StatelessWidget {
  const GalleryLoadingFooter({super.key, required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: loading
          ? Center(
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          : null,
    );
  }
}

/// A centered message (or spinner) filling the rest of a scroll view.
class GalleryEmpty extends StatelessWidget {
  const GalleryEmpty({super.key, this.text, this.progress = false});

  final String? text;
  final bool progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 48, 40, 160),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (progress) CircularProgressIndicator(color: scheme.primary),
              if (progress && text != null) const SizedBox(height: 16),
              if (text != null)
                Text(
                  text!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tag or album shown as an album (spec 022): a 2 × 2 mosaic of the latest
/// items, the name and the count.
class CollectionCard extends StatelessWidget {
  const CollectionCard({
    super.key,
    required this.name,
    required this.count,
    required this.covers,
    required this.onTap,
    this.semanticKind = 'Tag',
  });

  final String name;
  final int count;
  final List<Asset> covers;
  final VoidCallback onTap;

  /// "Tag" or "Album", for screen readers.
  final String semanticKind;

  /// Height of the text below the mosaic (name + gap).
  static double textHeight(BuildContext context) =>
      8 + MediaQuery.textScalerOf(context).scale(16) * 1.4;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final soft = gallerySoft(context);
    Widget cell(int i) => i < covers.length
        ? MediaThumb(
            path: covers[i].path,
            storeId: covers[i].storeId,
            type: covers[i].type,
            radius: 0,
          )
        : ColoredBox(color: soft);
    final mosaic = covers.length <= 1
        ? cell(0)
        : Column(
            children: [
              for (final r in const [0, 2]) ...[
                if (r > 0) const SizedBox(height: 2),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(child: cell(r)),
                      const SizedBox(width: 2),
                      Expanded(child: cell(r + 1)),
                    ],
                  ),
                ),
              ],
            ],
          );
    return Semantics(
      button: true,
      label: '$semanticKind $name, ${itemCount(count)}',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: mosaic,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: displayFont,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatCount(count),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 2-column grid of [CollectionCard]s (tags or albums).
class CollectionGridSliver extends StatelessWidget {
  const CollectionGridSliver({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final text = CollectionCard.textHeight(context);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.crossAxisExtent - 12) / 2;
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 16,
              crossAxisSpacing: 12,
              mainAxisExtent: width + text,
            ),
            itemCount: itemCount,
            itemBuilder: itemBuilder,
          );
        },
      ),
    );
  }
}

/// Select mode header (spec 022): close, "`<n>` selected" and **Select day**.
class GallerySelectionHeader extends StatelessWidget {
  const GallerySelectionHeader({
    super.key,
    required this.count,
    required this.onClose,
    required this.onSelectDay,
    this.title,
  });

  final int count;
  final VoidCallback onClose;

  /// `null` hides **Select day**.
  final VoidCallback? onSelectDay;

  /// Shown instead of "0 selected" when nothing is selected yet.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 64,
      color: scheme.surface,
      padding: const EdgeInsets.only(left: 4, right: 4, top: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Close',
            onPressed: onClose,
            icon: const Icon(Icons.close),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                count == 0 && title != null ? title! : '$count selected',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: displayFont,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                ),
              ),
            ),
          ),
          if (onSelectDay != null)
            TextButton(
              onPressed: onSelectDay,
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSurface,
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              child: const Text('Select day'),
            ),
        ],
      ),
    );
  }
}

/// Select mode bottom bar (spec 022): **Tag** (filled) and **Add to moment**
/// (outline). There is no delete: moments never deletes gallery files.
class GallerySelectionBar extends StatelessWidget {
  const GallerySelectionBar({
    super.key,
    required this.onTag,
    required this.onAddToMoment,
  });

  /// `null` disables both buttons (nothing selected).
  final VoidCallback? onTag;
  final VoidCallback? onAddToMoment;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onTag,
                  icon: const Icon(Icons.sell_outlined, size: 20),
                  label: const Text('Tag'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onAddToMoment,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    foregroundColor: scheme.onSurface,
                    side: BorderSide(color: scheme.outline),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text(
                    'Add to moment',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
