import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../theme.dart';
import '../../widgets/media_thumb.dart';
import '../about/credits_screen.dart';
import 'openmoji.dart';
import 'page_model.dart';
import 'stickers.dart';

/// Edit the content of a text element. Returns `null` when cancelled.
Future<String?> showTextEditSheet(BuildContext context, String initial) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _TextEditSheet(initial: initial),
  );
}

class _TextEditSheet extends StatefulWidget {
  const _TextEditSheet({required this.initial});

  final String initial;

  @override
  State<_TextEditSheet> createState() => _TextEditSheetState();
}

class _TextEditSheetState extends State<_TextEditSheet> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _c,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Write something…'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, _c.text),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Pick one photo of the moment to paste on the page.
Future<MediaItem?> showPhotoPickSheet(
  BuildContext context,
  List<MediaItem> photos,
) {
  return showModalBottomSheet<MediaItem>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: photos.isEmpty
          ? const Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 40),
              child: Text(
                'No photos in this moment yet. Add photos from the moment page.',
                textAlign: TextAlign.center,
              ),
            )
          : GridView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemCount: photos.length,
              itemBuilder: (context, i) => Semantics(
                button: true,
                label: 'Paste photo ${i + 1}',
                child: GestureDetector(
                  onTap: () => Navigator.pop(context, photos[i]),
                  child: MediaThumb(
                    path: photos[i].path,
                    type: photos[i].type,
                    storeId: photos[i].storeId,
                    radius: 4,
                  ),
                ),
              ),
            ),
    ),
  );
}

/// Pick a color for text or pen (spec 012): recent colors + 30-color
/// palette. Returns the chosen `#RRGGBB`, or `null` when dismissed.
Future<String?> showColorSheet(
  BuildContext context, {
  required String current,
  required List<String> recent,
}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      final currentColor = colorFromKey(current);
      Widget swatch(String hex, String label) {
        final color = colorFromKey(hex);
        final selected = color == currentColor;
        return Semantics(
          button: true,
          selected: selected,
          label: label,
          child: InkResponse(
            radius: 24,
            onTap: () => Navigator.pop(context, hex),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? scheme.onSurface
                          : scheme.onSurface.withValues(alpha: 0.18),
                      width: selected ? 3 : 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      Widget label(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 12, 2, 4),
        child: Text(
          text,
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
        ),
      );

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Text(
                      'Color',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  Text(
                    'for text & pen',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              label('Recent'),
              Wrap(
                spacing: 4,
                children: [
                  for (final hex in recent) swatch(hex, 'Recent $hex'),
                ],
              ),
              label('All colors'),
              GridView.count(
                crossAxisCount: 6,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 4,
                children: [for (final c in colorPalette) swatch(c.hex, c.name)],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Result of the sticker sheet: a sticker reference (`b:<id>` built-in,
/// `c:<id>` custom, `o:<hexcode>` OpenMoji), or [createFromPhoto] when the
/// user wants to cut out a new one.
class StickerChoice {
  const StickerChoice.sticker(String this.ref) : createFromPhoto = false;

  const StickerChoice.create() : ref = null, createFromPhoto = true;

  final String? ref;
  final bool createFromPhoto;
}

/// Sticker picker (spec 013): search, categories (Recent, Mine, Built-in and
/// the OpenMoji groups), paper tiles, long-press skin tones, credits link.
Future<StickerChoice?> showStickerSheet(
  BuildContext context, {
  required List<CustomSticker> custom,
  required List<String> recent,
}) {
  return showModalBottomSheet<StickerChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.86,
      child: _StickerSheet(custom: custom, recent: recent),
    ),
  );
}

class _StickerSheet extends StatefulWidget {
  const _StickerSheet({required this.custom, required this.recent});

  final List<CustomSticker> custom;
  final List<String> recent;

  @override
  State<_StickerSheet> createState() => _StickerSheetState();
}

class _StickerSheetState extends State<_StickerSheet> {
  static const _recent = 'recent';
  static const _mine = 'mine';
  static const _builtin = 'builtin';

  final _search = TextEditingController();
  OpenMojiIndex? _index;
  late String _tab = widget.recent.isNotEmpty ? _recent : 'smileys';

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    OpenMojiIndex.load().then((i) {
      if (mounted) setState(() => _index = i);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _pick(String ref) => Navigator.pop(context, StickerChoice.sticker(ref));

  List<String> get _tabs => [_recent, _mine, _builtin, ...?_index?.groups];

  String _tabLabel(String tab) => switch (tab) {
    _recent => 'Recent',
    _mine => 'Mine',
    _builtin => 'Built-in',
    _ => openMojiGroupLabels[tab] ?? tab,
  };

  /// Sticker references to show for the current tab or search.
  (String, List<String>) _content() {
    final index = _index;
    final query = _search.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      final builtin = [
        for (final s in builtinStickers)
          if (s.label.toLowerCase().contains(query)) 'b:${s.id}',
      ];
      final emoji = index == null
          ? const <String>[]
          : [for (final i in index.search(query)) 'o:${i.hexcode}'];
      final all = [...builtin, ...emoji];
      return (all.isEmpty ? 'No stickers for "$query"' : 'Results', all);
    }
    switch (_tab) {
      case _recent:
        return (
          widget.recent.isEmpty ? 'Stickers you use appear here' : 'Recent',
          widget.recent,
        );
      case _mine:
        return (
          widget.custom.isEmpty
              ? 'No stickers yet — use "Cut out from photo"'
              : 'Mine',
          [for (final s in widget.custom) 'c:${s.id}'],
        );
      case _builtin:
        return ('Built-in', [for (final s in builtinStickers) 'b:${s.id}']);
      default:
        if (index == null) return ('', const []);
        final g = index.groups.indexOf(_tab);
        return (
          openMojiGroupTitles[_tab] ?? _tab,
          [for (final i in index.inGroup(g)) 'o:${i.hexcode}'],
        );
    }
  }

  Future<void> _showVariants(BuildContext cellContext, String hexcode) async {
    final variants = _index?.variants[hexcode];
    if (variants == null || variants.isEmpty) return;
    final box = cellContext.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.sizeOf(context);
    final options = [hexcode, ...variants];
    final width = (options.length * 50.0 + 12).clamp(0.0, screen.width - 16);
    final left = origin.dx.clamp(8.0, screen.width - width - 8);
    final top = (origin.dy - 66).clamp(8.0, screen.height - 70);
    final chosen = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close skin tones',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (dialogContext, _, _) => Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: width,
            child: Material(
              color: Colors.white,
              elevation: 6,
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 60,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(6),
                  children: [
                    for (final h in options)
                      Semantics(
                        button: true,
                        label: '${_index?.nameOf(hexcode) ?? 'Sticker'} $h',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => Navigator.pop(dialogContext, h),
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: Center(
                              child: SvgPicture.asset(
                                openMojiAsset(h),
                                width: 38,
                                height: 38,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (chosen != null && mounted) _pick('o:$chosen');
  }

  Widget _cell(String ref) {
    final index = _index;
    final Widget art;
    var label = 'Sticker';
    if (ref.startsWith('o:')) {
      final hex = ref.substring(2);
      label = index?.nameOf(hex) ?? 'Emoji';
      art = SvgPicture.asset(openMojiAsset(hex), fit: BoxFit.contain);
    } else if (ref.startsWith('b:')) {
      final s = builtinStickerById[ref.substring(2)];
      label = s?.label ?? 'Sticker';
      art = s == null
          ? const SizedBox.shrink()
          : Center(
              child: AspectRatio(
                aspectRatio: 1 / s.aspect,
                child: CustomPaint(painter: BuiltinStickerPainter(s)),
              ),
            );
    } else {
      final id = int.tryParse(ref.substring(2));
      final s = widget.custom.where((c) => c.id == id).firstOrNull;
      label = 'My sticker';
      art = s == null
          ? const SizedBox.shrink()
          : Image.file(File(s.path), fit: BoxFit.contain, cacheWidth: 200);
    }
    final hasVariants =
        ref.startsWith('o:') &&
        (index?.variants[ref.substring(2)]?.isNotEmpty ?? false);
    return Builder(
      builder: (cellContext) => Semantics(
        button: true,
        label: hasVariants ? '$label, long-press for skin tones' : label,
        child: Material(
          color: AppColors.pagePaper,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _pick(ref),
            onLongPress: hasVariants
                ? () => _showVariants(cellContext, ref.substring(2))
                : null,
            child: Padding(padding: const EdgeInsets.all(8), child: art),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (title, refs) = _content();
    final total = _index?.total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Sticker',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton.icon(
                onPressed: () =>
                    Navigator.pop(context, const StickerChoice.create()),
                icon: const Icon(Icons.content_cut, size: 18),
                label: const Text('Cut out from photo'),
                style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: total == null
                  ? 'Search stickers'
                  : 'Search ${_thousands(total)} stickers',
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear',
                      onPressed: _search.clear,
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
        ),
        if (_search.text.isEmpty)
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              children: [
                for (final tab in _tabs)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(_tabLabel(tab)),
                      selected: tab == _tab,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _tab = tab),
                    ),
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Text(
            title,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: refs.length,
            itemBuilder: (context, i) => _cell(refs[i]),
          ),
        ),
        InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const CreditsScreen()),
          ),
          child: Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outline)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: SafeArea(
              top: false,
              child: Text(
                'Emoji by OpenMoji · CC BY-SA 4.0 — Credits',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

String _thousands(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}
