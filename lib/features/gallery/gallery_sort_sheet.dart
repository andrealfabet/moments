import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../theme.dart';

/// The "Sort and group" sheet of the Gallery tab (spec 022). Every tap
/// applies at once through [onChanged]; the sheet stays open so both the
/// grouping and the order can be changed.
Future<void> showGallerySortSheet(
  BuildContext context, {
  required GalleryGroup group,
  required GalleryOrder order,
  required void Function(GalleryGroup group, GalleryOrder order) onChanged,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
  builder: (_) => _SortSheet(group: group, order: order, onChanged: onChanged),
);

class _SortSheet extends StatefulWidget {
  const _SortSheet({
    required this.group,
    required this.order,
    required this.onChanged,
  });

  final GalleryGroup group;
  final GalleryOrder order;
  final void Function(GalleryGroup group, GalleryOrder order) onChanged;

  @override
  State<_SortSheet> createState() => _SortSheetState();
}

class _SortSheetState extends State<_SortSheet> {
  late GalleryGroup _group = widget.group;
  late GalleryOrder _order = widget.order;

  void _set({GalleryGroup? group, GalleryOrder? order}) {
    setState(() {
      _group = group ?? _group;
      _order = order ?? _order;
    });
    widget.onChanged(_group, _order);
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 2),
      child: Text(
        text,
        style: TextStyle(
          color: muted,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: const Text(
                'Sort and group',
                style: TextStyle(
                  fontFamily: displayFont,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            label('Group by'),
            _Radio(
              title: 'Days',
              selected: _group == GalleryGroup.days,
              onTap: () => _set(group: GalleryGroup.days),
            ),
            _Radio(
              title: 'Months',
              selected: _group == GalleryGroup.months,
              onTap: () => _set(group: GalleryGroup.months),
            ),
            _Radio(
              title: 'Tags',
              subtitle: 'Each tag as an album, Untagged first',
              selected: _group == GalleryGroup.tags,
              onTap: () => _set(group: GalleryGroup.tags),
            ),
            _Radio(
              title: 'Albums',
              subtitle: 'Folders on the phone, e.g. Camera, WhatsApp',
              selected: _group == GalleryGroup.albums,
              onTap: () => _set(group: GalleryGroup.albums),
            ),
            label('Order'),
            _Radio(
              title: 'Newest first',
              selected: _order == GalleryOrder.newest,
              onTap: () => _set(order: GalleryOrder.newest),
            ),
            _Radio(
              title: 'Oldest first',
              selected: _order == GalleryOrder.oldest,
              onTap: () => _set(order: GalleryOrder.oldest),
            ),
          ],
        ),
      ),
    );
  }
}

/// A 52 px radio row: ring (with a dot when selected), title, optional
/// muted subtitle.
class _Radio extends StatelessWidget {
  const _Radio({
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.onSurface, width: 2),
                ),
                child: selected
                    ? Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: scheme.onSurface,
                          shape: BoxShape.circle,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 16)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
