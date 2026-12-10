import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/text.dart';
import '../../data/gallery/gallery_capture.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/capture_button.dart';
import '../../widgets/media_thumb.dart';
import 'capture_flow.dart';
import 'gallery_picker_screen.dart';
import 'tag_step_screen.dart';

/// Repeated capture into one draft batch (REQUIREMENTS 5.1, Step 2 + 5.3).
///
/// Photos and videos are taken with the phone's own camera app (spec 018,
/// feedback F-26), one shot per launch; every shot is saved into the phone's
/// gallery (`DCIM/Camera`) immediately and added to the draft (spec 022).
/// **Gallery** opens the in-app picker.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, this.target});

  /// Where the batch goes; `null` = ask tags + moment afterwards (Flow A).
  final CaptureTarget? target;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  final _repo = MomentsRepository.instance;
  final _picker = ImagePicker();

  bool _busy = false;
  List<MediaItem> _drafts = [];

  @override
  void initState() {
    super.initState();
    _loadDrafts();
  }

  Future<void> _loadDrafts() async {
    final items = await _repo.draftItems();
    if (mounted) setState(() => _drafts = items);
  }

  void _append(List<MediaItem> items) {
    if (items.isEmpty || !mounted) return;
    setState(() => _drafts = [..._drafts, ...items]);
  }

  /// Opens the phone's camera app; the file it returns (a copy in the app
  /// cache) is moved into the phone's gallery and added to the draft.
  Future<void> _shoot(MediaType type) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = type == MediaType.video
          ? await _picker.pickVideo(source: ImageSource.camera)
          : await _picker.pickImage(source: ImageSource.camera);
      if (file != null) _append([await captureToGallery(file.path, type)]);
    } on PlatformException catch (e) {
      _toast(
        e.code == 'no_available_camera'
            ? 'No camera app found on this phone.'
            : 'The camera app could not be opened.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFromGallery() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      _append(await openGalleryPicker(context));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeDraft(MediaItem item) async {
    await _repo.removeDraftItem(item);
    if (mounted) setState(() => _drafts.removeWhere((d) => d.id == item.id));
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _finish() async {
    if (!mounted || _drafts.isEmpty) return;
    final target = widget.target;
    final count = _drafts.length;

    // Flow B: everything is known, save directly.
    if (target != null && target.tags != null) {
      setState(() => _busy = true);
      try {
        final id = await _repo.commitDraft(
          tags: target.tags!,
          newMomentName: target.newName,
          newMomentDate: target.newDate,
        );
        if (!mounted) return;
        finishCaptureFlow(
          context,
          message: '${itemCount(count)} saved to "${target.newName}"',
          openMomentId: id,
        );
      } catch (_) {
        if (mounted) setState(() => _busy = false);
        _toast('Could not save. Please try again.');
      }
      return;
    }

    // Existing moment (5.4): ask tags, pre-filled with the moment's last tags.
    final initialTags = target?.momentId == null
        ? const <String>[]
        : await _repo.lastTagsOfMoment(target!.momentId!);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TagStepScreen(
          itemCount: count,
          initialTags: initialTags,
          targetMomentId: target?.momentId,
          targetLabel: target?.label,
        ),
      ),
    );
    // Back from the tag step without saving: refresh in case items changed.
    _loadDrafts();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final label = widget.target?.label;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close (draft is kept)',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Capture', style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text(
                    label == null
                        ? "Opens your phone's camera app."
                        : 'To: $label',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: muted,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _drafts.isEmpty
                  ? _EmptyDraft(color: muted)
                  : _DraftGrid(items: _drafts, onRemove: _removeDraft),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.image_outlined, size: 16, color: muted),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      "Shots are saved in your phone's gallery (DCIM/Camera).",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _Action(
                    hexcode: '1F5BC', // framed picture
                    label: 'Gallery',
                    semantics: 'Pick from gallery',
                    size: 56,
                    iconSize: 34,
                    onPressed: _busy ? null : _pickFromGallery,
                  ),
                  _Action(
                    hexcode: CaptureButton.cameraHexcode,
                    label: 'Photo',
                    semantics: 'Take photo with the camera app',
                    size: 72,
                    iconSize: 48,
                    onPressed: _busy ? null : () => _shoot(MediaType.photo),
                  ),
                  _Action(
                    hexcode: '1F4F9', // video camera
                    label: 'Video',
                    semantics: 'Record video with the camera app',
                    size: 56,
                    iconSize: 36,
                    onPressed: _busy ? null : () => _shoot(MediaType.video),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: FilledButton(
                onPressed: _drafts.isEmpty || _busy ? null : _finish,
                child: Text(
                  _drafts.isEmpty ? 'Done' : 'Done (${_drafts.length})',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.hexcode,
    required this.label,
    required this.semantics,
    required this.size,
    required this.iconSize,
    required this.onPressed,
  });

  final String hexcode;
  final String label;
  final String semantics;
  final double size;
  final double iconSize;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EmojiCircleButton(
            hexcode: hexcode,
            label: semantics,
            size: size,
            iconSize: iconSize,
            onPressed: onPressed,
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyDraft extends StatelessWidget {
  const _EmptyDraft({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Text(
          "Take photos and videos with your phone's camera app, or pick them "
          'from your gallery. They collect here until you tap Done.',
          textAlign: TextAlign.center,
          style: TextStyle(color: color, fontSize: 15, height: 1.5),
        ),
      ),
    );
  }
}

class _DraftGrid extends StatelessWidget {
  const _DraftGrid({required this.items, required this.onRemove});

  final List<MediaItem> items;
  final ValueChanged<MediaItem> onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: MediaThumb(
                path: item.path,
                type: item.type,
                storeId: item.storeId,
              ),
            ),
            Positioned(
              top: -8,
              right: -8,
              child: Semantics(
                button: true,
                label: 'Remove item',
                child: GestureDetector(
                  onTap: () => onRemove(item),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.outline),
                    ),
                    child: Icon(Icons.close, size: 14, color: scheme.onSurface),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
