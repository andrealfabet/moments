import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/gallery/gallery_channel.dart';
import '../../data/gallery/gallery_sync.dart';
import '../../data/gallery/media_source.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';
import '../../widgets/media_thumb.dart';

/// Opens the in-app gallery picker (spec 022, Capture › Gallery). Asks for
/// gallery access first; without it the picker does not open and a message
/// explains why. Returns the draft items that were added (empty when none).
Future<List<MediaItem>> openGalleryPicker(BuildContext context) async {
  var access = GalleryAccess.none;
  var justGranted = false;
  try {
    access = await galleryChannel.permissionState();
    if (access == GalleryAccess.none) {
      access = await galleryChannel.requestPermission();
      justGranted = access != GalleryAccess.none;
    }
  } on PlatformException {
    access = GalleryAccess.none;
  } on MissingPluginException {
    access = GalleryAccess.none;
  }
  if (!context.mounted) return const [];
  if (access == GalleryAccess.none) {
    showAppMessage('Allow access to photos to pick from your gallery.');
    return const [];
  }
  final added = await Navigator.of(context).push<List<MediaItem>>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => GalleryPickerScreen(justGranted: justGranted),
    ),
  );
  return added ?? const [];
}

/// Picks photos and videos from the phone's gallery into the capture draft
/// (spec 022): album switch "Recent ▾", date sections, a 4-column grid with
/// numbered selection and **Add (n)**. Pops with the new draft items.
class GalleryPickerScreen extends StatefulWidget {
  const GalleryPickerScreen({super.key, this.justGranted = false});

  /// Access was granted just now: the gallery is read before showing it.
  final bool justGranted;

  @override
  State<GalleryPickerScreen> createState() => _GalleryPickerScreenState();
}

class _GalleryPickerScreenState extends State<GalleryPickerScreen> {
  static const _pageSize = 200;

  final _repo = MomentsRepository.instance;
  final _scroll = ScrollController();

  /// Asset ids in the order they were selected (the badge numbers).
  final List<int> _selected = [];

  List<GalleryAlbum> _albums = const [];

  /// `null` = "Recent" (every album).
  String? _album;
  List<Asset> _assets = [];
  List<_Section> _sections = const [];
  bool _reading = false;
  bool _loading = false;
  bool _hasMore = true;
  bool _adding = false;

  /// Bumped on every album switch, so a late page of the old album is
  /// dropped.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _start();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final scanned = await _repo.setting(GallerySync.lastSyncKey) != null;
    if (widget.justGranted || !scanned) {
      if (mounted) setState(() => _reading = true);
      await GallerySync.instance.sync();
      if (!mounted) return;
      setState(() => _reading = false);
    }
    await Future.wait([_loadAlbums(), _loadMore()]);
  }

  Future<void> _loadAlbums() async {
    final albums = await _repo.galleryAlbums();
    if (mounted) setState(() => _albums = albums);
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    final generation = _generation;
    setState(() => _loading = true);
    try {
      final page = await _repo.galleryAssets(
        album: _album,
        offset: _assets.length,
        limit: _pageSize,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _assets = [..._assets, ...page];
        _sections = _group(_assets);
        _hasMore = page.length == _pageSize;
      });
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 1200) _loadMore();
  }

  void _switchAlbum(String? album) {
    if (album == _album && _assets.isNotEmpty) return;
    setState(() {
      _generation++;
      _album = album;
      _assets = [];
      _sections = const [];
      _hasMore = true;
      _loading = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _loadMore();
  }

  void _toggle(Asset asset) {
    setState(() {
      if (!_selected.remove(asset.id)) _selected.add(asset.id);
    });
  }

  Future<void> _add() async {
    if (_selected.isEmpty || _adding) return;
    setState(() => _adding = true);
    try {
      final items = await _repo.addDraftAssets(List.of(_selected));
      if (mounted) Navigator.of(context).pop(items);
    } catch (_) {
      if (!mounted) return;
      setState(() => _adding = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not add. Please try again.')),
        );
    }
  }

  Future<void> _chooseAlbum() async {
    final choice = await showModalBottomSheet<_AlbumChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _AlbumSheet(albums: _albums, current: _album),
    );
    if (choice != null) _switchAlbum(choice.name);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final count = _selected.length;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close),
        ),
        titleSpacing: 0,
        title: Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _reading ? null : _chooseAlbum,
            style: TextButton.styleFrom(
              foregroundColor: scheme.onSurface,
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    _album ?? 'Recent',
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
                const SizedBox(width: 2),
                const Icon(Icons.arrow_drop_down, size: 24),
              ],
            ),
          ),
        ),
        actions: [
          if (count > 0)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  '$count selected',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _body(scheme),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(top: BorderSide(color: scheme.outline)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: FilledButton(
              onPressed: count == 0 || _adding ? null : _add,
              child: Text(count == 0 ? 'Add' : 'Add ($count)'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(ColorScheme scheme) {
    if (_reading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: scheme.primary),
            const SizedBox(height: 16),
            Text(
              'Reading your gallery…',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15),
            ),
          ],
        ),
      );
    }
    if (_assets.isEmpty) {
      return Center(
        child: _loading || _hasMore
            ? CircularProgressIndicator(color: scheme.primary)
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Text(
                  'No photos or videos here yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 15,
                  ),
                ),
              ),
      );
    }
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        for (final section in _sections) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Semantics(
                header: true,
                child: Text(
                  section.label,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 2,
              crossAxisSpacing: 2,
            ),
            delegate: SliverChildBuilderDelegate((context, i) {
              final asset = section.items[i];
              final index = _selected.indexOf(asset.id);
              return _PickTile(
                asset: asset,
                number: index < 0 ? null : index + 1,
                onTap: () => _toggle(asset),
              );
            }, childCount: section.items.length),
          ),
        ],
        SliverToBoxAdapter(
          child: SizedBox(
            height: 64,
            child: _loading
                ? Center(
                    child: SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// One date section of the picker grid ("Today", "7 Dec 2026").
class _Section {
  const _Section(this.label, this.items);

  final String label;
  final List<Asset> items;
}

/// Groups newest-first assets by the local day they were taken.
List<_Section> _group(List<Asset> assets) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final format = DateFormat('d MMM yyyy', 'en');
  final sections = <_Section>[];
  DateTime? day;
  for (final a in assets) {
    final t = DateTime.fromMillisecondsSinceEpoch(a.takenAt);
    final d = DateTime(t.year, t.month, t.day);
    if (d != day) {
      day = d;
      sections.add(_Section(d == today ? 'Today' : format.format(d), []));
    }
    sections.last.items.add(a);
  }
  return sections;
}

/// A grid tile: selected tiles get a 3 px ink inner outline and a numbered
/// ink badge (selection order); unselected ones a hollow white circle.
class _PickTile extends StatelessWidget {
  const _PickTile({
    required this.asset,
    required this.number,
    required this.onTap,
  });

  final Asset asset;

  /// Position in the selection (1-based), `null` when not selected.
  final int? number;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = number != null;
    final video = asset.type == MediaType.video;
    final label = [
      video ? 'Video' : 'Photo',
      formatTakenAt(asset.takenAt),
      if (selected) 'selected, number $number',
    ].join(', ');
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: ExcludeSemantics(
          child: Stack(
            fit: StackFit.expand,
            children: [
              MediaThumb(
                path: asset.path,
                storeId: asset.storeId,
                type: asset.type,
                radius: 0,
              ),
              // Videos: MediaThumb draws the play badge itself.
              if (selected)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: scheme.primary, width: 3),
                  ),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: selected
                    ? Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$number',
                          style: TextStyle(
                            color: scheme.onPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.12),
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 3),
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

/// The album picked in the sheet; [name] `null` = "Recent".
class _AlbumChoice {
  const _AlbumChoice(this.name);

  final String? name;
}

/// Bottom sheet listing "Recent" (every album) and the gallery's albums.
class _AlbumSheet extends StatelessWidget {
  const _AlbumSheet({required this.albums, required this.current});

  final List<GalleryAlbum> albums;
  final String? current;

  @override
  Widget build(BuildContext context) {
    Asset? newest;
    var total = 0;
    for (final a in albums) {
      total += a.count;
      final cover = a.cover;
      if (cover != null && (newest == null || cover.takenAt > newest.takenAt)) {
        newest = cover;
      }
    }
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 8),
          children: [
            _AlbumTile(
              name: 'Recent',
              count: total,
              cover: newest,
              selected: current == null,
              onTap: () => Navigator.pop(context, const _AlbumChoice(null)),
            ),
            for (final a in albums)
              _AlbumTile(
                name: a.name,
                count: a.count,
                cover: a.cover,
                selected: current == a.name,
                onTap: () => Navigator.pop(context, _AlbumChoice(a.name)),
              ),
          ],
        ),
      ),
    );
  }
}

class _AlbumTile extends StatelessWidget {
  const _AlbumTile({
    required this.name,
    required this.count,
    required this.cover,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final int count;
  final Asset? cover;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = cover;
    return ListTile(
      onTap: onTap,
      selected: selected,
      selectedColor: scheme.onSurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: SizedBox.square(
        dimension: 48,
        child: MediaThumb(
          path: c?.path,
          storeId: c?.storeId,
          type: c?.type,
          radius: 6,
        ),
      ),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        itemCount(count).replaceFirst('$count', formatCount(count)),
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
      trailing: selected ? Icon(Icons.check, color: scheme.onSurface) : null,
    );
  }
}
