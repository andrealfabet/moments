import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/media_thumb.dart';
import '../capture/capture_flow.dart';
import '../moment/moment_detail_screen.dart';
import '../moment/new_moment_screen.dart';
import '../search/search_screen.dart';
import '../tag/tag_detail_screen.dart';

enum _HomeView { moments, tags }

/// How the Moments tab shows moments; persisted in `settings`.
enum MomentLayout { grid, list }

const _layoutKey = 'home.moment_layout';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repo = MomentsRepository.instance;
  _HomeView _view = _HomeView.moments;
  MomentLayout _layout = MomentLayout.grid;

  late Future<_HomeData> _data;

  @override
  void initState() {
    super.initState();
    _data = _load();
    _repo.revision.addListener(_reload);
    _repo.setting(_layoutKey).then((v) {
      if (!mounted || v == null) return;
      setState(() => _layout = MomentLayout.values.asNameMap()[v] ?? _layout);
    });
  }

  void _toggleLayout() {
    final next = _layout == MomentLayout.grid
        ? MomentLayout.list
        : MomentLayout.grid;
    setState(() => _layout = next);
    _repo.setSetting(_layoutKey, next.name);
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
        title: const Text('Discard draft?'),
        content: Text('${itemCount(count)} not saved yet will be deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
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
                        IconButton(
                          tooltip: 'Search',
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SearchScreen(),
                            ),
                          ),
                          icon: const Icon(Icons.search),
                        ),
                        TextButton.icon(
                          onPressed: _openNewMoment,
                          icon: const Icon(Icons.add, size: 20),
                          label: const Text('New moment'),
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
                    trailing: _view == _HomeView.moments
                        ? IconButton(
                            tooltip: _layout == MomentLayout.grid
                                ? 'Show as list'
                                : 'Show as grid',
                            onPressed: _toggleLayout,
                            icon: Icon(
                              _layout == MomentLayout.grid
                                  ? Icons.view_agenda_outlined
                                  : Icons.grid_view,
                            ),
                          )
                        : null,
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
                  _MomentList(items: data.moments, layout: _layout)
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
  const _ViewSwitcher({
    required this.value,
    required this.onChanged,
    this.trailing,
  });

  final _HomeView value;
  final ValueChanged<_HomeView> onChanged;
  final Widget? trailing;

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
      padding: const EdgeInsets.only(left: 16, right: 8),
      child: Row(
        children: [
          tab(_HomeView.moments, 'Moments'),
          const SizedBox(width: 20),
          tab(_HomeView.tags, 'Tags'),
          const Spacer(),
          ?trailing,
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
              Expanded(child: Text('${itemCount(count)} not saved yet')),
              TextButton(onPressed: onDiscard, child: const Text('Discard')),
              TextButton(onPressed: onResume, child: const Text('Resume')),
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

/// Moments as a 2-column grid of cover thumbnails, or as a list of simple
/// sticky-note bullets without images (REQUIREMENTS FR-04).
class _MomentList extends StatelessWidget {
  const _MomentList({required this.items, required this.layout});

  final List<MomentSummary> items;
  final MomentLayout layout;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _EmptyState(
        text:
            'No moments yet.\nTap the record button to capture your first one.',
      );
    }
    if (layout == MomentLayout.list) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        sliver: SliverList.separated(
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) => _MomentNote(summary: items[i], index: i),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 20,
          crossAxisSpacing: 16,
          childAspectRatio: 0.74,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) => _MomentTile(summary: items[i]),
      ),
    );
  }
}

void _openMoment(BuildContext context, int id) => Navigator.of(context).push(
  MaterialPageRoute<void>(builder: (_) => MomentDetailScreen(momentId: id)),
);

class _MomentTile extends StatelessWidget {
  const _MomentTile({required this.summary});

  final MomentSummary summary;

  @override
  Widget build(BuildContext context) {
    final m = summary.moment;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openMoment(context, m.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SizedBox(
              width: double.infinity,
              child: MediaThumb(
                path: summary.coverPath,
                type: summary.coverType,
                radius: 12,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            m.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            '${formatMomentDate(m.dateKey)} · ${itemCount(summary.mediaCount)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Soft pastel paper notes, cycling through a small palette. In dark mode
/// they stay paper (slightly dimmed) with ink text, like the diary page.
const _noteColorsLight = [
  Color(0xFFFFF1B8), // yellow
  Color(0xFFFFE1E6), // pink
  Color(0xFFDCE8FF), // blue
  Color(0xFFDDF3E4), // green
];
const _noteColorsDark = [
  Color(0xFFEFE3A6),
  Color(0xFFEFD2D8),
  Color(0xFFCDDAF0),
  Color(0xFFCDE3D4),
];
const _noteInk = AppColors.ink;
const _noteMutedLight = Color(0xFF6B6862);
const _noteMutedDark = Color(0xFF5E5A53);

class _MomentNote extends StatelessWidget {
  const _MomentNote({required this.summary, required this.index});

  final MomentSummary summary;
  final int index;

  @override
  Widget build(BuildContext context) {
    final m = summary.moment;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = dark ? _noteColorsDark : _noteColorsLight;
    const ink = _noteInk;
    final muted = dark ? _noteMutedDark : _noteMutedLight;
    return Material(
      color: colors[index % colors.length],
      elevation: 1,
      shadowColor: const Color(0x33000000),
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(3),
        topRight: Radius.circular(3),
        bottomLeft: Radius.circular(3),
        bottomRight: Radius.circular(14),
      ),
      child: InkWell(
        onTap: () => _openMoment(context, m.id),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(3),
          topRight: Radius.circular(3),
          bottomLeft: Radius.circular(3),
          bottomRight: Radius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: ink,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.name,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatMomentDate(m.dateKey)} · ${itemCount(summary.mediaCount)}',
                      style: TextStyle(color: muted, fontSize: 13),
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
}

class _TagGrid extends StatelessWidget {
  const _TagGrid({required this.items});

  final List<TagSummary> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _EmptyState(text: 'No tags yet.');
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
                  itemCount(tag.mediaCount),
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
      label: 'Capture moment',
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
