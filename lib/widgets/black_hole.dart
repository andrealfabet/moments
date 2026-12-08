import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';

// Black-hole delete animation (spec 017). Public API.

/// Wraps the whole app (see app.dart) so the current screen can be captured.
final screenBoundaryKey = GlobalKey();

/// Plays the black-hole animation over the current screen (spec 017):
/// 1. captures the screen and covers it with the snapshot,
/// 2. runs [whileCovered] (e.g. delete data, pop a route) under the cover,
/// 3. sucks the snapshot into a black hole at the top-right corner,
///    revealing the updated screen.
/// Without animation support (or with "remove animations" enabled) it just
/// runs [whileCovered].
///
/// The effect uses `shaders/black_hole.frag`; if that program cannot be
/// loaded, a plain canvas animation (shrink + twist into the corner, fade, dark
/// radial hole) is used instead.
Future<void> playBlackHole(
  BuildContext context, {
  required Future<void> Function() whileCovered,
}) async {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final boundary = screenBoundaryKey.currentContext?.findRenderObject();
  if (MediaQuery.disableAnimationsOf(context) ||
      overlay == null ||
      boundary is! RenderRepaintBoundary ||
      !boundary.attached) {
    await whileCovered();
    return;
  }
  final pixelRatio = MediaQuery.devicePixelRatioOf(context);

  // Callers usually come straight from a confirmation dialog: let its closing
  // animation finish so the dialog is not captured and pulled into the hole.
  await Future<void>.delayed(const Duration(milliseconds: 220));
  await WidgetsBinding.instance.endOfFrame;

  // Start loading the shader early; it is only needed after [whileCovered].
  final programFuture = _loadProgram();

  final image = await _capture(boundary, pixelRatio);
  if (image == null) {
    await whileCovered();
    return;
  }

  final run = _BlackHoleRun(image);
  final entry = OverlayEntry(builder: (_) => _BlackHoleOverlay(run: run));
  overlay.insert(entry);
  try {
    await whileCovered();
    final program = await programFuture;
    ui.FragmentShader? shader;
    try {
      shader = program?.fragmentShader();
    } catch (e) {
      debugPrint('black hole: shader unavailable ($e), using fallback');
    }
    run.start(shader);
    await run.finished.timeout(
      _duration + const Duration(milliseconds: 1500),
      onTimeout: () {},
    );
  } finally {
    entry.remove();
    // Release GPU resources once the overlay is gone from the screen.
    final shader = run.shader;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        entry.dispose();
        shader?.dispose();
        image.dispose();
      })
      ..ensureVisualUpdate();
  }
}

const _duration = Duration(milliseconds: 450);
const _shaderAsset = 'shaders/black_hole.frag';

Future<ui.FragmentProgram?>? _program;

/// Loads the shader once; resolves to null if it is unavailable.
Future<ui.FragmentProgram?> _loadProgram() => _program ??= () async {
  try {
    return await ui.FragmentProgram.fromAsset(_shaderAsset);
  } catch (e) {
    debugPrint('black hole: cannot load $_shaderAsset ($e), using fallback');
    return null;
  }
}();

Future<ui.Image?> _capture(
  RenderRepaintBoundary boundary,
  double pixelRatio,
) async {
  try {
    // toImage* asserts (debug only) that the boundary has been painted.
    if (kDebugMode && boundary.debugNeedsPaint) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!boundary.attached) return null;
    return boundary.toImageSync(pixelRatio: pixelRatio);
  } catch (e) {
    debugPrint('black hole: screen capture failed ($e)');
    return null;
  }
}

/// State shared between [playBlackHole] and its overlay.
class _BlackHoleRun {
  _BlackHoleRun(this.image);

  final ui.Image image;
  ui.FragmentShader? shader;

  final _started = Completer<void>();
  final _finished = Completer<void>();

  Future<void> get started => _started.future;
  Future<void> get finished => _finished.future;

  void start(ui.FragmentShader? shader) {
    this.shader = shader;
    if (!_started.isCompleted) _started.complete();
  }

  void finish() {
    if (!_finished.isCompleted) _finished.complete();
  }
}

class _BlackHoleOverlay extends StatefulWidget {
  const _BlackHoleOverlay({required this.run});

  final _BlackHoleRun run;

  @override
  State<_BlackHoleOverlay> createState() => _BlackHoleOverlayState();
}

class _BlackHoleOverlayState extends State<_BlackHoleOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _duration,
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInCubic,
  );

  @override
  void initState() {
    super.initState();
    final run = widget.run;
    run.started.then((_) {
      if (!mounted) return;
      _controller.forward().whenCompleteOrCancel(run.finish);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    widget.run.finish();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Blocks taps on the (already updated) screen until the effect is over.
    return AbsorbPointer(
      child: SizedBox.expand(
        child: CustomPaint(painter: _BlackHolePainter(widget.run, _progress)),
      ),
    );
  }
}

class _BlackHolePainter extends CustomPainter {
  _BlackHolePainter(this.run, this.progress) : super(repaint: progress);

  final _BlackHoleRun run;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.value.clamp(0.0, 1.0);
    if (p <= 0) {
      _drawSnapshot(canvas, size, Paint()..filterQuality = FilterQuality.low);
      return;
    }
    final shader = run.shader;
    if (shader != null) {
      shader
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, p)
        ..setImageSampler(0, run.image, filterQuality: FilterQuality.low);
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    } else {
      _paintFallback(canvas, size, p);
    }
  }

  void _drawSnapshot(Canvas canvas, Size size, Paint paint) {
    final image = run.image;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      paint,
    );
  }

  /// Non-shader version: the snapshot shrinks, twists and skews into the
  /// top-right corner while fading, over a dark radial "hole".
  void _paintFallback(Canvas canvas, Size size, double p) {
    final corner = Offset(size.width, 0);

    canvas
      ..save()
      ..translate(corner.dx, corner.dy)
      ..rotate(-40 * math.pi / 180 * p)
      ..skew(0.25 * p, 0)
      ..scale(1 - p)
      ..translate(-corner.dx, -corner.dy);
    _drawSnapshot(
      canvas,
      size,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(0, 0, 0, 1 - p),
    );
    canvas.restore();

    final radius = size.shortestSide * 0.35 * p;
    if (radius <= 0) return;
    final fade = 1 - Curves.easeIn.transform(((p - 0.75) / 0.25).clamp(0, 1));
    canvas.drawCircle(
      corner,
      radius,
      Paint()
        ..shader = ui.Gradient.radial(
          corner,
          radius,
          [
            Color.fromRGBO(0, 0, 0, fade),
            Color.fromRGBO(0, 0, 0, 0.6 * fade),
            const Color.fromRGBO(0, 0, 0, 0),
          ],
          const [0, 0.35, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_BlackHolePainter oldDelegate) =>
      oldDelegate.run != run || oldDelegate.progress != progress;
}
