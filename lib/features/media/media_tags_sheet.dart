import 'package:material_ui/material_ui.dart';

import '../../data/repository.dart';
import '../../widgets/tag_editor.dart';

/// Bottom sheet to edit the tags of one media item (FR-02, min. 1 tag).
Future<void> showMediaTagsSheet(BuildContext context, int mediaId) async {
  final tags = await MomentsRepository.instance.tagsOfMedia(mediaId);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _MediaTagsSheet(mediaId: mediaId, initial: tags),
  );
}

class _MediaTagsSheet extends StatefulWidget {
  const _MediaTagsSheet({required this.mediaId, required this.initial});

  final int mediaId;
  final List<String> initial;

  @override
  State<_MediaTagsSheet> createState() => _MediaTagsSheetState();
}

class _MediaTagsSheetState extends State<_MediaTagsSheet> {
  late final _tags = TagEditorController(widget.initial);
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _tags.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tags.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await MomentsRepository.instance.setMediaTags(
      widget.mediaId,
      _tags.effectiveTags,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(
              'Tags of this item',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'At least one tag.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TagEditor(controller: _tags, maxSuggestions: 4),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _tags.hasAny && !_saving ? _save : null,
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
