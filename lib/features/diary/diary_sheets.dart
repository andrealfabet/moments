import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../widgets/media_thumb.dart';
import 'page_model.dart';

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
          20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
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
          Row(children: [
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
          ]),
        ],
      ),
    );
  }
}

/// Pick one photo of the moment to paste on the page.
Future<MediaItem?> showPhotoPickSheet(
    BuildContext context, List<MediaItem> photos) {
  return showModalBottomSheet<MediaItem>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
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
                      path: photos[i].path, type: photos[i].type, radius: 4),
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
