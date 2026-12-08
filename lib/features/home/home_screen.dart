import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/media_thumb.dart';
import '../capture/capture_flow.dart';
import '../moment/moment_detail_screen.dart';
import '../moment/new_moment_screen.dart';
import '../tag/tag_detail_screen.dart';

enum _HomeView { moments, tags }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repo = MomentsRepository.instance;
  _HomeView _view = _HomeView.moments;

  late Future<_HomeData> _data;

  @override
  void initState() {
    super.initState();
    _data = _load();
    _repo.revision.addListener(_reload);
  }

  @override
  void dispose() {
    _repo.revision.removeListener(_reload);
    super.dispose();
  }

  void _reload() => setState(() => _data = _load());

  Future<_HomeData> _load() async => _HomeData(
    moments: await _repo.momentSummaries(),
    tags: await _repo.tagSummaries(),
    draftCount: (await _repo.draftItems()).length,
  );

  void _openCapture() => openCapture(context);

  void _openNewMoment() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const NewMomentScreen()));

  Future<void> _confirmDiscardDraft(int count) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Buang draft?'),
        content: Text('$count item yang belum disimpan akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Buang'),
          ),
        ],
      ),
    );
    if (ok == true) await _repo.discardDraft();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<_HomeData>(
          future: _data,
          builder: (context, snap) {
            final data = snap.data;
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        const BrandLockup(),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _openNewMoment,
                          icon: const Icon(Icons.add, size: 20),
                          label: const Text('Buat momen'),
                          style: TextButton.styleFrom(
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onSurface,
                            minimumSize: const Size(0, 48),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: _ViewSwitcher(
                    value: _view,
                    onChanged: (v) => setState(() => _view = v),
                  ),
                ),
                if (data != null && data.draftCount > 0)
                  SliverToBoxAdapter(
                    child: _DraftBanner(
                      count: data.draftCount,
                      onResume: _openCapture,
                      onDiscard: () => _confirmDiscardDraft(data.draftCount),
                    ),
                  ),
                if (data == null)
                  const SliverFillRemaining(child: SizedBox.shrink())
                else if (_view == _HomeView.moments)
                  _MomentList(items: data.moments)
                else
                  _TagGrid(items: data.tags),
                const SliverToBoxAdapter(child: SizedBox(height: 140)),
              ],
            );
          },
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _CaptureButton(onPressed: _openCapture),
    );
  }
}

class _HomeData {
  const _HomeData({
    required this.moments,
    required this.tags,
    required this.draftCount,
  });

  final List<MomentSummary> moments;
  final List<TagSummary> tags;
  final int draftCount;
}

class _ViewSwitcher extends StatelessWidget {
  const _ViewSwitcher({required this.value, required this.onChanged});

  final _HomeView value;
  final ValueChanged<_HomeView> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(_HomeView v, String label) {
      final selected = v == value;
      final scheme = Theme.of(context).colorScheme;
      return Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onChanged(v),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: selected
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 2,
                  width: selected ? 24 : 0,
                  color: scheme.onSurface,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          tab(_HomeView.moments, 'Momen'),
          const SizedBox(width: 20),
          tab(_HomeView.tags, 'Tag'),
        ],
      ),
    );
  }
}

class _DraftBanner extends StatelessWidget {
  const _DraftBanner({
    required this.count,
    required this.onResume,
    required this.onDiscard,
  });

  final int count;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          border: Border.all(color: scheme.outline),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text('$count item belum disimpan')),
              TextButton(onPressed: onDiscard, child: const Text('Buang')),
              TextButton(onPressed: onResume, child: const Text('Lanjutkan')),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 48, 40, 160),
        child: Center(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
      ),
    );
  }
}

class _MomentList extends StatelessWidget {
  const _MomentList({required this.items});

  final List<MomentSummary> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _EmptyState(
        text: 'Belum ada momen.\nTekan tombol rekam untuk mengabadikan yang pertama.',
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      sliver: SliverList.separated(
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 28),
        itemBuilder: (context, i) => _MomentCard(summary: items[i]),
      ),
    );
  }
}

class _MomentCard extends StatelessWidget {
  const _MomentCard({required this.summary});

  final MomentSummary summary;

  @override
  Widget build(BuildContext context) {
    final m = summary.moment;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MomentDetailScreen(momentId: m.id),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: MediaThumb(
              path: summary.coverPath,
              type: summary.coverType,
              radius: 14,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            m.name,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontSize: 20),
          ),
          const SizedBox(height: 2),
          Text(
            '${formatMomentDate(m.dateKey)} · ${summary.mediaCount} item',
            style: TextStyle(color: muted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _TagGrid extends StatelessWidget {
  const _TagGrid({required this.items});

  final List<TagSummary> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _EmptyState(text: 'Belum ada tag.');
    }
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 20,
          crossAxisSpacing: 16,
          childAspectRatio: 0.78,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final tag = items[i];
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TagDetailScreen(tag: tag.name),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SizedBox(
                    width: double.infinity,
                    child: MediaThumb(
                      path: tag.coverPath,
                      type: tag.coverType,
                      radius: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tag.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '${tag.mediaCount} item',
                  style: TextStyle(color: muted, fontSize: 13),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CaptureButton extends StatelessWidget {
  const _CaptureButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Rekam momen',
      child: Material(
        color: scheme.onSurface,
        shape: const CircleBorder(),
        elevation: 2,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 72,
            child: Center(
              child: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
