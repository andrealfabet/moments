import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/media_thumb.dart';
import '../lock/lock_flow.dart';
import '../tag/tag_detail_screen.dart';

/// Offline search over moment names, tags and diary-page text (FR-06).
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _repo = MomentsRepository.instance;
  final _controller = TextEditingController();
  Timer? _debounce;
  int _query = 0;
  String _text = '';
  List<MomentSummary> _moments = [];
  List<TagSummary> _tags = [];
  bool _searched = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () => _search(value));
  }

  Future<void> _search(String value) async {
    final q = value.trim();
    final id = ++_query;
    if (q.isEmpty) {
      setState(() {
        _text = '';
        _moments = [];
        _tags = [];
        _searched = false;
      });
      return;
    }
    final moments = await _repo.momentSummaries(search: q);
    final tags = await _repo.tagSummaries(search: q);
    if (!mounted || id != _query) return;
    setState(() {
      _text = q;
      _moments = moments;
      _tags = tags;
      _searched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (v) {
            setState(() {});
            _onChanged(v);
          },
          onSubmitted: _search,
          decoration: InputDecoration(
            hintText: 'Search moments, tags, diary text',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    onPressed: () {
                      _controller.clear();
                      _search('');
                      setState(() {});
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
      ),
      body: !_searched
          ? _Hint(
              text:
                  'Find a moment by its name, a tag,\n'
                  'or something you wrote on its diary page.',
              color: scheme.onSurfaceVariant,
            )
          : _moments.isEmpty && _tags.isEmpty
          ? _Hint(
              text: 'No results for "$_text".',
              color: scheme.onSurfaceVariant,
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                if (_tags.isNotEmpty) ...[
                  _SectionLabel('Tags'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in _tags)
                          ActionChip(
                            label: Text('${t.name} · ${t.mediaCount}'),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => TagDetailScreen(tag: t.name),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (_moments.isNotEmpty) ...[
                  _SectionLabel('Moments'),
                  for (final m in _moments)
                    _MomentResult(summary: m, query: _text),
                ],
              ],
            ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 48, 32, 0),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: color, height: 1.5),
    ),
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
    child: Text(
      text,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontSize: 13,
      ),
    ),
  );
}

class _MomentResult extends StatelessWidget {
  const _MomentResult({required this.summary, required this.query});

  final MomentSummary summary;
  final String query;

  @override
  Widget build(BuildContext context) {
    final m = summary.moment;
    final scheme = Theme.of(context).colorScheme;
    final base = TextStyle(color: scheme.onSurface);
    final muted = TextStyle(color: scheme.onSurfaceVariant, fontSize: 13);
    // Locked moments show no cover and no diary text (spec 015).
    final snippet = m.locked ? null : textSnippet(m.notesText, query);
    return InkWell(
      onTap: () => openMoment(context, m),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: 56,
              child: m.locked
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: scheme.outline),
                      ),
                      child: Icon(
                        Icons.lock_outline,
                        color: scheme.onSurfaceVariant,
                        semanticLabel: 'Locked',
                      ),
                    )
                  : MediaThumb(
                      path: summary.coverPath,
                      type: summary.coverType,
                      storeId: summary.coverStoreId,
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    highlight(
                      m.name,
                      query,
                      Theme.of(context).textTheme.titleMedium ?? base,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${formatMomentDate(m.dateKey)} · ${itemCount(summary.mediaCount)}',
                    style: muted,
                  ),
                  if (snippet != null) ...[
                    const SizedBox(height: 4),
                    Text.rich(
                      highlight(snippet, query, base.copyWith(fontSize: 14)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A short piece of [text] around the first match of [query], or `null`
/// when the text does not contain it.
String? textSnippet(String? text, String query, {int radius = 40}) {
  if (text == null || query.isEmpty) return null;
  final flat = text.replaceAll(RegExp(r'\s+'), ' ');
  final i = flat.toLowerCase().indexOf(query.toLowerCase());
  if (i < 0) return null;
  final start = (i - radius).clamp(0, flat.length);
  final end = (i + query.length + radius).clamp(0, flat.length);
  return '${start > 0 ? '…' : ''}${flat.substring(start, end).trim()}'
      '${end < flat.length ? '…' : ''}';
}

/// [text] with every case-insensitive match of [query] in bold.
TextSpan highlight(String text, String query, TextStyle style) {
  if (query.isEmpty) return TextSpan(text: text, style: style);
  final lower = text.toLowerCase();
  final q = query.toLowerCase();
  final spans = <TextSpan>[];
  var from = 0;
  while (true) {
    final i = lower.indexOf(q, from);
    if (i < 0) break;
    if (i > from) spans.add(TextSpan(text: text.substring(from, i)));
    spans.add(
      TextSpan(
        text: text.substring(i, i + q.length),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
    from = i + q.length;
  }
  if (from < text.length) spans.add(TextSpan(text: text.substring(from)));
  return TextSpan(style: style, children: spans);
}
