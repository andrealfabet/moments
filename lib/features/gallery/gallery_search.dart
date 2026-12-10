import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/repository.dart';
import 'gallery_feed.dart';
import 'gallery_grid_screen.dart';
import 'gallery_search_widgets.dart';
import 'gallery_selection.dart';
import 'gallery_widgets.dart';

/// Opens the Gallery search (spec 022), in the order chosen for the
/// Gallery tab.
Future<void> openGallerySearch(BuildContext context) async {
  final order = await savedGalleryOrder();
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => GallerySearchScreen(order: order)),
  );
}

const _untaggedToken = SearchToken(SearchKind.untagged, '', 'Untagged');
const _videoToken = SearchToken(SearchKind.video, '', 'Videos');

/// Month + year of today ("December" "2026").
List<SearchToken> _thisMonthTokens() {
  final now = DateTime.now();
  return [
    SearchToken(
      SearchKind.month,
      '${now.month}',
      DateFormat('MMMM', 'en').format(now),
    ),
    SearchToken(SearchKind.year, '${now.year}', '${now.year}'),
  ];
}

/// The Gallery search (spec 022, the flagship): one field where each word
/// narrows the result.
///
/// - **Start** (no token, nothing typed): Recent, Your tags, Shortcuts.
/// - **Typing**: suggestions for the word being typed, grouped by kind; a
///   tap (or Space / Search when the word is clear) turns it into a token.
/// - **Results** (tokens, nothing typed): count + sort, Narrow down, and the
///   matching items grouped by month, with the Gallery tiles, viewer and
///   long-press select.
class GallerySearchScreen extends StatefulWidget {
  const GallerySearchScreen({super.key, this.order = GalleryOrder.newest});

  final GalleryOrder order;

  @override
  State<GallerySearchScreen> createState() => _GallerySearchScreenState();
}

class _GallerySearchScreenState extends State<GallerySearchScreen> {
  final _repo = MomentsRepository.instance;
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _selection = GallerySelection();
  late final _feed = GalleryFeed(
    initialOrder: widget.order,
    query: (order, offset, limit) {
      final tokens = _tokens;
      if (tokens.isEmpty) return Future.value(const <Asset>[]);
      return _repo.searchAssets(
        tokens,
        order: order,
        offset: offset,
        limit: limit,
      );
    },
  );

  List<SearchToken> _tokens = const [];

  /// The raw text of the field.
  String _text = '';

  // Results: count and Narrow down of [_tokens].
  int? _count;
  List<SearchSuggestion> _narrow = const [];
  int _infoGeneration = 0;

  // Typing: suggestions for the word being typed.
  List<SearchSuggestion> _suggestions = const [];
  int _suggestGeneration = 0;
  Timer? _suggestTimer;

  // Start.
  _StartData? _start;
  int _startGeneration = 0;

  Timer? _saveTimer;
  Timer? _reloadTimer;

  /// The word being typed.
  String get _word => _text.trim();

  @override
  void initState() {
    super.initState();
    _feed.addListener(_changed);
    _selection.addListener(_changed);
    _scroll.addListener(_onScroll);
    _repo.revision.addListener(_onRevision);
    _loadStart();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    if (_saveTimer?.isActive ?? false) _saveRecent();
    _saveTimer?.cancel();
    _suggestTimer?.cancel();
    _reloadTimer?.cancel();
    _repo.revision.removeListener(_onRevision);
    _feed.dispose();
    _selection.dispose();
    _scroll.dispose();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 1200) _feed.loadMore();
  }

  /// Data changed (tags added in select mode, a sync): read the counts
  /// again. The grid reloads by itself.
  void _onRevision() {
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _loadStart();
      if (_tokens.isNotEmpty) _loadInfo();
      if (_word.isNotEmpty) _loadSuggestions();
    });
  }

  // ------------------------------------------------------------ loading

  Future<void> _loadStart() async {
    final generation = ++_startGeneration;
    try {
      final recent = await _repo.recentSearches();
      final recentCounts = await Future.wait(recent.map(_repo.searchCount));
      final tags = await _repo.tagAlbums();
      final counts = await _repo.galleryCounts();
      final videos = await _repo.searchCount(const [_videoToken]);
      final thisMonth = await _repo.searchCount(_thisMonthTokens());
      if (!mounted || generation != _startGeneration) return;
      setState(() {
        _start = _StartData(
          recent: [
            for (var i = 0; i < recent.length; i++)
              (recent[i], recentCounts[i]),
          ],
          tags: tags.take(12).toList(),
          untagged: counts.untagged,
          videos: videos,
          thisMonth: thisMonth,
        );
      });
    } on Object catch (e) {
      debugPrint('Gallery search start failed: $e');
    }
  }

  /// Count and Narrow down of the current tokens.
  Future<void> _loadInfo() async {
    final generation = ++_infoGeneration;
    final tokens = _tokens;
    try {
      final count = await _repo.searchCount(tokens);
      final narrow = await _repo.narrowDown(tokens);
      if (!mounted || generation != _infoGeneration) return;
      setState(() {
        _count = count;
        _narrow = narrow;
      });
    } on Object catch (e) {
      debugPrint('Gallery search failed: $e');
    }
  }

  /// Suggestions for [word] with [tokens]: the repository's (dates,
  /// moments, tags, albums) plus Untagged / Videos when the word starts
  /// them.
  Future<List<SearchSuggestion>> _fetchSuggestions(
    String word,
    List<SearchToken> tokens,
  ) async {
    final list = await _repo.searchSuggestions(word, current: tokens);
    final w = word.toLowerCase();
    if (w.length < 3) return list;
    final extra = <SearchSuggestion>[];
    for (final (t, names) in const [
      (_untaggedToken, ['untagged']),
      (_videoToken, ['videos']),
    ]) {
      if (tokens.contains(t) || !names.any((n) => n.startsWith(w))) continue;
      final n = await _repo.searchCount([...tokens, t]);
      if (n > 0) extra.add(SearchSuggestion(t, n));
    }
    return [...list, ...extra];
  }

  Future<void> _loadSuggestions() async {
    final generation = ++_suggestGeneration;
    final word = _word;
    final tokens = _tokens;
    if (word.isEmpty) return;
    try {
      final list = await _fetchSuggestions(word, tokens);
      if (!mounted || generation != _suggestGeneration) return;
      setState(() {
        _suggestions = list;
      });
    } on Object catch (e) {
      debugPrint('Gallery suggestions failed: $e');
    }
  }

  // ------------------------------------------------------------ tokens

  /// Sets the tokens (and the text left in the field) and reloads.
  void _setTokens(List<SearchToken> tokens, {String text = ''}) {
    _selection.clear();
    setState(() {
      _tokens = List.unmodifiable(tokens);
      if (tokens.isEmpty) {
        _count = null;
        _narrow = const [];
      }
    });
    if (_controller.text != text) {
      _controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    _onText(text);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _saveTimer?.cancel();
    if (tokens.isNotEmpty) {
      _feed.refresh();
      _loadInfo();
      // Kept as a recent search once the results have been shown a while.
      _saveTimer = Timer(const Duration(milliseconds: 1500), _saveRecent);
    }
  }

  void _saveRecent() {
    if (_tokens.isEmpty || _word.isNotEmpty) return;
    _repo.saveRecentSearch(_tokens).then((_) {
      if (mounted) _loadStart();
    });
  }

  void _add(SearchToken token) => _setTokens([..._tokens, token]);

  void _remove(SearchToken token) =>
      _setTokens([..._tokens.where((t) => t != token)], text: _text);

  /// The field changed (typed, or set by [_setTokens]).
  void _onText(String value) {
    final before = _text;
    if (value.isNotEmpty && value.trim().isEmpty) {
      // No leading spaces.
      _controller.clear();
      value = '';
    }
    setState(() => _text = value);
    _suggestTimer?.cancel();
    if (value.trim().isEmpty) {
      _suggestGeneration++;
      setState(() {
        _suggestions = const [];
      });
      return;
    }
    // Space after a word: it becomes a token when it is clear which one.
    if (value.endsWith(' ') &&
        value.length > before.length &&
        !before.endsWith(' ')) {
      _commit(value);
    }
    _suggestTimer = Timer(const Duration(milliseconds: 150), _loadSuggestions);
  }

  /// Keyboard search action: the word becomes a token when it is clear
  /// which one; with nothing typed the keyboard closes to show the results.
  Future<void> _onSubmitted(String value) async {
    if (value.trim().isEmpty) {
      _focus.unfocus();
      return;
    }
    final done = await _commit(value);
    if (mounted && done && _tokens.isNotEmpty) _focus.unfocus();
  }

  /// Turns the start of the field, [raw] (a word, possibly with the space
  /// typed after it), into a token when the word has exactly one suggestion
  /// or an exact match. Returns whether it did.
  Future<bool> _commit(String raw) async {
    final word = raw.trim();
    if (word.isEmpty) return false;
    final tokens = _tokens;
    final List<SearchSuggestion> list;
    try {
      list = await _fetchSuggestions(word, tokens);
    } on Object {
      return false;
    }
    final token = _pick(word, list);
    final text = _controller.text;
    if (token == null ||
        !mounted ||
        !identical(tokens, _tokens) ||
        !text.startsWith(raw)) {
      return false;
    }
    _setTokens([...tokens, token], text: text.substring(raw.length).trimLeft());
    return true;
  }

  /// The one suggestion, else the exact match (tag first, then moment,
  /// album, date, shortcut), else `null`.
  static SearchToken? _pick(String word, List<SearchSuggestion> list) {
    if (list.length == 1) return list.single.token;
    final w = word.toLowerCase();
    bool exact(SearchToken t) {
      final label = t.label.toLowerCase();
      return switch (t.kind) {
        // "dec" stands for December.
        SearchKind.month => w.length >= 3 && label.startsWith(w),
        SearchKind.video => w == 'video' || w == 'videos',
        _ => label == w,
      };
    }

    for (final kind in const [
      SearchKind.tag,
      SearchKind.moment,
      SearchKind.album,
      SearchKind.year,
      SearchKind.month,
      SearchKind.untagged,
      SearchKind.video,
    ]) {
      for (final s in list) {
        if (s.token.kind == kind && exact(s.token)) return s.token;
      }
    }
    return null;
  }

  // ------------------------------------------------------------ results

  void _toggleOrder() {
    _feed.order = _feed.order == GalleryOrder.newest
        ? GalleryOrder.oldest
        : GalleryOrder.newest;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _onTap(Asset asset) {
    if (_selection.active) {
      _selection.toggle(asset);
    } else {
      _focus.unfocus();
      openAssetViewer(context, _feed.assets, asset);
    }
  }

  void _onLongPress(Asset asset) {
    if (_selection.active) {
      _selection.toggle(asset);
    } else {
      _focus.unfocus();
      _selection.start(asset);
    }
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final selecting = _selection.active;
    final Widget body;
    if (_word.isNotEmpty) {
      body = _typing(context);
    } else if (_tokens.isEmpty) {
      body = _startView(context);
    } else {
      body = _results(context);
    }
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selection.clear();
      },
      child: Scaffold(
        body: Column(
          children: [
            SafeArea(
              bottom: false,
              child: selecting
                  ? GallerySelectionHeader(
                      count: _selection.count,
                      onClose: _selection.clear,
                      onSelectDay: null,
                    )
                  : GallerySearchHeader(
                      tokens: _tokens,
                      controller: _controller,
                      focusNode: _focus,
                      onChanged: _onText,
                      onSubmitted: _onSubmitted,
                      onRemove: _remove,
                    ),
            ),
            Expanded(child: body),
          ],
        ),
        bottomNavigationBar: selecting
            ? GallerySelectionBar(
                onTag: _selection.count == 0
                    ? null
                    : () => _selection.tag(context),
                onAddToMoment: _selection.count == 0
                    ? null
                    : () => _selection.addToMoment(context),
              )
            : null,
      ),
    );
  }

  Widget _startView(BuildContext context) {
    final start = _start;
    if (start == null) return const SizedBox.shrink();
    final thisMonth = _thisMonthTokens();
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(
        bottom: 24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (start.recent.isNotEmpty) ...[
          const SearchSectionLabel('Recent'),
          for (final (tokens, count) in start.recent)
            SearchRow(
              icon: Icons.schedule,
              title: TextSpan(text: searchLabel(tokens)),
              trailing: galleryItemCount(count),
              semanticLabel:
                  'Recent search ${searchLabel(tokens)}, '
                  '${galleryItemCount(count)}',
              onTap: () => _setTokens(tokens),
            ),
        ],
        if (start.tags.isNotEmpty) ...[
          const SearchSectionLabel('Your tags'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                for (final t in start.tags)
                  SearchChip(
                    label: t.name,
                    count: t.count,
                    semanticLabel:
                        'Tag ${t.name}, ${galleryItemCount(t.count)}',
                    onTap: () =>
                        _add(SearchToken(SearchKind.tag, t.name, t.name)),
                  ),
              ],
            ),
          ),
        ],
        const SearchSectionLabel('Shortcuts'),
        _shortcut(
          Icons.sell_outlined,
          'Untagged',
          start.untagged,
          () => _setTokens(const [_untaggedToken]),
        ),
        _shortcut(
          Icons.videocam_outlined,
          'Videos',
          start.videos,
          () => _setTokens(const [_videoToken]),
        ),
        _shortcut(
          Icons.calendar_today_outlined,
          'This month',
          start.thisMonth,
          () => _setTokens(thisMonth),
        ),
      ],
    );
  }

  Widget _shortcut(
    IconData icon,
    String label,
    int count,
    VoidCallback onTap,
  ) => SearchRow(
    icon: icon,
    title: TextSpan(text: label),
    trailing: galleryItemCount(count),
    semanticLabel: '$label, ${galleryItemCount(count)}',
    onTap: onTap,
  );

  Widget _typing(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final count = _count;
    final word = _word;
    final withLabel = _tokens.isEmpty ? '' : ' · with ${_tokens.first.label}';
    final sections = <(String, List<SearchSuggestion>)>[
      (
        'Dates',
        [
          for (final s in _suggestions)
            if (s.token.kind == SearchKind.year ||
                s.token.kind == SearchKind.month)
              s,
        ],
      ),
      for (final (title, kind) in const [
        ('Moments', SearchKind.moment),
        ('Tags', SearchKind.tag),
        ('Albums', SearchKind.album),
      ])
        (
          title,
          [
            for (final s in _suggestions)
              if (s.token.kind == kind) s,
          ],
        ),
      (
        'Shortcuts',
        [
          for (final s in _suggestions)
            if (s.token.kind == SearchKind.untagged ||
                s.token.kind == SearchKind.video)
              s,
        ],
      ),
    ];
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(
        bottom: 24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (_tokens.isNotEmpty && count != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              '${searchLabel(_tokens)}: ${galleryItemCount(count)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
            ),
          ),
        for (final (title, list) in sections)
          if (list.isNotEmpty) ...[
            SearchSectionLabel(title),
            for (final s in list)
              SearchRow(
                icon: searchKindIcon(s.token.kind),
                title: boldTypedPart(s.token.label, word),
                subtitle: '${searchKindName(s.token.kind)}$withLabel',
                trailing: galleryItemCount(s.count),
                semanticLabel:
                    '${searchKindName(s.token.kind)} ${s.token.label}, '
                    '${galleryItemCount(s.count)}',
                onTap: () => _add(s.token),
              ),
          ],
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Text(
            'Each word narrows the results: it can be a tag, a moment, '
            'an album, a month or a year.',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  Widget _results(BuildContext context) {
    final count = _count;
    final feed = _feed;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return CustomScrollView(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (count == null)
          const GalleryEmpty(progress: true)
        else if (count == 0)
          const SearchNothingFound()
        else ...[
          SliverToBoxAdapter(
            child: SearchResultsBar(
              count: galleryItemCount(count),
              order: feed.order,
              onSort: _toggleOrder,
            ),
          ),
          if (_narrow.isNotEmpty)
            SliverToBoxAdapter(child: _narrowDown(context)),
          if (!feed.loaded)
            const GalleryEmpty(progress: true)
          else ...[
            GalleryGridSliver(
              sections: feed.sections(byMonth: true),
              selection: _selection.ids,
              onTap: _onTap,
              onLongPress: _onLongPress,
            ),
            SliverToBoxAdapter(
              child: GalleryLoadingFooter(loading: feed.loading),
            ),
            SliverToBoxAdapter(child: SizedBox(height: bottom)),
          ],
        ],
      ],
    );
  }

  Widget _narrowDown(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SearchSectionLabel('Narrow down'),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _narrow.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final s = _narrow[i];
              return SearchChip(
                label: s.token.label,
                count: s.count,
                dashed: true,
                semanticLabel:
                    'Narrow down to ${searchKindName(s.token.kind)} '
                    '${s.token.label}, ${galleryItemCount(s.count)}',
                onTap: () => _add(s.token),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// What the start screen shows.
class _StartData {
  const _StartData({
    required this.recent,
    required this.tags,
    required this.untagged,
    required this.videos,
    required this.thisMonth,
  });

  /// Last searches with their counts, newest first.
  final List<(List<SearchToken>, int)> recent;

  /// Top tags, most items first.
  final List<TagAlbum> tags;
  final int untagged;
  final int videos;
  final int thisMonth;
}
