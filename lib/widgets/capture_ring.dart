import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The capture button (spec 014, option C): a ring with a transparent center
/// and three equal segments, rec red, ink and sand, drawn in code.
class CaptureRing extends StatelessWidget {
  const CaptureRing({super.key, required this.onPressed});

  final VoidCallback onPressed;

  static const size = 72.0;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      label: 'Capture moment',
      child: Material(
        type: MaterialType.transparency,
        child: InkResponse(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          radius: size / 2,
          child: SizedBox.square(
            dimension: size,
            child: CustomPaint(painter: _RingPainter(outlined: dark)),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.outlined});

  /// Dark theme: a thin outline so the ink segment stays visible.
  final bool outlined;

  static const _segments = [
    AppColors.accent, // rec red
    AppColors.ink,
    Color(0xFFD9D5CC), // sand
  ];
  // Design: CSS conic-gradient "from 200deg" (0° = 12 o'clock) = 110° here
  // (0° = 3 o'clock), so the segments match the approved option C.
  static const _startDegrees = 110.0;
  static const _outline = Color(0xFF3A3835);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.2;
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final rect = Rect.fromCircle(center: center, radius: outer - stroke / 2);
    final sweep = 2 * math.pi / _segments.length;
    var start = _startDegrees * math.pi / 180;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    for (final color in _segments) {
      canvas.drawArc(rect, start, sweep, false, paint..color = color);
      start += sweep;
    }
    if (outlined) {
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _outline;
      canvas
        ..drawCircle(center, outer - 0.5, line)
        ..drawCircle(center, outer - stroke + 0.5, line);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.outlined != outlined;
}
