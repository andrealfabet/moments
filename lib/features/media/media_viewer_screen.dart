import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../data/gallery/media_source.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../app.dart';
import '../../theme.dart';
import '../moment/delete_moment.dart';
import 'media_tags_sheet.dart';

/// Full-screen swipeable viewer for photos and videos.
class MediaViewerScreen extends StatefulWidget {
  const MediaViewerScreen({
    super.key,
    required this.items,
    required this.initialIndex,
  });

  final List<MediaItem> items;
  final int initialIndex;

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  late final PageController _pages = PageController(
    initialPage: widget.initialIndex,
  );
  late final List<MediaItem> _items = [...widget.items];
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  MediaItem? get _current =>
      _items.isEmpty ? null : _items[_index.clamp(0, _items.length - 1)];

  Future<void> _setCover() async {
    final item = _current;
    if (item?.momentId == null) return;
    await MomentsRepository.instance.setCover(item!.momentId!, item.id);
    showAppMessage('Moment cover updated');
  }

  /// Removes the current item from its moment (spec 022); it stays in
  /// Gallery with its tags.
  Future<void> _removeFromMoment() async {
    if (!await confirmRemoveFromMoment(context, 1)) return;
    await MomentsRepository.instance.removeFromMoment([_items[_index]]);
    if (!mounted) return;
    setState(() {
      _items.removeAt(_index);
      if (_index >= _items.length) _index = _items.length - 1;
    });
    if (_items.isEmpty) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: buildTheme(Brightness.dark),
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(
            '${_index + 1} / ${_items.length}',
            style: const TextStyle(fontSize: 16, color: Colors.white),
          ),
          actions: [
            if (_current?.momentId != null)
              IconButton(
                tooltip: 'Tags',
                onPressed: () => showMediaTagsSheet(context, _current!.id),
                icon: const Icon(Icons.sell_outlined),
              ),
            // Both actions need the item's moment (spec 022).
            if (_current?.momentId != null)
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (v) =>
                    v == 'cover' ? _setCover() : _removeFromMoment(),
                itemBuilder: (_) => [
                  if (_current!.type == MediaType.photo)
                    const PopupMenuItem(
                      value: 'cover',
                      child: Text('Set as cover'),
                    ),
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text('Remove from moment'),
                  ),
                ],
              ),
          ],
        ),
        body: PageView.builder(
          controller: _pages,
          itemCount: _items.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) {
            final item = _items[i];
            return switch (item.type) {
              MediaType.photo => _PhotoPage(item: item),
              MediaType.video => _VideoPage(key: ValueKey(item.id), item: item),
              MediaType.file => _FilePage(name: item.originalName ?? 'File'),
            };
          },
        ),
      ),
    );
  }
}

class _PhotoPage extends StatelessWidget {
  const _PhotoPage({required this.item});

  /// An app file or a photo of the phone's gallery (spec 022).
  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return InteractiveViewer(
      maxScale: 5,
      child: Center(
        child: Image(
          // 2x screen width keeps zoom sharp without full-res decoding.
          image: ResizeImage.resizeIfNeeded(
            (size.width * dpr * 2).round(),
            null,
            mediaItemImage(item),
          ),
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const Icon(
            Icons.broken_image_outlined,
            color: Colors.white70,
            size: 48,
          ),
        ),
      ),
    );
  }
}

class _VideoPage extends StatefulWidget {
  const _VideoPage({super.key, required this.item});

  /// An app file or a video of the phone's gallery (spec 022).
  final MediaItem item;

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  /// Plays app files from their path and gallery videos from their
  /// `content://` uri (spec 022).
  Future<void> _open() async {
    final item = widget.item;
    try {
      final uri = await mediaVideoUri(
        path: item.path,
        storeId: item.storeId,
        type: item.type,
      );
      if (!mounted) return;
      if (uri == null) {
        setState(() => _failed = true);
        return;
      }
      final video = uri.scheme == 'file'
          ? VideoPlayerController.file(File.fromUri(uri))
          : VideoPlayerController.contentUri(uri);
      _controller = video;
      video.addListener(_onTick);
      await video.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = _controller;
    if (_failed) {
      return const Center(
        child: Icon(
          Icons.videocam_off_outlined,
          color: Colors.white70,
          size: 48,
        ),
      );
    }
    if (video == null || !video.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white54),
      );
    }
    final playing = video.value.isPlaying;
    return GestureDetector(
      onTap: () => playing ? video.pause() : video.play(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          AspectRatio(
            aspectRatio: video.value.aspectRatio,
            child: VideoPlayer(video),
          ),
          if (!playing)
            Semantics(
              button: true,
              label: 'Play video',
              child: Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 40,
                ),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: VideoProgressIndicator(
              video,
              allowScrubbing: true,
              colors: const VideoProgressColors(
                playedColor: AppColors.accent,
                bufferedColor: Colors.white24,
                backgroundColor: Colors.white12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilePage extends StatelessWidget {
  const _FilePage({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.insert_drive_file_outlined,
            color: Colors.white70,
            size: 48,
          ),
          const SizedBox(height: 12),
          Text(name, style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}
