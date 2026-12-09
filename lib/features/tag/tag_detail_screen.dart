import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/media_grid.dart';
import '../lock/lock_flow.dart';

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
          // The Gallery group (moment == null) is not a moment (spec 022).
          final moments = groups.where((g) => g.moment != null).length;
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
                        '${itemCount(total)} · ${momentCount(moments)}',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
              for (final g in groups) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
                  sliver: SliverToBoxAdapter(child: _GroupHeader(g)),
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

/// Header of one moment group; opens the moment via [openMoment]
/// (spec 015). The last group without a moment is "Gallery": items with the
/// tag in no visible moment; it has nothing to open (spec 022).
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.group);

  final MomentGroup group;

  @override
  Widget build(BuildContext context) {
    final moment = group.moment;
    final title = Theme.of(context).textTheme.titleMedium;
    if (moment == null) {
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        leading: const Icon(Icons.photo_library_outlined),
        minLeadingWidth: 20,
        title: Text('Gallery', style: title),
        subtitle: Text('Not in a moment · ${itemCount(group.items.length)}'),
      );
    }
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      title: Text(moment.name, style: title),
      subtitle: Text(formatMomentDate(moment.dateKey)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => openMoment(context, moment),
    );
  }
}
