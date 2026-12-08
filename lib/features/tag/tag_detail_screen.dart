import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/media_grid.dart';
import '../moment/moment_detail_screen.dart';

/// Group by Tag: all media with one tag, grouped per source moment.
class TagDetailScreen extends StatefulWidget {
  const TagDetailScreen({super.key, required this.tag});

  final String tag;

  @override
  State<TagDetailScreen> createState() => _TagDetailScreenState();
}

class _TagDetailScreenState extends State<TagDetailScreen> {
  final _repo = MomentsRepository.instance;
  late Future<List<MomentGroup>> _data = _repo.mediaByTag(widget.tag);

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

  void _reload() => setState(() => _data = _repo.mediaByTag(widget.tag));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<List<MomentGroup>>(
        future: _data,
        builder: (context, snap) {
          final groups = snap.data ?? const [];
          final total = groups.fold<int>(0, (n, g) => n + g.items.length);
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.tag,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${itemCount(total)} · ${momentCount(groups.length)}',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
              for (final g in groups) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
                  sliver: SliverToBoxAdapter(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      title: Text(
                        g.moment.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      subtitle: Text(formatMomentDate(g.moment.dateKey)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              MomentDetailScreen(momentId: g.moment.id),
                        ),
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: MediaGrid(items: g.items),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 40)),
            ],
          );
        },
      ),
    );
  }
}
