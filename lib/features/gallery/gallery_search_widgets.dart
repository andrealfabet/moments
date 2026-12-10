import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../theme.dart';
import '../../widgets/dashed_border.dart';
import 'gallery_widgets.dart';

/// Icon of a search token kind (spec 022): tag, book (moment), folder
/// (album), calendar (month / year), video.
IconData searchKindIcon(SearchKind kind) => switch (kind) {
  SearchKind.tag || SearchKind.untagged => Icons.sell_outlined,
  SearchKind.moment => Icons.auto_stories_outlined,
  SearchKind.album => Icons.folder_outlined,
  SearchKind.month || SearchKind.year => Icons.calendar_today_outlined,
  SearchKind.video => Icons.videocam_outlined,
};

/// "Year", "Month", "Moment", "Tag", "Album" (the kind line of a suggestion).
String searchKindName(SearchKind kind) => switch (kind) {
  SearchKind.tag => 'Tag',
  SearchKind.moment => 'Moment',
  SearchKind.album => 'Album',
  SearchKind.month => 'Month',
  SearchKind.year => 'Year',
  SearchKind.untagged || SearchKind.video => 'Shortcut',
};

/// The tokens' labels joined by spaces ("beach 2026").
String searchLabel(List<SearchToken> tokens) =>
    tokens.map((t) => t.label).join(' ');

/// The search header: back button + the field pill holding the tokens as
/// chips followed by the text being typed.
class GallerySearchHeader extends StatelessWidget {
  const GallerySearchHeader({
    super.key,
    required this.tokens,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onRemove,
  });

  final List<SearchToken> tokens;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<SearchToken> onRemove;

  static const _textStyle = TextStyle(fontSize: 16);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: focusNode.requestFocus,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: EdgeInsets.fromLTRB(
                  tokens.isEmpty ? 16 : 4.5,
                  4.5,
                  12,
                  4.5,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: scheme.primary, width: 1.5),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) => Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final t in tokens)
                        _TokenChip(token: t, onRemove: () => onRemove(t)),
                      SizedBox(
                        width: _fieldWidth(context, constraints.maxWidth),
                        height: 36,
                        child: Center(child: _field(context)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The whole line when there is no token; otherwise just wide enough for
  /// the typed text, so it follows the chips and wraps when it gets long.
  double _fieldWidth(BuildContext context, double max) {
    if (tokens.isEmpty) return max;
    final painter = TextPainter(
      text: TextSpan(text: controller.text, style: _textStyle),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width + 28;
    painter.dispose();
    return width.clamp(64, max).toDouble();
  }

  Widget _field(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      // Backspace on an empty text takes the last token off.
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.backspace &&
            controller.text.isEmpty &&
            tokens.isNotEmpty) {
          onRemove(tokens.last);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        style: _textStyle.copyWith(color: scheme.onSurface),
        textInputAction: TextInputAction.search,
        autocorrect: false,
        enableSuggestions: false,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        // Keeps the keyboard open; [onSubmitted] decides.
        onEditingComplete: () {},
        decoration: InputDecoration(
          isCollapsed: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          hintText: tokens.isEmpty ? 'Search tags, moments, dates' : null,
          hintMaxLines: 1,
          hintStyle: _textStyle.copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// An ink chip in the field: kind icon, label and ×; a tap removes it.
class _TokenChip extends StatelessWidget {
  const _TokenChip({required this.token, required this.onRemove});

  final SearchToken token;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const shape = StadiumBorder();
    return Semantics(
      button: true,
      label: 'Remove ${searchKindName(token.kind)} ${token.label}',
      excludeSemantics: true,
      child: Material(
        color: scheme.primary,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onRemove,
          child: SizedBox(
            height: 36,
            child: Padding(
              padding: const EdgeInsets.only(left: 10, right: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    searchKindIcon(token.kind),
                    size: 16,
                    color: scheme.onPrimary,
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(
                      token.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.close, size: 16, color: scheme.onPrimary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small muted section title ("Recent", "Dates", "Narrow down").
class SearchSectionLabel extends StatelessWidget {
  const SearchSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// A row of the search lists: icon, title (+ a kind line) and a count.
class SearchRow extends StatelessWidget {
  const SearchRow({
    super.key,
    required this.icon,
    required this.title,
    required this.semanticLabel,
    required this.onTap,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final InlineSpan title;
  final String semanticLabel;
  final VoidCallback onTap;
  final String? subtitle;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant, fontSize: 13);
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Icon(icon, size: 22, color: scheme.onSurfaceVariant),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text.rich(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: scheme.onSurface, fontSize: 16),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 12),
                  Text(trailing!, style: muted),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [label] with the part matching the typed [word] in bold: the start of
/// the label, else the start of one of its words.
TextSpan boldTypedPart(String label, String word) {
  final w = word.trim().toLowerCase();
  final lower = label.toLowerCase();
  var start = -1;
  if (w.isNotEmpty) {
    if (lower.startsWith(w)) {
      start = 0;
    } else {
      final i = lower.indexOf(' $w');
      if (i >= 0) start = i + 1;
    }
  }
  if (start < 0) return TextSpan(text: label);
  final end = start + w.length;
  return TextSpan(
    children: [
      if (start > 0) TextSpan(text: label.substring(0, start)),
      TextSpan(
        text: label.substring(start, end),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      if (end < label.length) TextSpan(text: label.substring(end)),
    ],
  );
}

/// A pill chip with a 44 px tap area: outlined ("beach 31" under Your
/// tags) or dashed with a + ("+ family 12" under Narrow down).
class SearchChip extends StatelessWidget {
  const SearchChip({
    super.key,
    required this.label,
    required this.count,
    required this.semanticLabel,
    required this.onTap,
    this.dashed = false,
  });

  final String label;
  final int count;
  final String semanticLabel;
  final VoidCallback onTap;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(18);
    final content = SizedBox(
      height: 36,
      child: Padding(
        padding: EdgeInsets.only(left: dashed ? 10 : 14, right: 14),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dashed) ...[
              Icon(Icons.add, size: 16, color: scheme.onSurface),
              const SizedBox(width: 4),
            ],
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ],
        ),
      ),
    );
    final ink = Material(
      color: Colors.transparent,
      shape: dashed
          ? RoundedRectangleBorder(borderRadius: radius)
          : RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(color: scheme.outline),
            ),
      child: InkWell(borderRadius: radius, onTap: onTap, child: content),
    );
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Center(
            child: dashed
                ? DashedBorder(
                    color: galleryDash(context),
                    radius: radius,
                    child: ink,
                  )
                : ink,
          ),
        ),
      ),
    );
  }
}

/// "31 items" (Space Grotesk 18) and the sort button ("Newest" / "Oldest").
class SearchResultsBar extends StatelessWidget {
  const SearchResultsBar({
    super.key,
    required this.count,
    required this.order,
    required this.onSort,
  });

  final String count;
  final GalleryOrder order;
  final VoidCallback onSort;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final orderLabel = order == GalleryOrder.newest ? 'Newest' : 'Oldest';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                count,
                style: const TextStyle(
                  fontFamily: displayFont,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ),
          Semantics(
            label: 'Sort, $orderLabel first',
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

/// "Nothing matches these words" + "Remove a word to see more.".
class SearchNothingFound extends StatelessWidget {
  const SearchNothingFound({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 48, 40, 120),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Nothing matches these words',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: displayFont,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Remove a word to see more.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
