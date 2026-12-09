import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/repository.dart';
import 'gallery_feed.dart';
import 'gallery_selection.dart';
import 'gallery_widgets.dart';

/// Settings keys of the Gallery tab (spec 022).
const galleryGroupKey = 'gallery.group';
const galleryOrderKey = 'gallery.order';

/// The order chosen in the Sort and group sheet.
Future<GalleryOrder> savedGalleryOrder() async => GalleryOrder.fromName(
  await MomentsRepository.instance.setting(galleryOrderKey),
);

/// Opens the items without a tag, select mode on (Gallery › Tags › Tag now).
Future<void> openUntagged(BuildContext context) async {
  final order = await savedGalleryOrder();
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => GalleryGridScreen(untaggedOnly: true, order: order),
    ),
  );
}

/// Opens one album of the phone's gallery as a day grid (Gallery › Albums).
Future<void> openGalleryAlbum(BuildContext context, String album) async {
  final order = await savedGalleryOrder();
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => GalleryGridScreen(album: album, order: order),
    ),
  );
}

/// The Gallery day grid of one album or of the untagged items, with the
/// same tiles, viewer and long-press select as the Gallery tab.
class GalleryGridScreen extends StatefulWidget {
  const GalleryGridScreen({
    super.key,
    this.album,
    this.untaggedOnly = false,
    this.order = GalleryOrder.newest,
  });

  final String? album;

  /// Only items without a tag; select mode is on from the start.
  final bool untaggedOnly;
  final GalleryOrder order;

  @override
  State<GalleryGridScreen> createState() => _GalleryGridScreenState();
}

class _GalleryGridScreenState extends State<GalleryGridScreen> {
  late final _feed = GalleryFeed(
    album: widget.album,
    untaggedOnly: widget.untaggedOnly,
    initialOrder: widget.order,
  );
  final _selection = GallerySelection();
  final _scroll = ScrollController();

  String get _title => widget.album ?? 'Untagged';

  @override
  void initState() {
    super.initState();
    _feed.addListener(_changed);
    _selection.addListener(_changed);
    _scroll.addListener(_onScroll);
    if (widget.untaggedOnly) _selection.start();
    _feed.reset();
  }

  @override
  void dispose() {
    _feed.dispose();
    _selection.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  void _onScroll() {
    if (_scroll.position.extentAfter < 1200) _feed.loadMore();
  }

  void _onTap(Asset asset) {
    if (_selection.active) {
      _selection.toggle(asset);
    } else {
      openAssetViewer(context, _feed.assets, asset);
    }
  }

  void _onLongPress(Asset asset) {
    if (_selection.active) {
      _selection.toggle(asset);
    } else {
      _selection.start(asset);
    }
  }

  Future<void> _tag() async {
    await _selection.tag(context);
    // Tagged items leave the untagged list: start over with nothing picked.
    if (widget.untaggedOnly && mounted) {
      _selection
        ..clear()
        ..start();
    }
  }

  @override
  Widget build(BuildContext context) {
    final selecting = _selection.active;
    final sections = _feed.sections(byMonth: false);
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selection.clear();
      },
      child: Scaffold(
        appBar: selecting
            ? PreferredSize(
                preferredSize: const Size.fromHeight(64),
                child: SafeArea(
                  bottom: false,
                  child: GallerySelectionHeader(
                    count: _selection.count,
                    title: _title,
                    onClose: _selection.clear,
                    onSelectDay: sections.isEmpty
                        ? null
                        : () => _selection.selectDay(sections),
                  ),
                ),
              )
            : AppBar(
                title: Text(
                  _title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
        body: CustomScrollView(
          controller: _scroll,
          slivers: [
            if (!_feed.loaded)
              const GalleryEmpty(progress: true)
            else if (_feed.assets.isEmpty)
              GalleryEmpty(
                text: widget.untaggedOnly
                    ? 'Every photo and video has a tag.'
                    : 'No photos or videos here yet.',
              )
            else ...[
              GalleryGridSliver(
                sections: sections,
                selection: _selection.ids,
                onTap: _onTap,
                onLongPress: _onLongPress,
              ),
              SliverToBoxAdapter(
                child: GalleryLoadingFooter(loading: _feed.loading),
              ),
            ],
          ],
        ),
        bottomNavigationBar: selecting
            ? GallerySelectionBar(
                onTag: _selection.count == 0 ? null : _tag,
                onAddToMoment: _selection.count == 0
                    ? null
                    : () => _selection.addToMoment(context),
              )
            : null,
      ),
    );
  }
}
