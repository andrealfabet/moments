import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../widgets/media_thumb.dart';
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
            decoration: const InputDecoration(hintText: 'Tulis sesuatu…'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, _c.text),
                  child: const Text('Selesai'),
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
                'Belum ada foto di momen ini. Tambahkan foto dari halaman momen.',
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
                label: 'Tempel foto ${i + 1}',
                child: GestureDetector(
                  onTap: () => Navigator.pop(context, photos[i]),
                  child: MediaThumb(
                    path: photos[i].path,
                    type: photos[i].type,
                    radius: 4,
                  ),
                ),
              ),
            ),
    ),
  );
}

/// Pick a text color from the page palette.
Future<String?> showColorSheet(BuildContext context, String current) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      child: Wrap(
        spacing: 16,
        runSpacing: 16,
        alignment: WrapAlignment.center,
        children: [
          for (final entry in pageColors.entries)
            Semantics(
              button: true,
              selected: entry.key == current,
              label: 'Warna ${entry.key}',
              child: GestureDetector(
                onTap: () => Navigator.pop(context, entry.key),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: entry.value,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: entry.key == current
                          ? Theme.of(context).colorScheme.onSurface
                          : const Color(0x33000000),
                      width: entry.key == current ? 3 : 1,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Result of the sticker sheet: a sticker reference (`b:<id>` / `c:<id>`),
/// or [createFromPhoto] when the user wants to cut out a new one.
class StickerChoice {
  const StickerChoice.sticker(String this.ref) : createFromPhoto = false;

  const StickerChoice.create() : ref = null, createFromPhoto = true;

  final String? ref;
  final bool createFromPhoto;
}

Future<StickerChoice?> showStickerSheet(
  BuildContext context,
  List<CustomSticker> custom,
) {
  return showModalBottomSheet<StickerChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      child: _StickerSheet(custom: custom),
    ),
  );
}

class _StickerSheet extends StatelessWidget {
  const _StickerSheet({required this.custom});

  final List<CustomSticker> custom;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget cell(String label, Widget child, StickerChoice choice) => Semantics(
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => Navigator.pop(context, choice),
        child: Padding(padding: const EdgeInsets.all(10), child: child),
      ),
    );

    return CustomScrollView(
      shrinkWrap: true,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Stiker',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton.icon(
                  onPressed: () =>
                      Navigator.pop(context, const StickerChoice.create()),
                  icon: const Icon(Icons.content_cut, size: 18),
                  label: const Text('Buat dari foto'),
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (custom.isNotEmpty) ...[
          _label(context, 'Punyaku'),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverGrid.count(
              crossAxisCount: 4,
              children: [
                for (final s in custom)
                  cell(
                    'Stiker buatan sendiri',
                    Image.file(
                      File(s.path),
                      fit: BoxFit.contain,
                      cacheWidth: 200,
                    ),
                    StickerChoice.sticker('c:${s.id}'),
                  ),
              ],
            ),
          ),
        ],
        _label(context, 'Bawaan'),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          sliver: SliverGrid.count(
            crossAxisCount: 4,
            children: [
              for (final s in builtinStickers)
                cell(
                  s.label,
                  Center(
                    child: AspectRatio(
                      aspectRatio: 1 / s.aspect,
                      child: CustomPaint(painter: BuiltinStickerPainter(s)),
                    ),
                  ),
                  StickerChoice.sticker('b:${s.id}'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _label(BuildContext context, String text) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
    sliver: SliverToBoxAdapter(
      child: Text(
        text,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 13,
        ),
      ),
    ),
  );
}
