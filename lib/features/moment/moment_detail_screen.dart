import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/black_hole.dart';
import '../../widgets/media_grid.dart';
import '../capture/capture_flow.dart';
import '../diary/diary_page_screen.dart';
import '../diary/page_model.dart';
import '../lock/lock_flow.dart';
import '../tag/tag_detail_screen.dart';
import 'delete_moment.dart';
import 'edit_moment_screen.dart';

/// Red used for destructive actions (spec 016).
const _danger = deleteRed;

class MomentDetailScreen extends StatefulWidget {
  const MomentDetailScreen({super.key, required this.momentId});

  final int momentId;

  @override
  State<MomentDetailScreen> createState() => _MomentDetailScreenState();
}

class _MomentDetailScreenState extends State<MomentDetailScreen> {
  final _repo = MomentsRepository.instance;
  late Future<_Data?> _data = _load();

  /// Tags selected as filter (spec 016); empty = show all media.
  final _filter = <String>{};

  /// Selected media ids; `null` when not in selection mode (spec 016).
  Set<int>? _selection;

  @override
  void initState() {
    super.initState();
    _repo.revision.addListener(_reload);
  }

  @override
  void dispose() {
    _repo.revision.removeListener(_reload);
    super.dispose();
  }

  void _reload() => setState(() => _data = _load());

  Future<_Data?> _load() async {
    final moment = await _repo.moment(widget.momentId);
    if (moment == null) return null;
    return _Data(
      moment: moment,
      media: await _repo.mediaOfMoment(moment.id),
      tags: await _repo.tagsOfMoment(moment.id),
      tagsByMedia: await _repo.tagsByMediaOfMoment(moment.id),
    );
  }

  void _toggleTag(String tag) => setState(() {
    if (!_filter.remove(tag)) _filter.add(tag);
  });

  void _openTag(String tag) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => TagDetailScreen(tag: tag)));

  void _startSelection(MediaItem item) =>
      setState(() => (_selection ??= <int>{}).add(item.id));

  void _toggleSelected(MediaItem item) => setState(() {
    final selection = _selection;
    if (selection != null && !selection.remove(item.id)) {
      selection.add(item.id);
    }
  });

  void _exitSelection() => setState(() => _selection = null);

  /// Deletes the selected media after confirmation (spec 016). Deleting
  /// every item of Unsorted deletes Unsorted too, so its screen closes
  /// (spec 021).
  Future<void> _deleteSelected(List<MediaItem> selected, _Data data) async {
    final n = selected.length;
    final closes = data.moment.isUnsorted && n == data.media.length;
    if (n == 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${itemCount(n)}?'),
        content: const Text(
          'They are removed from this moment and from the app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          _DangerButton(onPressed: () => Navigator.pop(context, true)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final navigator = Navigator.of(context);
    await playBlackHole(
      context,
      whileCovered: () async {
        await _repo.deleteMediaItems(selected);
        if (closes && mounted) navigator.pop();
      },
    );
    if (mounted) _exitSelection();
    showAppMessage('${itemCount(n)} deleted');
  }

  /// Deletes the moment; its items move to Unsorted, or Unsorted is deleted
  /// with its items (spec 021). Closes this screen while it is covered.
  Future<void> _deleteMoment(Moment moment, int mediaCount) {
    final navigator = Navigator.of(context);
    return confirmDeleteMoment(
      context,
      moment,
      items: mediaCount,
      whileCovered: () {
        if (mounted) navigator.pop();
      },
    );
  }

  void _onMenu(String value, _Data data) {
    switch (value) {
      case 'edit':
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => EditMomentScreen(moment: data.moment),
          ),
        );
      case 'lock':
        lockMoment(context, data.moment);
      case 'unlock':
        removeMomentLock(context, data.moment);
      case 'delete':
        _deleteMoment(data.moment, data.media.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data?>(
      future: _data,
      builder: (context, snap) {
        final data = snap.data;
        final scheme = Theme.of(context).colorScheme;
        final selection = data == null ? null : _selection;
        // Tags that no longer exist (e.g. after editing) stop filtering.
        final filter = data == null
            ? const <String>{}
            : _filter.intersection(data.tags.toSet());
        final shown = data == null
            ? const <MediaItem>[]
            : filter.isEmpty
            ? data.media
            : [
                for (final m in data.media)
                  if (data.tagsByMedia[m.id]?.any(filter.contains) ?? false) m,
              ];
        final selected = data == null || selection == null
            ? const <MediaItem>[]
            : [
                for (final m in data.media)
                  if (selection.contains(m.id)) m,
              ];
        return PopScope(
          canPop: selection == null,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _exitSelection();
          },
          child: Scaffold(
            appBar: selection != null
                ? AppBar(
                    leading: IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                      onPressed: _exitSelection,
                    ),
                    title: Text('${selected.length} selected'),
                    actions: [
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline),
                        color: _danger,
                        disabledColor: scheme.onSurface.withValues(alpha: 0.38),
                        onPressed: selected.isEmpty
                            ? null
                            : () => _deleteSelected(selected, data!),
                      ),
                    ],
                  )
                : AppBar(
                    actions: [
                      if (data != null)
                        PopupMenuButton<String>(
                          tooltip: 'More',
                          onSelected: (v) => _onMenu(v, data),
                          itemBuilder: (_) => [
                            // Unsorted: Delete only (spec 021).
                            if (data.moment.isUnsorted)
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  'Delete Unsorted',
                                  style: TextStyle(color: _danger),
                                ),
                              ),
                            if (!data.moment.isUnsorted) ...[
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit moment'),
                              ),
                              data.moment.locked
                                  ? const PopupMenuItem(
                                      value: 'unlock',
                                      child: Text('Remove lock'),
                                    )
                                  : const PopupMenuItem(
                                      value: 'lock',
                                      child: Text('Lock moment'),
                                    ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete moment'),
                              ),
                            ],
                          ],
                        ),
                    ],
                  ),
            body: data == null
                ? const SizedBox.shrink()
                : CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  if (data.moment.isUnsorted) ...[
                                    Icon(
                                      unsortedIcon,
                                      size: 26,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  Expanded(
                                    child: Text(
                                      data.moment.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _subtitle(data, shown.length, filter.isEmpty),
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              // Unsorted has no diary page and takes no new
                              // media (spec 021).
                              if (!data.moment.isUnsorted) ...[
                                const SizedBox(height: 20),
                                _DiaryCard(moment: data.moment),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () => openCapture(
                                    context,
                                    target: CaptureTarget.existing(
                                      momentId: data.moment.id,
                                      label: momentLabel(
                                        data.moment.name,
                                        data.moment.dateKey,
                                      ),
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: scheme.onSurface,
                                    side: BorderSide(color: scheme.outline),
                                    minimumSize: const Size(0, 44),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.add_a_photo_outlined,
                                    size: 20,
                                  ),
                                  label: const Text('Add media'),
                                ),
                              ],
                              if (data.tags.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final t in data.tags)
                                      _TagFilterChip(
                                        tag: t,
                                        selected: filter.contains(t),
                                        onTap: () => _toggleTag(t),
                                        onLongPress: () => _openTag(t),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                        sliver: MediaGrid(
                          items: shown,
                          selection: selection,
                          onToggle: _toggleSelected,
                          onLongPress: _startSelection,
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// "12 Dec 2026 · 8 items", "… · 3 of 8 items · filtered"; Unsorted has no
/// date (spec 021).
String _subtitle(_Data data, int shown, bool unfiltered) {
  final m = data.moment;
  final total = itemCount(data.media.length);
  if (m.isUnsorted) {
    return unfiltered
        ? '$total from deleted moments'
        : '$shown of $total · filtered';
  }
  final date = formatMomentDate(m.dateKey);
  return unfiltered ? '$date · $total' : '$date · $shown of $total · filtered';
}

class _Data {
  const _Data({
    required this.moment,
    required this.media,
    required this.tags,
    required this.tagsByMedia,
  });

  final Moment moment;
  final List<MediaItem> media;
  final List<String> tags;

  /// Tags per media id (spec 016 tag filter).
  final Map<int, Set<String>> tagsByMedia;
}

/// Tag chip that toggles the media filter (spec 016). Tap toggles; long press
/// opens the tag's detail screen. Selected = ink fill, unselected = outlined.
class _TagFilterChip extends StatelessWidget {
  const _TagFilterChip({
    required this.tag,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final String tag;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(8);
    return Semantics(
      button: true,
      selected: selected,
      onLongPressHint: 'Open tag',
      child: Material(
        color: selected ? scheme.onSurface : scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: selected ? scheme.onSurface : scheme.outline),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              tag,
              style: TextStyle(
                fontSize: 14,
                color: selected ? scheme.surface : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Red filled "Delete" button for confirmation dialogs (spec 016).
class _DangerButton extends StatelessWidget {
  const _DangerButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: _danger,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 40),
      ),
      child: const Text('Delete'),
    );
  }
}

/// Entry to the moment's diary page (FR-11).
class _DiaryCard extends StatelessWidget {
  const _DiaryCard({required this.moment});

  final Moment moment;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final count = DiaryPageData.parse(moment.notes).elements.length;
    return Material(
      color: scheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DiaryPageScreen(momentId: moment.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Icon(Icons.auto_stories_outlined, color: scheme.onSurface),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Diary page',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      count == 0
                          ? 'Still empty. Paste photos and write the story.'
                          : elementCount(count),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
