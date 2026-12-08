import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/media_grid.dart';
import '../capture/capture_flow.dart';
import '../diary/diary_page_screen.dart';
import '../diary/page_model.dart';
import '../tag/tag_detail_screen.dart';
import 'edit_moment_screen.dart';

class MomentDetailScreen extends StatefulWidget {
  const MomentDetailScreen({super.key, required this.momentId});

  final int momentId;

  @override
  State<MomentDetailScreen> createState() => _MomentDetailScreenState();
}

class _MomentDetailScreenState extends State<MomentDetailScreen> {
  final _repo = MomentsRepository.instance;
  late Future<_Data?> _data = _load();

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
    );
  }

  Future<void> _delete(Moment moment) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete moment?'),
        content: Text(
          '"${moment.name}" and all its photos and videos will be deleted from the app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (mounted) Navigator.of(context).pop();
    await _repo.deleteMoment(moment.id);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data?>(
      future: _data,
      builder: (context, snap) {
        final data = snap.data;
        final scheme = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(
            actions: [
              if (data != null)
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (v) => v == 'edit'
                      ? Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                EditMomentScreen(moment: data.moment),
                          ),
                        )
                      : _delete(data.moment),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit moment')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete moment'),
                    ),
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
                            Text(
                              data.moment.name,
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${formatMomentDate(data.moment.dateKey)} · ${itemCount(data.media.length)}',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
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
                            if (data.tags.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final t in data.tags)
                                    ActionChip(
                                      label: Text(t),
                                      onPressed: () => Navigator.of(context)
                                          .push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  TagDetailScreen(tag: t),
                                            ),
                                          ),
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
                      sliver: MediaGrid(items: data.media),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _Data {
  const _Data({required this.moment, required this.media, required this.tags});

  final Moment moment;
  final List<MediaItem> media;
  final List<String> tags;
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
