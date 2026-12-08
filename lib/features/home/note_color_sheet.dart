import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/repository.dart';
import 'note_colors.dart';

/// "Note color" picker for a moment's sticky note (spec 014). Picking a
/// swatch, or "Reset to automatic", saves it and closes the sheet.
Future<void> showNoteColorSheet(BuildContext context, Moment moment) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => _NoteColorSheet(moment: moment),
  );
}

class _NoteColorSheet extends StatelessWidget {
  const _NoteColorSheet({required this.moment});

  final Moment moment;

  void _pick(BuildContext context, String? key) {
    MomentsRepository.instance.setNoteColor(moment.id, key);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget row(Iterable<NoteColor> colors) => Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final c in colors)
          _Swatch(
            label: c.label,
            color: c.resolve(dark: dark),
            selected: c.key == moment.noteColor,
            onTap: () => _pick(context, c.key),
          ),
      ],
    );
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 2),
            child: Text(
              'Note color',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Text(
              moment.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                row(noteColors.take(4)),
                const SizedBox(height: 12),
                row(noteColors.skip(4)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Center(
              child: TextButton(
                onPressed: () => _pick(context, null),
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onSurface,
                  minimumSize: const Size(0, 48),
                ),
                child: const Text('Reset to automatic'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Note-shaped corners: small, with a rounder bottom-right "curl".
const _swatchRadius = BorderRadius.only(
  topLeft: Radius.circular(3),
  topRight: Radius.circular(3),
  bottomRight: Radius.circular(12),
  bottomLeft: Radius.circular(3),
);

/// The swatch corners grown by the 2 px gap and 3 px outline.
const _outlineRadius = BorderRadius.only(
  topLeft: Radius.circular(8),
  topRight: Radius.circular(8),
  bottomRight: Radius.circular(17),
  bottomLeft: Radius.circular(8),
);

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Note color $label',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: _outlineRadius,
                  border: Border.all(
                    color: selected ? scheme.onSurface : Colors.transparent,
                    width: 3,
                  ),
                ),
                child: Container(
                  width: 60,
                  height: 52,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: _swatchRadius,
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x22000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}
