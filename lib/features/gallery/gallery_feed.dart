import 'dart:async';
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';

/// The photos and videos of the Gallery grid (spec 022), read page by page
/// ([pageSize] at a time) and grouped by day or month.
///
/// Reloads by itself when the data changes ([MomentsRepository.revision]),
/// keeping as many items as were already loaded so the scroll position
/// stays put.
class GalleryFeed extends ChangeNotifier {
  GalleryFeed({
    this.album,
    this.untaggedOnly = false,
    this.query,
    GalleryOrder initialOrder = GalleryOrder.newest,
  }) : _order = initialOrder {
    _repo.revision.addListener(scheduleRefresh);
  }

  static const pageSize = 200;

  /// Only this album of the phone's gallery.
  final String? album;

  /// Only items without a tag.
  final bool untaggedOnly;

  /// Reads the pages instead of the plain gallery query (Gallery search);
  /// [album] and [untaggedOnly] are then ignored.
  final GalleryPageQuery? query;

  final _repo = MomentsRepository.instance;

  GalleryOrder _order;
  List<Asset> _assets = const [];
  bool _loading = false;
  bool _loaded = false;
  bool _hasMore = true;
  bool _disposed = false;
  Timer? _refreshTimer;

  /// Bumped on every reload, so a late page of an older load is dropped.
  int _generation = 0;

  /// Unlocked moment names per `yyyy-MM-dd` of the loaded items.
  final Map<String, List<String>> _momentNames = {};

  List<GallerySection>? _sections;
  bool _sectionsByMonth = false;

  List<Asset> get assets => _assets;
  bool get loading => _loading;

  /// The first page has arrived.
  bool get loaded => _loaded;
  bool get hasMore => _hasMore;
  GalleryOrder get order => _order;

  set order(GalleryOrder value) {
    if (value == _order) return;
    _order = value;
    reset();
  }

  /// Forgets the loaded items and reads the first page again.
  void reset() {
    _assets = const [];
    _sections = null;
    _hasMore = true;
    _loaded = false;
    _momentNames.clear();
    _notify();
    refresh();
  }

  /// Reloads after a short pause, so a burst of changes reloads once.
  void scheduleRefresh() {
    if (_disposed) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 300), refresh);
  }

  /// Reads again as many items as are loaded now (at least one page).
  Future<void> refresh() async {
    if (_disposed) return;
    final generation = ++_generation;
    final pages = (_assets.length + pageSize - 1) ~/ pageSize;
    final limit = math.max(1, pages) * pageSize;
    _loading = true;
    try {
      final page = await _query(offset: 0, limit: limit);
      final names = await _repo.momentNamesOnDays(_dayKeys(page));
      if (_disposed || generation != _generation) return;
      _momentNames
        ..clear()
        ..addAll(names);
      _assets = page;
      _sections = null;
      _hasMore = page.length == limit;
    } on Object catch (e) {
      debugPrint('Gallery load failed: $e');
      if (generation == _generation) _hasMore = false;
    } finally {
      if (!_disposed && generation == _generation) {
        _loading = false;
        _loaded = true;
        _notify();
      }
    }
  }

  /// Reads the next page (no-op while one is loading or at the end).
  Future<void> loadMore() async {
    if (_disposed || _loading || !_hasMore) return;
    final generation = _generation;
    _loading = true;
    _notify();
    try {
      final page = await _query(offset: _assets.length, limit: pageSize);
      final keys = _dayKeys(page)..removeAll(_momentNames.keys);
      final names = keys.isEmpty
          ? const <String, List<String>>{}
          : await _repo.momentNamesOnDays(keys);
      if (_disposed || generation != _generation) return;
      for (final key in keys) {
        _momentNames[key] = names[key] ?? const [];
      }
      _assets = [..._assets, ...page];
      _sections = null;
      _hasMore = page.length == pageSize;
    } on Object catch (e) {
      debugPrint('Gallery load failed: $e');
      if (generation == _generation) _hasMore = false;
    } finally {
      if (!_disposed && generation == _generation) {
        _loading = false;
        _loaded = true;
        _notify();
      }
    }
  }

  Future<List<Asset>> _query({required int offset, required int limit}) {
    final query = this.query;
    if (query != null) return query(_order, offset, limit);
    return _repo.galleryAssets(
      album: album,
      untaggedOnly: untaggedOnly,
      order: _order,
      offset: offset,
      limit: limit,
    );
  }

  /// The loaded items grouped by local day (or by month).
  List<GallerySection> sections({required bool byMonth}) {
    final cached = _sections;
    if (cached != null && _sectionsByMonth == byMonth) return cached;
    _sectionsByMonth = byMonth;
    return _sections = _group(byMonth);
  }

  List<GallerySection> _group(bool byMonth) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final dayFormat = DateFormat('EEE, d MMM yyyy', 'en');
    final monthFormat = DateFormat('MMMM yyyy', 'en');
    final sections = <GallerySection>[];
    DateTime? current;
    for (final a in _assets) {
      final t = DateTime.fromMillisecondsSinceEpoch(a.takenAt);
      final key = byMonth ? DateTime(t.year, t.month) : _day(t);
      if (key != current) {
        current = key;
        final label = byMonth
            ? monthFormat.format(key)
            : key == today
            ? 'Today'
            : key == yesterday
            ? 'Yesterday'
            : dayFormat.format(key);
        sections.add(GallerySection(label, [], []));
      }
      final section = sections.last;
      section.items.add(a);
      for (final name in _momentNames[toDateKey(t)] ?? const <String>[]) {
        if (!section.moments.contains(name)) section.moments.add(name);
      }
    }
    return sections;
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  static Set<String> _dayKeys(List<Asset> assets) => {
    for (final a in assets)
      toDateKey(DateTime.fromMillisecondsSinceEpoch(a.takenAt)),
  };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _refreshTimer?.cancel();
    _repo.revision.removeListener(scheduleRefresh);
    super.dispose();
  }
}

/// Reads one page of a [GalleryFeed] in the given order.
typedef GalleryPageQuery = Future<List<Asset>> Function(
  GalleryOrder order,
  int offset,
  int limit,
);

/// One day (or month) of the Gallery grid.
class GallerySection {
  GallerySection(this.label, this.items, this.moments);

  /// "Today", "Yesterday", "Sat, 7 Dec 2026" or "December 2026".
  final String label;
  final List<Asset> items;

  /// Names of the unlocked moments of that day (or month).
  final List<String> moments;

  /// Right side of the header: the moment names, else the item count.
  String get detail =>
      moments.isNotEmpty ? moments.join(', ') : galleryItemCount(items.length);
}

/// "1 item" / "1,204 items" (thousands with commas).
String galleryItemCount(int n) =>
    itemCount(n).replaceFirst('$n', formatCount(n));
