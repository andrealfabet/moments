import 'package:material_ui/material_ui.dart';

import 'page_model.dart';

/// Ready-made page layouts (FR-11.8). A template only produces starting
/// elements: photo slots (photo without media) and placeholder texts.
/// Everything stays freely editable afterwards.
class PageTemplate {
  const PageTemplate(this.id, this.name, this._build);

  final String id;
  final String name;
  final List<PageElement> Function() _build;

  /// Fresh elements with new ids; y starts at the top of the page (0).
  List<PageElement> build() => _build();
}

PageElement _slot(
  double x,
  double y,
  double w,
  double aspect, {
  double rot = 0,
  bool frame = true,
}) => PageElement(
  id: PageElement.newId(),
  type: ElementType.photo,
  x: x,
  y: y,
  w: w,
  aspect: aspect,
  rotation: rot,
  frame: frame,
);

PageElement _text(
  double y,
  String hint, {
  double x = 0.5,
  double w = 0.84,
  double size = 0.045,
  bool title = false,
  TextAlign align = TextAlign.left,
  double rot = 0,
}) => PageElement(
  id: PageElement.newId(),
  type: ElementType.text,
  x: x,
  y: y,
  w: w,
  rotation: rot,
  text: hint,
  placeholder: true,
  fontSize: size,
  bold: title,
  font: title ? PageFont.display : PageFont.sans,
  align: align,
);

PageElement _tape(double x, double y, double w, String id, {double rot = 0}) =>
    PageElement(
      id: PageElement.newId(),
      type: ElementType.sticker,
      x: x,
      y: y,
      w: w,
      aspect: 0.28,
      rotation: rot,
      sticker: 'b:$id',
    );

final pageTemplates = <PageTemplate>[
  PageTemplate(
    'one-photo',
    'Satu foto + cerita',
    () => [
      _slot(0.5, 0.40, 0.84, 0.75),
      _text(0.86, 'Judul momen', size: 0.075, title: true),
      _text(1.02, 'Ceritakan apa yang terjadi hari ini…'),
    ],
  ),
  PageTemplate(
    'collage',
    'Kolase 3 foto',
    () => [
      _slot(0.5, 0.33, 0.84, 0.62),
      _slot(0.29, 0.86, 0.42, 1, rot: -0.03),
      _slot(0.71, 0.88, 0.42, 1, rot: 0.03),
      _text(1.24, 'Tulis catatan singkat…'),
    ],
  ),
  PageTemplate(
    'polaroid',
    'Polaroid',
    () => [
      _slot(0.5, 0.50, 0.72, 1, rot: -0.04),
      _tape(0.5, 0.12, 0.34, 'tape-red', rot: 0.06),
      _text(
        0.98,
        'Keterangan foto',
        size: 0.055,
        align: TextAlign.center,
        w: 0.72,
        rot: -0.04,
      ),
    ],
  ),
  PageTemplate(
    'side-by-side',
    'Dua foto berdampingan',
    () => [
      _slot(0.27, 0.32, 0.44, 1.25),
      _slot(0.73, 0.32, 0.44, 1.25),
      _text(0.74, 'Apa bedanya, apa samanya?'),
    ],
  ),
  PageTemplate(
    'checklist',
    'Foto + checklist',
    () => [
      _slot(0.5, 0.33, 0.84, 0.62),
      _text(0.76, 'Hal yang dilakukan', size: 0.06, title: true),
      _text(0.97, '○ …\n○ …\n○ …', size: 0.05),
    ],
  ),
  PageTemplate(
    'text-only',
    'Teks saja',
    () => [
      _text(0.12, 'Judul', size: 0.11, title: true),
      _text(0.40, 'Mulai menulis di sini…\n\n\n'),
    ],
  ),
];
