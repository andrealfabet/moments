import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../data/gallery/gallery_channel.dart';
import '../../data/gallery/gallery_sync.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import 'gallery_access.dart';
import 'gallery_collections.dart';
import 'gallery_feed.dart';
import 'gallery_grid_screen.dart';
import 'gallery_search.dart';
import 'gallery_selection.dart';
import 'gallery_sort_sheet.dart';
import 'gallery_widgets.dart';

/// The Gallery tab of Home (spec 022): allow access, then the search field,
/// **Days · Tags · Albums** + the sort button, and the chosen view. A
/// long-press in the day grid starts select mode (header "`<n>` selected",
/// bottom bar **Tag** / **Add to moment**).
///
/// [header] are Home's own slivers (brand row, tabs, banners); they scroll
/// with the gallery. [onSelectingChanged] tells Home to hide the capture
/// button while select mode is on.
class GalleryTab extends StatefulWidget {
  const GalleryTab({
    super.key,
    required this.header,
    required this.onSelectingChanged,
  });

  final List<Widget> header;
  final ValueChanged<bool> onSelectingChanged;

  @override
  State<GalleryTab> createState() => _GalleryTabState();
}

class _GalleryTabState extends State<GalleryTab> {
  final _repo = MomentsRepository.instance;
  final _sync = GallerySync.instance;
  final _scroll = ScrollController();
  final _selection = GallerySelection();

  /// `null` until the permission state is known.
  GalleryAccess? _access;

  /// The first scan of the gallery is running.
  bool _reading = false;
  GalleryGroup _group = GalleryGroup.days;
  GalleryOrder _order = GalleryOrder.newest;

  /// Created once the saved order is known.
  GalleryFeed? _feed;

  /// Bumped after a scan, so the Tags and Albums views read again.
  int _scanCount = 0;
  bool _wasSelecting = false;

  bool get _grid =>
      _group == GalleryGroup.days || _group == GalleryGroup.months;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _selection.addListener(_onSelection);
    _sync.access.addListener(_onAccessChanged);
    _start();
  }

  @override
  void dispose() {
    _sync.access.removeListener(_onAccessChanged);
    _feed?.dispose();
    _selection.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final (access, group, order) = (
      await readGalleryAccess(),
      await _repo.setting(galleryGroupKey),
      await _repo.setting(galleryOrderKey),
    );
    if (!mounted) return;
    setState(() {
      _access = access;
      _group = GalleryGroup.fromName(group);
      _order = GalleryOrder.fromName(order);
      _feed = GalleryFeed(initialOrder: _order)..addListener(_changed);
    });
    if (access != GalleryAccess.none) await _scanIfNeeded();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Runs the first full scan (with "Reading your gallery…") when the
  /// gallery was never read, or when [force]d after access was granted;
  /// then loads the grid.
  Future<void> _scanIfNeeded({bool force = false}) async {
    final scanned = await _repo.setting(GallerySync.lastSyncKey) != null;
    if (force || !scanned) {
      if (mounted) setState(() => _reading = !scanned);
      await _sync.sync();
      if (!mounted) return;
      setState(() {
        _reading = false;
        _scanCount++;
      });
    }
    _feed?.reset();
  }

  /// Access changed outside the tab (e.g. in Android Settings).
  void _onAccessChanged() {
    final access = _sync.access.value;
    if (_access == null || access == _access) return;
    final before = _access;
    setState(() => _access = access);
    if (access == GalleryAccess.none) {
      _selection.clear();
    } else if (before == GalleryAccess.none) {
      _scanIfNeeded();
    } else {
      _feed?.reset();
      setState(() => _scanCount++);
    }
  }

  /// **Allow access** (also from the partial-access note, to change it).
  Future<void> _allowAccess() async {
    final access = await askGalleryAccess();
    if (!mounted) return;
    setState(() => _access = access);
    if (access == GalleryAccess.none) {
      showAppMessage("Allow access to photos in your phone's settings.");
      return;
    }
    await _scanIfNeeded(force: true);
  }

  void _onScroll() {
    if (_grid && _scroll.position.extentAfter < 1200) _feed?.loadMore();
  }

  void _onSelection() {
    final selecting = _selection.active;
    if (selecting != _wasSelecting) {
      _wasSelecting = selecting;
      widget.onSelectingChanged(selecting);
    }
    _changed();
  }

  void _setGroup(GalleryGroup group) {
    if (group == _group) return;
    _selection.clear();
    setState(() => _group = group);
    _repo.setSetting(galleryGroupKey, group.name);
  }

  void _setOrder(GalleryOrder order) {
    if (order == _order) return;
    setState(() => _order = order);
    _feed?.order = order;
    _repo.setSetting(galleryOrderKey, order.name);
  }

  Future<void> _openSortSheet() => showGallerySortSheet(
    context,
    group: _group,
    order: _order,
    onChanged: (group, order) {
      _setGroup(group);
      _setOrder(order);
    },
  );

  void _onTap(Asset asset) {
    if (_selection.active) {
      _selection.toggle(asset);
    } else {
      openAssetViewer(context, _feed?.assets ?? const [], asset);
    }
  }

  void _onLongPress(Asset asset) {
    if (_selection.active) {
      _selection.toggle(asset);
    } else {
      _selection.start(asset);
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    final selecting = _selection.active;
    final sections = _feed?.sections(byMonth: _group == GalleryGroup.months);
    final scroll = CustomScrollView(
      controller: _scroll,
      slivers: [
        ...widget.header,
        if (access == null)
          const SliverToBoxAdapter(child: SizedBox.shrink())
        else if (access == GalleryAccess.none)
          GalleryAccessSliver(onAllow: _allowAccess)
        else ...[
          SliverToBoxAdapter(
            child: _SearchField(onTap: () => openGallerySearch(context)),
          ),
          SliverToBoxAdapter(
            child: _Controls(
              group: _group,
              order: _order,
              onGroup: _setGroup,
              onSort: _openSortSheet,
            ),
          ),
          if (access == GalleryAccess.partial)
            SliverToBoxAdapter(
              child: PartialAccessNote(onChange: _allowAccess),
            ),
          ..._content(sections),
        ],
      ],
    );
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selection.clear();
      },
      child: Stack(
        children: [
          Positioned.fill(child: scroll),
          if (selecting)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: GallerySelectionHeader(
                count: _selection.count,
                onClose: _selection.clear,
                onSelectDay: sections == null || sections.isEmpty
                    ? null
                    : () => _selection.selectDay(sections),
              ),
            ),
          if (selecting)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: GallerySelectionBar(
                onTag: _selection.count == 0
                    ? null
                    : () => _selection.tag(context),
                onAddToMoment: _selection.count == 0
                    ? null
                    : () => _selection.addToMoment(context),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _content(List<GallerySection>? sections) {
    if (_reading) {
      return const [
        GalleryEmpty(progress: true, text: 'Reading your gallery…'),
      ];
    }
    switch (_group) {
      case GalleryGroup.tags:
        return [
          TagAlbumsSliver(key: ValueKey(_scanCount)),
          const SliverToBoxAdapter(child: SizedBox(height: 140)),
        ];
      case GalleryGroup.albums:
        return [
          GalleryAlbumsSliver(key: ValueKey(_scanCount)),
          const SliverToBoxAdapter(child: SizedBox(height: 140)),
        ];
      case GalleryGroup.days:
      case GalleryGroup.months:
        final feed = _feed;
        if (feed == null || sections == null || !feed.loaded) {
          return const [GalleryEmpty(progress: true)];
        }
        if (feed.assets.isEmpty) {
          return const [GalleryEmpty(text: 'No photos or videos here yet.')];
        }
        return [
          GalleryGridSliver(
            sections: sections,
            selection: _selection.ids,
            onTap: _onTap,
            onLongPress: _onLongPress,
          ),
          SliverToBoxAdapter(
            child: GalleryLoadingFooter(loading: feed.loading),
          ),
          // Room for the capture button / the select bar.
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ];
    }
  }
}

/// "Search tags, moments, dates": a 52 px pill that opens the search.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const shape = StadiumBorder();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Semantics(
        button: true,
        label: 'Search tags, moments, dates',
        child: Material(
          color: scheme.surfaceContainer,
          shape: shape.copyWith(side: BorderSide(color: scheme.outline)),
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: SizedBox(
              height: 52,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      Icon(Icons.search, size: 22, color: scheme.onSurface),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Search tags, moments, dates',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Segmented **Days · Tags · Albums** and the sort button ("Newest" /
/// "Oldest"). Months shows Days as active.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.group,
    required this.order,
    required this.onGroup,
    required this.onSort,
  });

  final GalleryGroup group;
  final GalleryOrder order;
  final ValueChanged<GalleryGroup> onGroup;
  final VoidCallback onSort;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = group == GalleryGroup.months ? GalleryGroup.days : group;
    Widget segment(GalleryGroup g, String label) {
      final selected = g == active;
      return Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Months is a kind of Days: tapping Days keeps it.
          onTap: selected ? null : () => onGroup(g),
          child: SizedBox(
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? scheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? scheme.onPrimary : scheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final orderLabel = order == GalleryOrder.newest ? 'Newest' : 'Oldest';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
      child: Row(
        children: [
          Semantics(
            container: true,
            label: 'Group by',
            child: Stack(
              children: [
                Positioned.fill(
                  top: 2,
                  bottom: 2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: gallerySoft(context),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      segment(GalleryGroup.days, 'Days'),
                      const SizedBox(width: 2),
                      segment(GalleryGroup.tags, 'Tags'),
                      const SizedBox(width: 2),
                      segment(GalleryGroup.albums, 'Albums'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          Semantics(
            label: 'Sort and group, $orderLabel first',
            button: true,
            excludeSemantics: true,
            child: TextButton.icon(
              onPressed: onSort,
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSurface,
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              icon: const Icon(Icons.swap_vert, size: 18),
              label: Text(orderLabel),
            ),
          ),
        ],
      ),
    );
  }
}
