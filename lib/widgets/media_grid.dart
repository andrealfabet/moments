import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../features/media/media_viewer_screen.dart';
import '../features/media/missing_item_sheet.dart';
import '../theme.dart';
import 'media_thumb.dart';

/// 3-column sliver grid of media; tap opens the viewer at that item.
///
/// Missing items (deleted from the phone's gallery, spec 022) show a
/// "Missing" tile; a tap opens the missing item sheet, and the viewer pages
/// only through the items that are not missing.
///
/// Multi-select (spec 016): pass [selection] (ids of the selected items) to
/// put the grid in selection mode; then a tap calls [onToggle] instead of
/// opening the viewer, and every tile shows a check circle. [onLongPress]
/// is called on a long press in either mode (used to start selecting).
class MediaGrid extends StatelessWidget {
  const MediaGrid({
    super.key,
    required this.items,
    this.selection,
    this.onToggle,
    this.onLongPress,
  });

  final List<MediaItem> items;

  /// Selected media ids; `null` when not in selection mode.
  final Set<int>? selection;

  /// Called on tap while [selection] is not `null`.
  final ValueChanged<MediaItem>? onToggle;

  /// Called on long press of a tile.
  final ValueChanged<MediaItem>? onLongPress;

  @override
  Widget build(BuildContext context) {
    final selection = this.selection;
    return SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        final selected = selection?.contains(item.id) ?? false;
        final thumb = MediaThumb(
          path: item.path,
          type: item.type,
          storeId: item.storeId,
          radius: 4,
          missing: item.missing,
        );
        return Semantics(
          button: true,
          selected: selection == null ? null : selected,
          label: item.missing
              ? missingSemanticLabel
              : switch (item.type) {
                  MediaType.photo => 'Photo',
                  MediaType.video => 'Video',
                  MediaType.file => 'File',
                },
          child: GestureDetector(
            onTap: selection != null
                ? () => onToggle?.call(item)
                : item.missing
                ? () => showMissingItemSheet(context, item)
                : () => _openViewer(context, item),
            onLongPress: onLongPress == null
                ? null
                : () => onLongPress!.call(item),
            child: selection == null
                ? thumb
                : _SelectableTile(selected: selected, child: thumb),
          ),
        );
      },
    );
  }

  /// Opens the viewer at [item], paging through the items that are not
  /// missing (spec 022).
  void _openViewer(BuildContext context, MediaItem item) {
    final viewable = [
      for (final m in items)
        if (!m.missing) m,
    ];
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MediaViewerScreen(
          items: viewable,
          initialIndex: viewable.indexOf(item),
        ),
      ),
    );
  }
}

/// Tile decoration in selection mode (spec 016): a 24 px check circle at the
/// top-right and a 3 px accent inner outline when selected.
class _SelectableTile extends StatelessWidget {
  const _SelectableTile({required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (selected)
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AppColors.accent, width: 3),
              ),
            ),
          ),
        Positioned(
          top: 6,
          right: 6,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected
                  ? AppColors.accent
                  : Colors.black.withValues(alpha: 0.25),
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: selected
                ? const Icon(Icons.check, size: 14, color: Colors.white)
                : null,
          ),
        ),
      ],
    );
  }
}
