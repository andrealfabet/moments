import 'dart:async';

import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';
import '../../widgets/media_thumb.dart';
import 'capture_flow.dart';
import 'tag_step_screen.dart';

enum _Mode { photo, video }

/// Repeated capture into one draft batch (REQUIREMENTS 5.1, Step 2 + 5.3).
/// Every shot is saved to local storage immediately as a draft item.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, this.target});

  /// Where the batch goes; `null` = ask tags + moment afterwards (Flow A).
  final CaptureTarget? target;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen>
    with WidgetsBindingObserver {
  final _repo = MomentsRepository.instance;

  CameraController? _controller;
  String? _cameraError;
  bool _busy = false;
  _Mode _mode = _Mode.photo;
  bool _recording = false;
  Duration _recordElapsed = Duration.zero;
  Timer? _recordTimer;
  List<MediaItem> _drafts = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDrafts();
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recordTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (state == AppLifecycleState.inactive) {
      if (c != null && c.value.isInitialized) {
        if (_recording) _stopVideo();
        _controller = null;
        c.dispose();
        if (mounted) setState(() {});
      }
    } else if (state == AppLifecycleState.resumed && _controller == null) {
      _initCamera();
    }
  }

  Future<void> _loadDrafts() async {
    final items = await _repo.draftItems();
    if (mounted) setState(() => _drafts = items);
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _cameraError = 'No camera found.');
        return;
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        back,
        ResolutionPreset.high, // high, not max: lighter files & memory
        enableAudio: true,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _cameraError = null;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(
        () => _cameraError = e.code == 'CameraAccessDenied'
            ? 'Camera permission denied. Enable it in Settings, or pick from your gallery.'
            : 'The camera could not be opened.',
      );
    }
  }

  Future<void> _addItem(
    String path,
    MediaType type, {
    bool move = false,
    String? name,
  }) async {
    final item = await _repo.addDraft(
      path,
      type: type,
      move: move,
      originalName: name,
    );
    if (mounted) setState(() => _drafts = [..._drafts, item]);
  }

  Future<void> _takePhoto() async {
    final c = _controller;
    if (c == null || _busy || c.value.isTakingPicture) return;
    setState(() => _busy = true);
    try {
      final file = await c.takePicture();
      await _addItem(file.path, MediaType.photo, move: true);
    } on CameraException {
      _toast('Could not take the photo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleVideo() async {
    if (_recording) {
      await _stopVideo();
    } else {
      final c = _controller;
      if (c == null || _busy) return;
      try {
        await c.startVideoRecording();
        _recordElapsed = Duration.zero;
        _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) {
            setState(() => _recordElapsed += const Duration(seconds: 1));
          }
        });
        setState(() => _recording = true);
      } on CameraException {
        _toast('Could not record video.');
      }
    }
  }

  Future<void> _stopVideo() async {
    final c = _controller;
    _recordTimer?.cancel();
    if (c == null || !c.value.isRecordingVideo) {
      if (mounted) setState(() => _recording = false);
      return;
    }
    try {
      final file = await c.stopVideoRecording();
      if (mounted) setState(() => _recording = false);
      await _addItem(file.path, MediaType.video, move: true);
    } on CameraException {
      if (mounted) setState(() => _recording = false);
      _toast('Could not save the video.');
    }
  }

  Future<void> _pickFromGallery() async {
    final picked = await ImagePicker().pickMultipleMedia();
    for (final f in picked) {
      final type = MediaType.fromPath(f.path) == MediaType.video
          ? MediaType.video
          : MediaType.photo;
      await _addItem(f.path, type, name: f.name);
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
    if (_recording) await _stopVideo();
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

  String get _elapsedLabel {
    final m = _recordElapsed.inMinutes.toString().padLeft(2, '0');
    final s = (_recordElapsed.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    const fg = Colors.white;
    return Theme(
      data: buildTheme(Brightness.dark),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              _TopBar(
                targetLabel: widget.target?.label,
                recording: _recording,
                elapsed: _elapsedLabel,
                onClose: () => Navigator.of(context).maybePop(),
              ),
              Expanded(child: _buildPreview()),
              if (_drafts.isNotEmpty)
                _DraftStrip(items: _drafts, onRemove: _removeDraft),
              const SizedBox(height: 12),
              _ModeSwitch(
                value: _mode,
                enabled: !_recording,
                onChanged: (m) => setState(() => _mode = m),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          tooltip: 'Pick from gallery',
                          onPressed: _recording ? null : _pickFromGallery,
                          icon: const Icon(
                            Icons.photo_library_outlined,
                            color: fg,
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                    _Shutter(
                      mode: _mode,
                      recording: _recording,
                      enabled: _controller != null && !_busy,
                      onPressed: _mode == _Mode.photo
                          ? _takePhoto
                          : _toggleVideo,
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _drafts.isEmpty ? null : _finish,
                          style: TextButton.styleFrom(
                            foregroundColor: fg,
                            disabledForegroundColor: Colors.white38,
                            textStyle: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: Text(
                            _drafts.isEmpty
                                ? 'Done'
                                : 'Done (${_drafts.length})',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview() {
    final c = _controller;
    if (_cameraError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _cameraError!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, height: 1.5),
          ),
        ),
      );
    }
    if (c == null || !c.value.isInitialized) {
      return const SizedBox.expand();
    }
    final size = c.value.previewSize;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            // previewSize is landscape; the UI is portrait.
            width: size?.height ?? 1,
            height: size?.width ?? 1,
            child: CameraPreview(c),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.targetLabel,
    required this.recording,
    required this.elapsed,
    required this.onClose,
  });

  final String? targetLabel;
  final bool recording;
  final String elapsed;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Close (draft is kept)',
            onPressed: onClose,
            icon: const Icon(Icons.close, color: Colors.white),
          ),
          Expanded(
            child: Center(
              child: recording
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          elapsed,
                          style: const TextStyle(
                            color: Colors.white,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    )
                  : targetLabel == null
                  ? const SizedBox.shrink()
                  : Text(
                      'To: $targetLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _DraftStrip extends StatelessWidget {
  const _DraftStrip({required this.items, required this.onRemove});

  final List<MediaItem> items;
  final ValueChanged<MediaItem> onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 76,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        scrollDirection: Axis.horizontal,
        reverse: true,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final item = items[items.length - 1 - i];
          return SizedBox(
            width: 56,
            height: 56,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: MediaThumb(path: item.path, type: item.type),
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
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: Colors.black,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white54),
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final _Mode value;
  final bool enabled;
  final ValueChanged<_Mode> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget item(_Mode m, String label) {
      final selected = m == value;
      return TextButton(
        onPressed: enabled ? () => onChanged(m) : null,
        style: TextButton.styleFrom(
          foregroundColor: selected ? Colors.white : Colors.white60,
          disabledForegroundColor: selected ? Colors.white : Colors.white30,
          textStyle: TextStyle(
            fontSize: 14,
            letterSpacing: 0.6,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        child: Text(label),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [item(_Mode.photo, 'PHOTO'), item(_Mode.video, 'VIDEO')],
    );
  }
}

class _Shutter extends StatelessWidget {
  const _Shutter({
    required this.mode,
    required this.recording,
    required this.enabled,
    required this.onPressed,
  });

  final _Mode mode;
  final bool recording;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final inner = mode == _Mode.video
        ? AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: recording ? 26 : 54,
            height: recording ? 26 : 54,
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(recording ? 6 : 27),
            ),
          )
        : Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          );
    return Semantics(
      button: true,
      label: mode == _Mode.photo
          ? 'Take photo'
          : (recording ? 'Stop recording' : 'Start recording'),
      child: GestureDetector(
        onTap: enabled || recording ? onPressed : null,
        child: Opacity(
          opacity: enabled || recording ? 1 : 0.4,
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
            ),
            alignment: Alignment.center,
            child: inner,
          ),
        ),
      ),
    );
  }
}
