import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Logo "Buku 1": diary cover with "m" and a red ribbon.
/// Drawn in a 100x100 design space (same paths as the Android icon).
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final ground = Theme.of(context).scaffoldBackgroundColor;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BookPainter(ink: ink, ground: ground),
      ),
    );
  }
}

class _BookPainter extends CustomPainter {
  _BookPainter({required this.ink, required this.ground});

  final Color ink;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    // Mark bounds in design space: x 22..84, y 11..89 -> fit into the box.
    const minX = 22.0, minY = 11.0, w = 62.0, h = 78.0;
    final scale = size.height / h;
    canvas.translate(
      (size.width - w * scale) / 2 - minX * scale,
      -minY * scale,
    );
    canvas.scale(scale);

    final pages = RRect.fromRectAndRadius(
      const Rect.fromLTWH(56, 18, 26, 54),
      const Radius.circular(6),
    );
    canvas.drawRRect(pages, Paint()..color = ground);
    canvas.drawRRect(
      pages,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );

    final ribbon = Path()
      ..moveTo(60, 71)
      ..lineTo(66, 71)
      ..lineTo(66, 87)
      ..lineTo(63, 83.5)
      ..lineTo(60, 87)
      ..close();
    canvas.drawPath(ribbon, Paint()..color = AppColors.accent);

    final cover = RRect.fromRectAndCorners(
      const Rect.fromLTWH(24, 13, 50, 64),
      topLeft: const Radius.circular(3),
      bottomLeft: const Radius.circular(3),
      topRight: const Radius.circular(8),
      bottomRight: const Radius.circular(8),
    );
    canvas.drawRRect(cover, Paint()..color = ink);

    final m = Path()
      ..moveTo(41, 55)
      ..lineTo(41, 43)
      ..arcToPoint(const Offset(53, 43), radius: const Radius.circular(6))
      ..lineTo(53, 55)
      ..moveTo(53, 43)
      ..arcToPoint(const Offset(65, 43), radius: const Radius.circular(6))
      ..lineTo(65, 55);
    canvas.drawPath(
      m,
      Paint()
        ..color = ground
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BookPainter old) =>
      old.ink != ink || old.ground != ground;
}

/// Mark + "moments" wordmark.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const BrandMark(size: 26),
        const SizedBox(width: 10),
        Text(
          'moments',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontSize: 24, height: 1),
        ),
      ],
    );
  }
}
