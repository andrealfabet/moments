import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../data/models.dart';
import '../../data/repository.dart';
import '../../app.dart';
import '../../theme.dart';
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
    showAppMessage('Sampul momen diperbarui');
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus item ini?'),
        content: const Text('File akan dihapus dari aplikasi.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await MomentsRepository.instance.deleteMedia(_items[_index]);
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
                tooltip: 'Tag',
                onPressed: () => showMediaTagsSheet(context, _current!.id),
                icon: const Icon(Icons.sell_outlined),
              ),
            if (_current != null)
              PopupMenuButton<String>(
                tooltip: 'Lainnya',
                onSelected: (v) => v == 'cover' ? _setCover() : _delete(),
                itemBuilder: (_) => [
                  if (_current!.momentId != null &&
                      _current!.type == MediaType.photo)
                    const PopupMenuItem(
                      value: 'cover',
                      child: Text('Jadikan sampul momen'),
                    ),
                  const PopupMenuItem(value: 'delete', child: Text('Hapus')),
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
              MediaType.photo => _PhotoPage(path: item.path),
              MediaType.video => _VideoPage(
                key: ValueKey(item.id),
                path: item.path,
              ),
              MediaType.file => _FilePage(name: item.originalName ?? 'File'),
            };
          },
        ),
      ),
    );
  }
}

class _PhotoPage extends StatelessWidget {
  const _PhotoPage({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return InteractiveViewer(
      maxScale: 5,
      child: Center(
        child: Image.file(
          File(path),
          fit: BoxFit.contain,
          // 2x screen width keeps zoom sharp without full-res decoding.
          cacheWidth: (size.width * dpr * 2).round(),
        ),
      ),
    );
  }
}

class _VideoPage extends StatefulWidget {
  const _VideoPage({super.key, required this.path});

  final String path;

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  late final VideoPlayerController _video = VideoPlayerController.file(
    File(widget.path),
  );

  @override
  void initState() {
    super.initState();
    _video.initialize().then((_) {
      if (mounted) setState(() {});
    });
    _video.addListener(_onTick);
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _video.removeListener(_onTick);
    _video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_video.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white54),
      );
    }
    final playing = _video.value.isPlaying;
    return GestureDetector(
      onTap: () => playing ? _video.pause() : _video.play(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          AspectRatio(
            aspectRatio: _video.value.aspectRatio,
            child: VideoPlayer(_video),
          ),
          if (!playing)
            Semantics(
              button: true,
              label: 'Putar video',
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
              _video,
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
