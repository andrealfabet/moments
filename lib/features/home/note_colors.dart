import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../theme.dart';

/// One sticky-note paper color (spec 014). In dark mode notes stay paper,
/// slightly dimmed, with ink text, like the diary page.
class NoteColor {
  const NoteColor(this.key, this.label, this.light, this.dark);

  /// Stored in `moments.note_color`.
  final String key;
  final String label;
  final Color light;
  final Color dark;

  Color resolve({required bool dark}) => dark ? this.dark : light;
}

/// The palette offered in the "Note color" sheet, in display order.
const noteColors = [
  NoteColor('yellow', 'Yellow', Color(0xFFFFF1B8), Color(0xFFEFE3A6)),
  NoteColor('pink', 'Pink', Color(0xFFFFE1E6), Color(0xFFEFD2D8)),
  NoteColor('blue', 'Blue', Color(0xFFDCE8FF), Color(0xFFCDDAF0)),
  NoteColor('green', 'Green', Color(0xFFDDF3E4), Color(0xFFCDE3D4)),
  NoteColor('lilac', 'Lilac', Color(0xFFE9E1FF), Color(0xFFDAD2F0)),
  NoteColor('peach', 'Peach', Color(0xFFFFE4CC), Color(0xFFF0D6BF)),
  NoteColor('mint', 'Mint', Color(0xFFD7F5EC), Color(0xFFC9E6DD)),
  NoteColor('paper', 'Paper', Color(0xFFF3F2EE), Color(0xFFE4E2DC)),
];

/// Automatic colors cycle yellow, pink, blue, green by list position.
const _automaticCount = 4;

/// Text and bullet color of a note in both themes.
const noteInk = AppColors.ink;
const _noteMutedLight = Color(0xFF6B6862);
const _noteMutedDark = Color(0xFF5E5A53);

/// Secondary text color on a note.
Color noteMuted({required bool dark}) =>
    dark ? _noteMutedDark : _noteMutedLight;

/// The palette entry for [key], or `null` when unknown / automatic.
NoteColor? noteColorByKey(String? key) {
  for (final c in noteColors) {
    if (c.key == key) return c;
  }
  return null;
}

/// The note color of [moment] at list position [index]: the chosen color,
/// otherwise the automatic cycle.
Color noteBackground(Moment moment, int index, {required bool dark}) {
  final color =
      noteColorByKey(moment.noteColor) ?? noteColors[index % _automaticCount];
  return color.resolve(dark: dark);
}

/// The Unsorted note (spec 021): plain grey paper with a dashed edge, so it
/// reads as a holding place rather than a moment.
const _unsortedPaperLight = Color(0xFFECEAE5);
const _unsortedPaperDark = Color(0xFF302E2B);
const _unsortedEdgeLight = Color(0xFFC9C5BD);
const _unsortedEdgeDark = Color(0xFF57534D);

Color unsortedPaper({required bool dark}) =>
    dark ? _unsortedPaperDark : _unsortedPaperLight;

Color unsortedEdge({required bool dark}) =>
    dark ? _unsortedEdgeDark : _unsortedEdgeLight;
