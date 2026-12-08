import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// Built-in sticker pack, drawn in code (no image assets → no app size cost).
/// Each sticker paints into a box of width 100 and height 100 × [aspect].
class BuiltinSticker {
  const BuiltinSticker(this.id, this.label, this.paint, {this.aspect = 1});

  final String id;
  final String label;
  final double aspect;
  final void Function(Canvas canvas) paint;
}

const _ink = AppColors.ink;
const _red = AppColors.accent;
const _yellow = Color(0xFFF2B300);
const _blue = Color(0xFF2F4BFF);
const _green = Color(0xFF2E7D5B);
const _pink = Color(0xFFF4A6B7);
const _white = Color(0xFFFFFFFF);

Paint _fill(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

Path _star(Offset c, double outer, double inner, int points) {
  final path = Path();
  for (var i = 0; i < points * 2; i++) {
    final r = i.isEven ? outer : inner;
    final a = -math.pi / 2 + i * math.pi / points;
    final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  return path..close();
}

Path _heart() => Path()
  ..moveTo(50, 86)
  ..cubicTo(18, 64, 8, 46, 12, 30)
  ..cubicTo(16, 14, 38, 10, 50, 28)
  ..cubicTo(62, 10, 84, 14, 88, 30)
  ..cubicTo(92, 46, 82, 64, 50, 86)
  ..close();

void _tape(Canvas canvas, Color color, {bool dots = false}) {
  // 100 x 28 strip with torn (zig-zag) ends, slightly translucent.
  final path = Path()..moveTo(4, 0);
  path.lineTo(96, 0);
  for (var i = 0; i < 4; i++) {
    path.lineTo(i.isEven ? 100 : 96, 3.5 + i * 7);
  }
  path.lineTo(96, 28);
  path.lineTo(4, 28);
  for (var i = 0; i < 4; i++) {
    path.lineTo(i.isEven ? 0 : 4, 24.5 - i * 7);
  }
  path.close();
  canvas.drawPath(path, _fill(color.withValues(alpha: 0.78)));
  if (dots) {
    final dot = _fill(_white.withValues(alpha: 0.85));
    for (var x = 12.0; x < 92; x += 10) {
      for (final y in [8.0, 20.0]) {
        canvas.drawCircle(Offset(x + (y > 10 ? 5 : 0), y), 2.2, dot);
      }
    }
  }
}

final builtinStickers = <BuiltinSticker>[
  BuiltinSticker('heart', 'Hati', (c) => c.drawPath(_heart(), _fill(_red))),
  BuiltinSticker(
    'star',
    'Bintang',
    (c) => c.drawPath(_star(const Offset(50, 52), 44, 19, 5), _fill(_yellow)),
  ),
  BuiltinSticker('sun', 'Matahari', (c) {
    final ray = _stroke(_yellow, 7);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(
        const Offset(50, 50) + d * 32,
        const Offset(50, 50) + d * 46,
        ray,
      );
    }
    c.drawCircle(const Offset(50, 50), 22, _fill(_yellow));
  }),
  BuiltinSticker('cloud', 'Awan', (c) {
    final path = Path()
      ..addOval(Rect.fromCircle(center: const Offset(34, 58), radius: 18))
      ..addOval(Rect.fromCircle(center: const Offset(54, 44), radius: 24))
      ..addOval(Rect.fromCircle(center: const Offset(74, 60), radius: 16))
      ..addRRect(RRect.fromLTRBR(18, 56, 90, 76, const Radius.circular(10)));
    c.drawPath(path, _fill(_white));
    c.drawPath(path, _stroke(_ink, 3));
  }, aspect: 0.86),
  BuiltinSticker(
    'sparkle',
    'Kilau',
    (c) => c.drawPath(_star(const Offset(50, 50), 46, 10, 4), _fill(_ink)),
  ),
  BuiltinSticker('flower', 'Bunga', (c) {
    for (var i = 0; i < 5; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / 5;
      c.drawCircle(
        Offset(50 + math.cos(a) * 24, 50 + math.sin(a) * 24),
        19,
        _fill(_pink),
      );
    }
    c.drawCircle(const Offset(50, 50), 13, _fill(_yellow));
  }),
  BuiltinSticker('smile', 'Senyum', (c) {
    c.drawCircle(const Offset(50, 50), 44, _fill(_yellow));
    c.drawCircle(const Offset(36, 42), 5, _fill(_ink));
    c.drawCircle(const Offset(64, 42), 5, _fill(_ink));
    c.drawArc(
      const Rect.fromLTWH(30, 40, 40, 30),
      0.2,
      math.pi - 0.4,
      false,
      _stroke(_ink, 5),
    );
  }),
  BuiltinSticker('check', 'Centang', (c) {
    c.drawCircle(const Offset(50, 50), 44, _fill(_green));
    c.drawPath(
      Path()
        ..moveTo(30, 52)
        ..lineTo(45, 66)
        ..lineTo(71, 36),
      _stroke(_white, 9),
    );
  }),
  BuiltinSticker('arrow', 'Panah', (c) {
    final p = _stroke(_ink, 5);
    c.drawPath(
      Path()
        ..moveTo(10, 70)
        ..quadraticBezierTo(40, 8, 86, 32),
      p,
    );
    c.drawPath(
      Path()
        ..moveTo(70, 20)
        ..lineTo(88, 33)
        ..lineTo(72, 47),
      p,
    );
  }, aspect: 0.8),
  BuiltinSticker('circle', 'Lingkari', (c) {
    c.drawPath(
      Path()
        ..moveTo(80, 18)
        ..cubicTo(40, 2, 4, 20, 6, 38)
        ..cubicTo(8, 58, 60, 62, 88, 44)
        ..cubicTo(100, 34, 92, 18, 66, 12),
      _stroke(_red, 4),
    );
  }, aspect: 0.62),
  BuiltinSticker('bubble', 'Balon kata', (c) {
    final path = Path()
      ..addRRect(RRect.fromLTRBR(6, 6, 94, 64, const Radius.circular(18)))
      ..moveTo(24, 62)
      ..lineTo(18, 84)
      ..lineTo(42, 63);
    c.drawPath(path, _fill(_white));
    c.drawPath(path, _stroke(_ink, 3));
  }, aspect: 0.9),
  BuiltinSticker(
    'tape-red',
    'Selotip merah',
    (c) => _tape(c, _red),
    aspect: 0.28,
  ),
  BuiltinSticker(
    'tape-blue',
    'Selotip biru',
    (c) => _tape(c, _blue),
    aspect: 0.28,
  ),
  BuiltinSticker(
    'tape-dots',
    'Selotip titik',
    (c) => _tape(c, _yellow, dots: true),
    aspect: 0.28,
  ),
];

final builtinStickerById = {for (final s in builtinStickers) s.id: s};

/// Paints a built-in sticker scaled to the widget size.
class BuiltinStickerPainter extends CustomPainter {
  const BuiltinStickerPainter(this.sticker);

  final BuiltinSticker sticker;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    sticker.paint(canvas);
  }

  @override
  bool shouldRepaint(BuiltinStickerPainter old) => old.sticker != sticker;
}
