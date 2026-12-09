import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/backup/backup_service.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/capture_button.dart';
import '../../widgets/dashed_border.dart';
import '../../widgets/media_thumb.dart';
import '../backup/backup_screens.dart';
import '../capture/capture_flow.dart';
import '../lock/lock_flow.dart';
import '../moment/delete_moment.dart';
import '../moment/new_moment_screen.dart';
import '../search/search_screen.dart';
import '../settings/settings_screen.dart';
import '../tag/tag_detail_screen.dart';
import 'note_color_sheet.dart';
import 'note_colors.dart';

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
    recoverLostCaptures().then((n) {
      if (n == 0) return;
      showAppMessage('${itemCount(n)} from the camera added to your draft');
    });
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
    reminder: await BackupService.instance.reminder(),
  );

  void _openSettings() =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()))
          .then((_) => _reload());

  Future<void> _snoozeReminder() async {
    await BackupService.instance.snoozeReminder();
    _reload();
  }

  void _backUp() => openBackup(context).then((_) => _reload());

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
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_view == _HomeView.moments)
                          IconButton(
                            tooltip: _layout == MomentLayout.grid
                                ? 'Show as list'
                                : 'Show as grid',
                            onPressed: _toggleLayout,
                            icon: Icon(
                              _layout == MomentLayout.grid
                                  ? Icons.view_agenda_outlined
                                  : Icons.grid_view,
                            ),
                          ),
                        IconButton(
                          tooltip: 'Settings',
                          onPressed: _openSettings,
                          icon: const Icon(Icons.settings_outlined),
                        ),
                      ],
                    ),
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
                if (data != null && data.reminder != null)
                  SliverToBoxAdapter(
                    child: _BackupBanner(
                      text: data.reminder!.text,
                      onLater: _snoozeReminder,
                      onBackUp: _backUp,
                    ),
                  ),
                if (data == null)
                  const SliverFillRemaining(child: SizedBox.shrink())
                else if (_view == _HomeView.moments)
                  _MomentList(
                    items: data.moments,
                    layout: _layout,
                    offerRestore: data.tags.isEmpty && data.draftCount == 0,
                  )
                else
                  _TagGrid(items: data.tags),
                const SliverToBoxAdapter(child: SizedBox(height: 140)),
              ],
            );
          },
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: CaptureButton(onPressed: _openCapture),
    );
  }
}

class _HomeData {
  const _HomeData({
    required this.moments,
    required this.tags,
    required this.draftCount,
    required this.reminder,
  });

  final List<MomentSummary> moments;
  final List<TagSummary> tags;
  final int draftCount;
  final BackupReminder? reminder;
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

/// Backup reminder (spec 020): Later snoozes it for a week.
class _BackupBanner extends StatelessWidget {
  const _BackupBanner({
    required this.text,
    required this.onLater,
    required this.onBackUp,
  });

  final String text;
  final VoidCallback onLater;
  final VoidCallback onBackUp;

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
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          child: Row(
            children: [
              Icon(
                Icons.inventory_2_outlined,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(text)),
              TextButton(onPressed: onLater, child: const Text('Later')),
              TextButton(onPressed: onBackUp, child: const Text('Back up')),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown on an empty Home after a (re)install: restore from a backup file.
class _RestoreCard extends StatelessWidget {
  const _RestoreCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Have a backup?',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Bring back your moments, tags and photos from a backup file.',
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => openRestore(context),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: scheme.onSurface,
                side: BorderSide(color: scheme.outline),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              icon: const Icon(Icons.download, size: 20),
              label: const Text('Restore from backup'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          action == null ? 40 : 32,
          48,
          action == null ? 40 : 32,
          160,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              if (action != null) ...[const SizedBox(height: 40), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Moments as a 2-column grid of cover thumbnails, or as a list of simple
/// sticky-note bullets without images (REQUIREMENTS FR-04). In the list,
/// notes can be swiped for Lock / Delete and long-pressed to pick their
/// color (spec 014).
class _MomentList extends StatefulWidget {
  const _MomentList({
    required this.items,
    required this.layout,
    this.offerRestore = false,
  });

  final List<MomentSummary> items;
  final MomentLayout layout;

  /// Nothing on the phone at all: offer "Restore from backup" (spec 020).
  final bool offerRestore;

  @override
  State<_MomentList> createState() => _MomentListState();
}

class _MomentListState extends State<_MomentList> {
  /// Id of the note whose swipe actions are open; one at a time (spec 014).
  final _openNote = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _openNote.dispose();
    super.dispose();
  }

  /// Confirms, then deletes the moment; its items move to Unsorted, or the
  /// Unsorted moment is deleted with its items (spec 021). Returns `true`
  /// when deleted.
  Future<bool> _delete(MomentSummary summary) =>
      confirmDeleteMoment(context, summary.moment, items: summary.mediaCount);

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) {
      return _EmptyState(
        text: 'No moments yet.\nTap the camera to capture your first one.',
        action: widget.offerRestore ? const _RestoreCard() : null,
      );
    }
    if (widget.layout == MomentLayout.list) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        sliver: SliverList.separated(
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) => _MomentNote(
            key: ValueKey(items[i].moment.id),
            summary: items[i],
            index: i,
            openNote: _openNote,
            onDelete: () => _delete(items[i]),
          ),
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

/// "`date` · 3 items", or "`date` · Locked" without the count (spec 014).
/// The Unsorted moment has no date (spec 021).
String _momentSubtitle(MomentSummary summary) {
  final m = summary.moment;
  if (m.isUnsorted) {
    return '${itemCount(summary.mediaCount)} · from deleted moments';
  }
  final detail = m.locked ? 'Locked' : itemCount(summary.mediaCount);
  return '${formatMomentDate(m.dateKey)} · $detail';
}

class _MomentTile extends StatelessWidget {
  const _MomentTile({required this.summary});

  final MomentSummary summary;

  @override
  Widget build(BuildContext context) {
    final m = summary.moment;
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurfaceVariant;
    if (m.isUnsorted) return _UnsortedTile(summary: summary);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => openMoment(context, m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SizedBox(
              width: double.infinity,
              // A locked moment hides its cover (spec 014).
              child: m.locked
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        border: Border.all(color: scheme.outline),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Icon(Icons.lock_outline, color: muted, size: 28),
                      ),
                    )
                  : MediaThumb(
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
            _momentSubtitle(summary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// The Unsorted moment in the grid (spec 021): a dashed grey card with a
/// mosaic of its latest 4 items instead of one cover.
class _UnsortedTile extends StatelessWidget {
  const _UnsortedTile({required this.summary});

  final MomentSummary summary;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final radius = BorderRadius.circular(12);
    final preview = summary.preview;
    Widget cell(int i) => i < preview.length
        ? MediaThumb(path: preview[i].path, type: preview[i].type, radius: 3)
        : const SizedBox.shrink();
    return InkWell(
      borderRadius: radius,
      onTap: () => openMoment(context, summary.moment),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: DashedBorder(
              color: unsortedEdge(dark: dark),
              radius: radius,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: unsortedPaper(dark: dark),
                  borderRadius: radius,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    children: [
                      for (final row in const [0, 2]) ...[
                        if (row > 0) const SizedBox(height: 6),
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: cell(row)),
                              const SizedBox(width: 6),
                              Expanded(child: cell(row + 1)),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(unsortedIcon, size: 18, color: muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  summary.moment.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          Text(
            itemCount(summary.mediaCount),
            maxLines: 1,
            style: TextStyle(color: muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Sticky-note corners: small, with a rounder bottom-right "curl".
const _noteRadius = BorderRadius.only(
  topLeft: Radius.circular(3),
  topRight: Radius.circular(3),
  bottomLeft: Radius.circular(3),
  bottomRight: Radius.circular(14),
);

const _lockGray = Color(0xFF4A4743);

/// A soft pastel paper note (colors in note_colors.dart). Swipe left or right
/// to reveal Lock / Delete; long-press to pick its color (spec 014).
class _MomentNote extends StatefulWidget {
  const _MomentNote({
    super.key,
    required this.summary,
    required this.index,
    required this.openNote,
    required this.onDelete,
  });

  final MomentSummary summary;
  final int index;

  /// Id of the open note in the list; opening this one closes the other.
  final ValueNotifier<int?> openNote;

  /// Confirms and deletes; resolves to `true` when deleted.
  final Future<bool> Function() onDelete;

  @override
  State<_MomentNote> createState() => _MomentNoteState();
}

class _MomentNoteState extends State<_MomentNote>
    with SingleTickerProviderStateMixin {
  static const _actionWidth = 75.0;
  static const _snapThreshold = 60.0;

  /// Unsorted shows Delete only: no Lock (spec 021).
  double get _openExtent =>
      widget.summary.moment.isUnsorted ? _actionWidth : 2 * _actionWidth;

  /// Horizontal offset of the note; negative = slid left.
  late final _offset = AnimationController.unbounded(vsync: this);

  int get _id => widget.summary.moment.id;
  bool get _isOpen => _offset.value != 0;

  @override
  void initState() {
    super.initState();
    widget.openNote.addListener(_onOpenNoteChanged);
  }

  @override
  void didUpdateWidget(_MomentNote old) {
    super.didUpdateWidget(old);
    if (old.openNote != widget.openNote) {
      old.openNote.removeListener(_onOpenNoteChanged);
      widget.openNote.addListener(_onOpenNoteChanged);
    }
  }

  @override
  void dispose() {
    widget.openNote.removeListener(_onOpenNoteChanged);
    _offset.dispose();
    super.dispose();
  }

  void _onOpenNoteChanged() {
    if (widget.openNote.value != _id) _snapTo(0);
  }

  void _snapTo(double target) {
    if (_offset.value == target) return;
    _offset.animateTo(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  void _close() {
    if (widget.openNote.value == _id) widget.openNote.value = null;
    _snapTo(0);
  }

  void _onDragStart(DragStartDetails _) {
    _offset.stop();
    widget.openNote.value = _id; // closes any other open note
  }

  void _onDragUpdate(DragUpdateDetails d) {
    _offset.value = (_offset.value + (d.primaryDelta ?? 0)).clamp(
      -_openExtent,
      _openExtent,
    );
  }

  void _onDragEnd(DragEndDetails _) {
    final dx = _offset.value;
    if (dx.abs() > _snapThreshold) {
      _snapTo(dx.sign * _openExtent);
    } else {
      _close();
    }
  }

  /// Tapping an open note only closes it.
  void _onTap() {
    if (_isOpen) {
      _close();
      return;
    }
    widget.openNote.value = null;
    openMoment(context, widget.summary.moment);
  }

  void _onLongPress() {
    if (_isOpen) {
      _close();
      return;
    }
    widget.openNote.value = null;
    // Unsorted keeps its grey paper (spec 021).
    if (widget.summary.moment.isUnsorted) return;
    showNoteColorSheet(context, widget.summary.moment);
  }

  Future<void> _toggleLock() async {
    final m = widget.summary.moment;
    if (m.locked) {
      await removeMomentLock(context, m);
    } else {
      await lockMoment(context, m);
    }
    if (mounted) _close();
  }

  Future<void> _delete() async {
    final deleted = await widget.onDelete();
    if (!deleted && mounted) _close();
  }

  /// The Unsorted note (spec 021): grey paper, dashed edge, inbox icon, no
  /// date and no shadow.
  Widget _unsortedNote(BuildContext context, bool dark) {
    final scheme = Theme.of(context).colorScheme;
    return DashedBorder(
      color: unsortedEdge(dark: dark),
      radius: _noteRadius,
      child: Material(
        color: unsortedPaper(dark: dark),
        borderRadius: _noteRadius,
        child: InkWell(
          onTap: _onTap,
          onLongPress: _onLongPress,
          borderRadius: _noteRadius,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: [
                Icon(unsortedIcon, size: 20, color: scheme.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.summary.moment.name,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: scheme.onSurface),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _momentSubtitle(widget.summary),
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.summary.moment;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = noteMuted(dark: dark);
    final note = m.isUnsorted
        ? _unsortedNote(context, dark)
        : Material(
            color: noteBackground(m, widget.index, dark: dark),
            elevation: 1,
            shadowColor: const Color(0x33000000),
            borderRadius: _noteRadius,
            child: InkWell(
              onTap: _onTap,
              onLongPress: _onLongPress,
              borderRadius: _noteRadius,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: noteInk,
                        shape: BoxShape.circle,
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
                                ?.copyWith(color: noteInk),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _momentSubtitle(widget.summary),
                            style: TextStyle(color: muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    if (m.locked) ...[
                      const SizedBox(width: 12),
                      const Icon(Icons.lock_outline, color: noteInk, size: 20),
                    ],
                  ],
                ),
              ),
            ),
          );
    final lock = m.isUnsorted
        ? null
        : _SwipeAction(
            color: _lockGray,
            icon: m.locked ? Icons.lock_open : Icons.lock_outline,
            label: m.locked ? 'Unlock' : 'Lock',
            onTap: _toggleLock,
          );
    final delete = _SwipeAction(
      color: deleteRed,
      icon: Icons.delete_outline,
      label: 'Delete',
      onTap: _delete,
    );
    return GestureDetector(
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      child: AnimatedBuilder(
        animation: _offset,
        child: note,
        builder: (context, note) {
          final dx = _offset.value;
          final slidLeft = dx < 0;
          return Stack(
            children: [
              // Actions on the uncovered side, clipped to the note shape.
              if (dx != 0)
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: _noteRadius,
                    child: Align(
                      alignment: slidLeft
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (slidLeft && lock != null) lock,
                          delete,
                          if (!slidLeft && lock != null) lock,
                        ],
                      ),
                    ),
                  ),
                ),
              Transform.translate(offset: Offset(dx, 0), child: note),
            ],
          );
        },
      ),
    );
  }
}

class _SwipeAction extends StatelessWidget {
  const _SwipeAction({
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _MomentNoteState._actionWidth,
      child: Material(
        color: color,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 22),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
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
