import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../app.dart';
import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/gallery/media_source.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';
import '../../widgets/dashed_border.dart';
import '../gallery/add_to_moment_sheet.dart';
import '../lock/lock_flow.dart';
import '../moment/delete_moment.dart';
import 'media_tags_sheet.dart';

/// Full-screen swipeable viewer for photos and videos, with a paper panel
/// at the bottom: the photo's tags, its moments, **Add to moment** and the
/// file details (spec 022). Works for moment items and gallery assets alike.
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

  /// The panel shows only a one-line summary (kept while paging).
  bool _collapsed = false;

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

  // Sheets open with this (outer) context so they follow the app theme,
  // not the viewer's dark one.
  void _editTags(int assetId) => showAssetTagsSheet(context, assetId);

  void _addToMoment(int assetId) => showAddToMomentSheet(context, [assetId]);

  void _openMoment(Moment moment) => openMoment(context, moment);

  @override
  Widget build(BuildContext context) {
    final current = _current;
    return Theme(
      data: buildTheme(Brightness.dark),
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(
            current == null ? '' : formatTakenAt(current.capturedAt),
            style: const TextStyle(fontSize: 16, color: Colors.white),
          ),
          actions: [
            // Both actions need the item's moment (spec 022).
            if (current?.momentId != null)
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (v) =>
                    v == 'cover' ? _setCover() : _removeFromMoment(),
                itemBuilder: (_) => [
                  if (current!.type == MediaType.photo)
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
        body: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: _items.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final item = _items[i];
                  return switch (item.type) {
                    MediaType.photo => _PhotoPage(item: item),
                    MediaType.video => _VideoPage(
                      key: ValueKey(item.id),
                      item: item,
                    ),
                    MediaType.file => _FilePage(
                      name: item.originalName ?? 'File',
                    ),
                  };
                },
              ),
            ),
            if (current != null)
              _InfoPanel(
                item: current,
                collapsed: _collapsed,
                onToggle: () => setState(() => _collapsed = !_collapsed),
                onEditTags: _editTags,
                onAddToMoment: _addToMoment,
                onOpenMoment: _openMoment,
              ),
          ],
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

/// What the panel shows for one photo.
class _PanelData {
  const _PanelData({
    required this.assetId,
    required this.tags,
    required this.moments,
    this.asset,
  });

  final int assetId;
  final List<String> tags;
  final AssetMoments moments;
  final Asset? asset;
}

/// Bottom paper panel of the viewer (spec 022): **Tags** (chips with × and a
/// dashed **Add tag**), **In moments** (unlocked moments open on tap; locked
/// ones are only counted), **Add to moment** and the footer
/// "IMG_….jpg · DCIM/Camera · 3.1 MB". It stays light on the black viewer,
/// at most half the screen high and scrollable; it can collapse to one line.
class _InfoPanel extends StatefulWidget {
  const _InfoPanel({
    required this.item,
    required this.collapsed,
    required this.onToggle,
    required this.onEditTags,
    required this.onAddToMoment,
    required this.onOpenMoment,
  });

  final MediaItem item;
  final bool collapsed;
  final VoidCallback onToggle;
  final void Function(int assetId) onEditTags;
  final void Function(int assetId) onAddToMoment;
  final void Function(Moment moment) onOpenMoment;

  @override
  State<_InfoPanel> createState() => _InfoPanelState();
}

class _InfoPanelState extends State<_InfoPanel> {
  final _repo = MomentsRepository.instance;

  /// Kept while the next photo loads so the panel does not jump.
  _PanelData? _data;
  int _load = 0;

  int get _assetId => widget.item.assetId;

  @override
  void initState() {
    super.initState();
    _repo.revision.addListener(_reload);
    _reload();
  }

  @override
  void didUpdateWidget(_InfoPanel old) {
    super.didUpdateWidget(old);
    if (old.item.assetId != _assetId) _reload();
  }

  @override
  void dispose() {
    _repo.revision.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final id = ++_load;
    final assetId = _assetId;
    final tags = await _repo.tagsOfAsset(assetId);
    final moments = await _repo.momentsOfAsset(assetId);
    final asset = await _repo.asset(assetId);
    if (!mounted || id != _load) return;
    setState(
      () => _data = _PanelData(
        assetId: assetId,
        tags: tags,
        moments: moments,
        asset: asset,
      ),
    );
  }

  /// Removing the last tag is allowed (spec 022).
  Future<void> _removeTag(String tag) async {
    final data = _data;
    if (data == null || data.assetId != _assetId) return;
    await _repo.setAssetTags(_assetId, [
      for (final t in data.tags)
        if (t != tag) t,
    ]);
  }

  String? _footer(_PanelData? data) {
    final asset = data?.asset;
    final path = asset?.path ?? widget.item.path;
    final name =
        asset?.displayName ??
        widget.item.originalName ??
        (path.isEmpty ? null : path.split(RegExp(r'[/\\]')).last);
    final parts = [
      if (name != null && name.isNotEmpty) name,
      if (asset?.album != null && asset!.album!.isNotEmpty) asset.album!,
      if (asset?.size != null && asset!.size! > 0) formatBytes(asset.size!),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Theme(
      data: buildTheme(Brightness.light),
      child: Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          return Material(
            color: AppColors.lightSurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                ),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _PanelHandle(
                        collapsed: widget.collapsed,
                        onToggle: widget.onToggle,
                      ),
                      if (widget.collapsed)
                        _summary(context, data)
                      else
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                            child: _details(context, scheme, data),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// One line when collapsed: the tags, or "No tags".
  Widget _summary(BuildContext context, _PanelData? data) {
    final scheme = Theme.of(context).colorScheme;
    final tags = data?.tags ?? const <String>[];
    return InkWell(
      onTap: widget.onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: SizedBox(
          height: 32,
          child: Row(
            children: [
              Icon(
                Icons.sell_outlined,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tags.isEmpty ? 'No tags' : tags.join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tags.isEmpty
                        ? scheme.onSurfaceVariant
                        : scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _details(BuildContext context, ColorScheme scheme, _PanelData? data) {
    final label = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: scheme.onSurfaceVariant,
    );
    final moments = data?.moments.moments ?? const <Moment>[];
    final locked = data?.moments.lockedCount ?? 0;
    final footer = _footer(data);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Tags', style: label),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final t in data?.tags ?? const <String>[])
              _PanelTagChip(tag: t, onRemove: () => _removeTag(t)),
            _AddTagChip(onTap: () => widget.onEditTags(_assetId)),
          ],
        ),
        if (moments.isNotEmpty || locked > 0) ...[
          const SizedBox(height: 16),
          Text('In moments', style: label),
          const SizedBox(height: 4),
          for (final m in moments)
            _MomentRow(moment: m, onTap: () => widget.onOpenMoment(m)),
          if (locked > 0) _LockedRow(count: locked),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => widget.onAddToMoment(_assetId),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add to moment'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              foregroundColor: scheme.onSurface,
              side: BorderSide(color: scheme.outline),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
        if (footer != null) ...[
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Text(
            footer,
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

/// Small handle on top of the panel; tap or drag to collapse / expand.
class _PanelHandle extends StatelessWidget {
  const _PanelHandle({required this.collapsed, required this.onToggle});

  final bool collapsed;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: collapsed ? 'Show details' : 'Hide details',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onToggle,
        onVerticalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if ((v > 0 && !collapsed) || (v < 0 && collapsed)) onToggle();
        },
        child: SizedBox(
          height: 28,
          child: Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFA8A39A),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A 34 px tag chip with a × in a 44 px tall row.
class _PanelTagChip extends StatelessWidget {
  const _PanelTagChip({required this.tag, required this.onRemove});

  final String tag;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 44,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Container(
            height: 34,
            padding: const EdgeInsets.only(left: 12, right: 32),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFF1EFEA),
              borderRadius: BorderRadius.circular(17),
            ),
            child: Text(tag, style: const TextStyle(fontSize: 14)),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 38,
            child: Semantics(
              button: true,
              label: 'Remove tag $tag',
              excludeSemantics: true,
              child: InkResponse(
                onTap: onRemove,
                radius: 18,
                child: Icon(
                  Icons.close,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dashed "+ Add tag" chip.
class _AddTagChip extends StatelessWidget {
  const _AddTagChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Add tag',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: DashedBorder(
            color: const Color(0xFFA8A39A),
            radius: BorderRadius.circular(17),
            child: Material(
              type: MaterialType.transparency,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  height: 34,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, size: 16, color: scheme.onSurface),
                        const SizedBox(width: 4),
                        const Text(
                          'Add tag',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An unlocked moment the photo is in; opens it.
class _MomentRow extends StatelessWidget {
  const _MomentRow({required this.moment, required this.onTap});

  final Moment moment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    moment.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: displayFont,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatMomentDate(moment.dateKey),
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// "In a locked moment" / "In 2 locked moments": the names stay hidden and
/// the row does not open anything (spec 015, 022).
class _LockedRow extends StatelessWidget {
  const _LockedRow({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Icon(Icons.lock_outline, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Text(
            count == 1 ? 'In a locked moment' : 'In $count locked moments',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
