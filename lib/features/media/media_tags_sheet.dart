import 'package:material_ui/material_ui.dart';

import '../../data/repository.dart';
import '../../theme.dart';
import '../../widgets/tag_editor.dart';

/// Bottom sheet to edit the tags of one photo or video (spec 022: tags
/// belong to the asset). Removing the last tag is allowed here; the "at least
/// one tag" rule applies to the capture flow only.
Future<void> showAssetTagsSheet(BuildContext context, int assetId) async {
  final tags = await MomentsRepository.instance.tagsOfAsset(assetId);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AssetTagsSheet(assetId: assetId, initial: tags),
  );
}

class _AssetTagsSheet extends StatefulWidget {
  const _AssetTagsSheet({required this.assetId, required this.initial});

  final int assetId;
  final List<String> initial;

  @override
  State<_AssetTagsSheet> createState() => _AssetTagsSheetState();
}

class _AssetTagsSheetState extends State<_AssetTagsSheet> {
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
    await MomentsRepository.instance.setAssetTags(
      widget.assetId,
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
              style: TextStyle(
                fontFamily: displayFont,
                fontSize: 22,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            TagEditor(
              controller: _tags,
              autofocus: true,
              maxSuggestions: 4,
              onSubmitEmpty: _saving ? null : _save,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
