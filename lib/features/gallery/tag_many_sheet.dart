import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tag_normalizer.dart';
import '../../core/text.dart';
import '../../data/repository.dart';
import '../../theme.dart';
import '../../widgets/dashed_border.dart';

/// "Tag many at once" sheet (spec 022): puts tags on, or takes them off, all
/// [assetIds] at once. Every tap is saved right away; **Done** closes.
Future<void> showTagManySheet(BuildContext context, List<int> assetIds) async {
  if (assetIds.isEmpty) return;
  final repo = MomentsRepository.instance;
  final counts = await repo.tagCountsOf(assetIds);
  final recent = await repo.recentTags(limit: 8);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) =>
        _TagManySheet(assetIds: assetIds, counts: counts, recent: recent),
  );
}

enum _ChipState { all, some, none }

class _TagManySheet extends StatefulWidget {
  const _TagManySheet({
    required this.assetIds,
    required this.counts,
    required this.recent,
  });

  final List<int> assetIds;
  final Map<String, int> counts;
  final List<String> recent;

  @override
  State<_TagManySheet> createState() => _TagManySheetState();
}

class _TagManySheetState extends State<_TagManySheet> {
  final _repo = MomentsRepository.instance;
  final _text = TextEditingController();
  final _focus = FocusNode();
  late Map<String, int> _counts = widget.counts;

  /// Order of the "On these items" chips; kept stable while tapping.
  late final List<String> _order = widget.counts.keys.toList()
    ..sort((a, b) {
      final c = widget.counts[b]!.compareTo(widget.counts[a]!);
      return c != 0 ? c : a.compareTo(b);
    });

  /// "Recent" tags; a tag taken off all items moves here.
  late final List<String> _recent = [...widget.recent];
  List<String> _suggestions = [];
  int _query = 0;
  bool _busy = false;

  int get _n => widget.assetIds.length;

  @override
  void initState() {
    super.initState();
    _text.addListener(_refreshSuggestions);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _refreshSuggestions() async {
    final id = ++_query;
    final q = normalizeTag(_text.text);
    if (q.isEmpty) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = []);
      return;
    }
    final result = await _repo.suggestTags(q, limit: 8);
    if (!mounted || id != _query) return;
    setState(
      () => _suggestions = result
          .where((t) => (_counts[t] ?? 0) < _n)
          .take(4)
          .toList(),
    );
  }

  /// Runs one change, then reads the counts again.
  Future<void> _apply(Future<void> Function() change) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await change();
      final counts = await _repo.tagCountsOf(widget.assetIds);
      if (!mounted) return;
      setState(() {
        _counts = counts;
        _order.removeWhere((t) => !counts.containsKey(t));
        for (final t in counts.keys) {
          if (!_order.contains(t)) _order.add(t);
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _putOnAll(String raw) {
    final tag = normalizeTag(raw);
    if (tag.isEmpty || _busy) return;
    _text.clear();
    _apply(() => _repo.addTagToAssets(tag, widget.assetIds));
  }

  void _takeOffAll(String tag) {
    if (_busy) return;
    _recent
      ..remove(tag)
      ..insert(0, tag);
    _apply(() => _repo.removeTagFromAssets(tag, widget.assetIds));
  }

  void _tap(String tag) =>
      (_counts[tag] ?? 0) >= _n ? _takeOffAll(tag) : _putOnAll(tag);

  _ChipState _stateOf(String tag) {
    final c = _counts[tag] ?? 0;
    if (c >= _n) return _ChipState.all;
    return c > 0 ? _ChipState.some : _ChipState.none;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(
      color: scheme.onSurfaceVariant,
      fontSize: 13,
      fontWeight: FontWeight.w500,
    );
    final pending = normalizeTag(_text.text);
    final showCreate =
        pending.isNotEmpty &&
        (_counts[pending] ?? 0) < _n &&
        !_suggestions.contains(pending);
    final recent = [
      for (final t in _recent)
        if (!_counts.containsKey(t)) t,
    ];
    final insets = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Text(
                'Tag ${itemCount(_n)}',
                style: TextStyle(
                  fontFamily: displayFont,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _text,
                focusNode: _focus,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  TextInputFormatter.withFunction((oldValue, newValue) {
                    final text = normalizeTagWhileTyping(newValue.text);
                    return TextEditingValue(
                      text: text,
                      selection: TextSelection.collapsed(offset: text.length),
                    );
                  }),
                ],
                decoration: InputDecoration(
                  hintText: 'Add a tag…',
                  prefixIcon: Icon(
                    Icons.sell_outlined,
                    color: scheme.onSurfaceVariant,
                    size: 20,
                  ),
                ),
                onSubmitted: (v) {
                  _putOnAll(v);
                  _focus.requestFocus();
                },
              ),
              if (showCreate)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: const Icon(Icons.add),
                  title: Text('Create tag "$pending"'),
                  onTap: () => _putOnAll(pending),
                ),
              for (final s in _suggestions)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(
                    Icons.sell_outlined,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: Text(s),
                  onTap: () => _putOnAll(s),
                ),
              if (_order.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('On these items', style: muted),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final t in _order)
                      _TagManyChip(
                        tag: t,
                        state: _stateOf(t),
                        note: _stateOf(t) == _ChipState.some
                            ? '${_counts[t]} of $_n'
                            : null,
                        onTap: _busy ? null : () => _tap(t),
                      ),
                  ],
                ),
              ],
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('Recent', style: muted),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final t in recent)
                      _TagManyChip(
                        tag: t,
                        state: _ChipState.none,
                        onTap: _busy ? null : () => _putOnAll(t),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'Tap a tag to put it on all $_n. '
                'Tap a filled tag to take it off all $_n.',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A 36 px tag chip in a 44 px tap area: filled with ✓ when the tag is on all
/// items, dashed with "2 of 4" when on some, outlined with + otherwise.
class _TagManyChip extends StatelessWidget {
  const _TagManyChip({
    required this.tag,
    required this.state,
    required this.onTap,
    this.note,
  });

  final String tag;
  final _ChipState state;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final soft = dark ? AppColors.darkRaised : const Color(0xFFF1EFEA);
    final dash = dark ? const Color(0xFF77736C) : const Color(0xFFA8A39A);
    final (bg, fg, icon) = switch (state) {
      _ChipState.all => (scheme.onSurface, scheme.surface, Icons.check),
      _ChipState.some => (soft, scheme.onSurface, Icons.remove),
      _ChipState.none => (
        scheme.surfaceContainerLowest,
        scheme.onSurface,
        Icons.add,
      ),
    };
    const shape = StadiumBorder();
    Widget chip = Material(
      color: bg,
      shape: state == _ChipState.none
          ? StadiumBorder(side: BorderSide(color: scheme.outline))
          : shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 36,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
                Text(
                  tag,
                  style: TextStyle(
                    color: fg,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (note != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    note!,
                    style: TextStyle(
                      color: fg.withValues(alpha: 0.75),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    if (state == _ChipState.some) {
      chip = DashedBorder(
        color: dash,
        width: 1.5,
        radius: BorderRadius.circular(18),
        child: chip,
      );
    }
    final hint = switch (state) {
      _ChipState.all => 'On all items. Tap to take it off all',
      _ChipState.some => 'On $note items. Tap to put it on all',
      _ChipState.none => 'Tap to put it on all',
    };
    return Semantics(
      button: true,
      selected: state == _ChipState.all,
      label: tag,
      hint: hint,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // 44 px tall tap area around the 36 px chip.
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: chip,
        ),
      ),
    );
  }
}
