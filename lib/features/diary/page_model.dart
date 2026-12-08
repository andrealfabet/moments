import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// Diary page document (FR-11). Stored as JSON in `moments.notes`.
///
/// Coordinates are in **page-width units**: x = 0..1 across the page,
/// y = 0..∞ down the page (the page grows downward). Sizes (width, font size)
/// use the same unit, so the layout is identical on every screen width.
/// List order = paint order (last = front).
class DiaryPageData {
  DiaryPageData(this.elements);

  factory DiaryPageData.empty() => DiaryPageData([]);

  final List<PageElement> elements;

  static const currentVersion = 1;

  factory DiaryPageData.parse(String? json) {
    if (json == null || json.isEmpty) return DiaryPageData.empty();
    try {
      final map = jsonDecode(json) as Map<String, Object?>;
      final list = (map['elements'] as List?) ?? const [];
      return DiaryPageData([
        for (final e in list) PageElement.fromJson(e as Map<String, Object?>),
      ]);
    } on FormatException {
      return DiaryPageData.empty();
    }
  }

  String toJson() => jsonEncode({
    'v': currentVersion,
    'elements': [for (final e in elements) e.toJson()],
  });

  /// Plain text of all text elements (for search, FR-06).
  String get plainText => elements
      .where((e) => e.type == ElementType.text)
      .map((e) => e.text)
      .join('\n');
}

enum ElementType { photo, text, sticker, drawing, voice }

/// One pen stroke of a drawing element. Points and width are relative to the
/// element width (x 0..1, y 0..aspect), so drawings scale with the element.
class DrawStroke {
  DrawStroke({required this.color, required this.width, required this.points});

  final String color;
  final double width;
  final List<Offset> points;

  Map<String, Object?> toJson() => {
    'c': color,
    'w': _round(width),
    'p': [
      for (final pt in points) ...[_round(pt.dx), _round(pt.dy)],
    ],
  };

  factory DrawStroke.fromJson(Map<String, Object?> j) {
    final raw = (j['p'] as List? ?? const []).cast<num>();
    return DrawStroke(
      color: j['c'] as String? ?? 'ink',
      width: (j['w'] as num?)?.toDouble() ?? 0.02,
      points: [
        for (var i = 0; i + 1 < raw.length; i += 2)
          Offset(raw[i].toDouble(), raw[i + 1].toDouble()),
      ],
    );
  }

  static double _round(double v) => (v * 10000).roundToDouble() / 10000;
}

enum PageFont {
  sans('Regular', null),
  display('Heading', displayFont);

  const PageFont(this.label, this.family);

  final String label;
  final String? family;
}

/// Legacy color names (pages saved before the 30-color palette).
const pageColors = <String, Color>{
  'ink': AppColors.ink,
  'grey': Color(0xFF6B6862),
  'red': AppColors.accent,
  'blue': Color(0xFF2F4BFF),
  'green': Color(0xFF2E7D5B),
  'white': Color(0xFFFFFFFF),
};

/// One swatch of the diary color palette.
class PaletteColor {
  const PaletteColor(this.name, this.hex);

  final String name;
  final String hex;

  Color get color => colorFromKey(hex);
}

/// 30 colors in 5 rows of 6 (spec 012): neutrals, reds/pinks,
/// oranges/yellows/browns, greens, blues/purples.
const colorPalette = <PaletteColor>[
  PaletteColor('Ink', '#141414'),
  PaletteColor('Charcoal', '#4A4743'),
  PaletteColor('Grey', '#6B6862'),
  PaletteColor('Stone', '#A8A39A'),
  PaletteColor('Sand', '#D9D5CC'),
  PaletteColor('White', '#FFFFFF'),
  PaletteColor('Rec red', '#FF4D2E'),
  PaletteColor('Red', '#E53935'),
  PaletteColor('Berry', '#C2185B'),
  PaletteColor('Rose', '#F06292'),
  PaletteColor('Blush', '#F4A6B7'),
  PaletteColor('Petal', '#FFD1DC'),
  PaletteColor('Orange', '#FB8C00'),
  PaletteColor('Amber', '#FFB300'),
  PaletteColor('Sun', '#FDD835'),
  PaletteColor('Butter', '#FFF1A8'),
  PaletteColor('Cocoa', '#8D6E63'),
  PaletteColor('Coffee', '#5D4037'),
  PaletteColor('Forest', '#2E7D5B'),
  PaletteColor('Green', '#43A047'),
  PaletteColor('Lime', '#7CB342'),
  PaletteColor('Mint', '#A5D6A7'),
  PaletteColor('Teal', '#00897B'),
  PaletteColor('Aqua', '#4DB6AC'),
  PaletteColor('Cobalt', '#2F4BFF'),
  PaletteColor('Blue', '#1E88E5'),
  PaletteColor('Sky', '#4FC3F7'),
  PaletteColor('Indigo', '#3949AB'),
  PaletteColor('Violet', '#7E57C2'),
  PaletteColor('Lilac', '#B39DDB'),
];

/// Recent colors shown before the user has picked any.
const defaultRecentColors = [
  '#FF4D2E',
  '#141414',
  '#1E88E5',
  '#FDD835',
  '#43A047',
  '#F06292',
];

/// Resolves a stored color: `#RRGGBB` hex, or a legacy name ("ink", "red"…).
Color colorFromKey(String key) {
  if (key.startsWith('#') && key.length == 7) {
    final v = int.tryParse(key.substring(1), radix: 16);
    if (v != null) return Color(0xFF000000 | v);
  }
  return pageColors[key] ?? AppColors.ink;
}

/// Puts [hex] first in the recent list (no duplicates, at most [max]).
List<String> pushRecentColor(List<String> recent, String hex, {int max = 6}) =>
    [
      hex,
      ...recent.where((c) => c.toUpperCase() != hex.toUpperCase()),
    ].take(max).toList();

/// Height / width of the voice note widget.
const voiceAspect = 0.2;

/// Font size presets (page-width units). On a 360 px page: 14, 18, 27, 40 px.
const fontSizePresets = <double>[0.04, 0.05, 0.075, 0.11];

class PageElement {
  PageElement({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    required this.w,
    this.rotation = 0,
    this.mediaId,
    this.aspect = 1,
    this.frame = true,
    this.text = '',
    this.fontSize = 0.05,
    this.color = 'ink',
    this.bold = false,
    this.align = TextAlign.left,
    this.font = PageFont.sans,
    this.placeholder = false,
    this.flipX = false,
    this.sticker,
    this.voiceId,
    List<DrawStroke>? strokes,
  }) : strokes = strokes ?? [];

  final String id;
  final ElementType type;
  double x;
  double y;
  double w;
  double rotation;

  // photo
  int? mediaId;
  double aspect; // height / width of the image
  bool frame; // white "pasted photo" border

  // text
  String text;
  double fontSize;
  String color;
  bool bold;
  TextAlign align;
  PageFont font;

  /// Template hint text (shown faded; replaced when the user writes).
  bool placeholder;

  /// Mirrored horizontally (stickers and drawings, spec 012).
  bool flipX;

  // sticker: `b:<builtin id>` or `c:<custom sticker id>`; uses [aspect]
  String? sticker;

  // voice: id in `voice_notes`; uses [aspect] (pill shape)
  int? voiceId;

  // drawing: strokes relative to element width; uses [aspect]
  List<DrawStroke> strokes;

  static String newId() =>
      '${DateTime.now().microsecondsSinceEpoch}${math.Random().nextInt(999)}';

  PageElement copyWith({String? id, double? x, double? y}) =>
      PageElement.fromJson({
        ...toJson(),
        'id': id ?? this.id,
        'x': x ?? this.x,
        'y': y ?? this.y,
      });

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type.name,
    'x': x,
    'y': y,
    'w': w,
    'rot': rotation,
    if (flipX) 'fx': true,
    if (type == ElementType.photo) ...{
      'mediaId': mediaId,
      'aspect': aspect,
      'frame': frame,
    },
    if (type == ElementType.sticker) ...{'sticker': sticker, 'aspect': aspect},
    if (type == ElementType.voice) ...{'voiceId': voiceId, 'aspect': aspect},
    if (type == ElementType.drawing) ...{
      'aspect': aspect,
      'strokes': [for (final s in strokes) s.toJson()],
    },
    if (type == ElementType.text) ...{
      'text': text,
      'size': fontSize,
      'color': color,
      'bold': bold,
      'align': align.name,
      'font': font.name,
      if (placeholder) 'ph': true,
    },
  };

  factory PageElement.fromJson(Map<String, Object?> j) {
    double d(String k, double fallback) =>
        (j[k] as num?)?.toDouble() ?? fallback;
    return PageElement(
      id: j['id'] as String? ?? newId(),
      type: ElementType.values.asNameMap()[j['type']] ?? ElementType.text,
      x: d('x', 0.5),
      y: d('y', 0.3),
      w: d('w', 0.6),
      rotation: d('rot', 0),
      flipX: j['fx'] as bool? ?? false,
      mediaId: j['mediaId'] as int?,
      aspect: d('aspect', 1),
      frame: j['frame'] as bool? ?? true,
      text: j['text'] as String? ?? '',
      fontSize: d('size', 0.05),
      color: j['color'] as String? ?? 'ink',
      bold: j['bold'] as bool? ?? false,
      align: TextAlign.values.asNameMap()[j['align']] ?? TextAlign.left,
      font: PageFont.values.asNameMap()[j['font']] ?? PageFont.sans,
      placeholder: j['ph'] as bool? ?? false,
      sticker: j['sticker'] as String?,
      voiceId: j['voiceId'] as int?,
      strokes: [
        for (final s in (j['strokes'] as List? ?? const []))
          DrawStroke.fromJson(s as Map<String, Object?>),
      ],
    );
  }
}

/// Text style of a text element for a page of [pageWidth] px.
TextStyle elementTextStyle(PageElement e, double pageWidth) => TextStyle(
  fontFamily: e.font.family,
  fontSize: e.fontSize * pageWidth,
  height: 1.3,
  fontWeight: e.bold ? FontWeight.w700 : FontWeight.w400,
  color: colorFromKey(e.color),
  letterSpacing: e.font == PageFont.display ? -0.2 : 0,
);

/// Border width of a framed photo (px).
double photoFrameWidth(PageElement e, double pageWidth) =>
    e.frame ? math.max(3, e.w * pageWidth * 0.035) : 0;

/// Bottom of the content in page-width units (0 for an empty page).
double contentBottom(List<PageElement> elements) {
  var bottom = 0.0;
  for (final e in elements) {
    final s = elementSize(e, 1000);
    final radius = math.sqrt(s.width * s.width + s.height * s.height) / 2;
    bottom = math.max(bottom, e.y + radius / 1000);
  }
  return bottom;
}

/// Unrotated size of an element in px. Text is measured with the same style
/// and width used for painting, ignoring the system text scale so the page
/// looks the same everywhere.
Size elementSize(PageElement e, double pageWidth) {
  final width = e.w * pageWidth;
  switch (e.type) {
    case ElementType.photo:
      final b = photoFrameWidth(e, pageWidth);
      return Size(width, (width - 2 * b) * e.aspect + 2 * b);
    case ElementType.sticker:
    case ElementType.drawing:
    case ElementType.voice:
      return Size(width, width * e.aspect);
    case ElementType.text:
      final tp = TextPainter(
        text: TextSpan(
          text: e.text.isEmpty ? ' ' : e.text,
          style: elementTextStyle(e, pageWidth),
        ),
        textAlign: e.align,
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout(maxWidth: width);
      final h = tp.height;
      tp.dispose();
      return Size(width, h);
  }
}

/// Page height (px): lowest element bound + room to keep writing, never
/// shorter than [minHeight].
double pageHeight(
  List<PageElement> elements,
  double pageWidth,
  double minHeight,
) {
  var bottom = 0.0;
  for (final e in elements) {
    final s = elementSize(e, pageWidth);
    final radius = math.sqrt(s.width * s.width + s.height * s.height) / 2;
    bottom = math.max(bottom, e.y * pageWidth + radius);
  }
  return math.max(minHeight, bottom + pageWidth * 0.5);
}
