import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/gallery/media_source.dart';
import '../../data/models.dart';
import '../../theme.dart';
import 'openmoji.dart';
import 'page_model.dart';
import 'stickers.dart';
import 'voice_note.dart';

/// Paper color of the diary page. Stays light in dark mode, like real paper.
const pagePaper = AppColors.pagePaper;

/// Paints one element at its unrotated [size]; rotation/position are applied
/// by the parent.
class PageElementView extends StatelessWidget {
  const PageElementView({
    super.key,
    required this.element,
    required this.pageWidth,
    required this.size,
    this.media,
    this.customStickerPaths = const {},
    this.voiceNotes = const {},
  });

  final PageElement element;
  final double pageWidth;
  final Size size;
  final MediaItem? media;

  /// Custom sticker id → PNG path.
  final Map<int, String> customStickerPaths;

  /// Voice note id → voice note.
  final Map<int, VoiceNote> voiceNotes;

  @override
  Widget build(BuildContext context) {
    final e = element;
    switch (e.type) {
      case ElementType.drawing:
        return CustomPaint(painter: DrawingPainter(e.strokes));
      case ElementType.voice:
        return VoiceNoteView(note: voiceNotes[e.voiceId], height: size.height);
      case ElementType.sticker:
        final ref = e.sticker ?? '';
        if (ref.startsWith('o:')) {
          return SvgPicture.asset(
            openMojiAsset(ref.substring(2)),
            fit: BoxFit.contain,
          );
        } else if (ref.startsWith('b:')) {
          final builtin = builtinStickerById[ref.substring(2)];
          if (builtin != null) {
            return CustomPaint(painter: BuiltinStickerPainter(builtin));
          }
        } else if (ref.startsWith('c:')) {
          final path = customStickerPaths[int.tryParse(ref.substring(2))];
          if (path != null) {
            final dpr = MediaQuery.devicePixelRatioOf(context);
            return Image.file(
              File(path),
              fit: BoxFit.contain,
              cacheWidth: ((size.width * dpr) / 160).ceil() * 160,
              gaplessPlayback: true,
            );
          }
        }
        return const _MissingSticker();
      case ElementType.text:
        final style = elementTextStyle(e, pageWidth);
        return Text(
          e.text.isEmpty ? ' ' : e.text,
          textAlign: e.align,
          textScaler: TextScaler.noScaling,
          style: e.placeholder
              ? style.copyWith(color: const Color(0xFFA8A39A))
              : style,
        );
      case ElementType.photo:
        final b = photoFrameWidth(e, pageWidth);
        final dpr = MediaQuery.devicePixelRatioOf(context);
        // Decode in 160 px buckets so resizing does not re-decode every frame.
        final target = ((size.width * dpr) / 160).ceil() * 160;
        final image = media == null
            ? _PhotoSlot(size: size)
            : Image(
                // An app file or a photo of the phone's gallery (spec 022).
                image: mediaItemImage(media!, px: target),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: Color(0xFFE7E5E0)),
              );
        return DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: e.frame
                ? const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Padding(
            padding: EdgeInsets.all(b),
            child: SizedBox.expand(child: image),
          ),
        );
    }
  }
}

/// Reads the aspect ratio (height / width) of an image cheaply by decoding a
/// tiny version. [image] is a sticker file (`FileImage`) or a photo of a
/// moment (`mediaItemImage(item, px: 64)`, app file or gallery, spec 022).
Future<double> imageAspect(ImageProvider image) {
  final completer = Completer<double>();
  final stream = ResizeImage(
    image,
    width: 32,
  ).resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      final ui.Image img = info.image;
      completer.complete(img.height / img.width);
      stream.removeListener(listener);
    },
    onError: (_, _) {
      completer.complete(1);
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  return completer.future;
}

class _MissingSticker extends StatelessWidget {
  const _MissingSticker();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0x33000000)),
      borderRadius: BorderRadius.circular(8),
    ),
  );
}

/// Paints drawing strokes; coordinates are relative to the widget width.
class DrawingPainter extends CustomPainter {
  const DrawingPainter(this.strokes, {this.scaleToWidth = true});

  final List<DrawStroke> strokes;

  /// `true`: points are relative (0..1 of width). `false`: points are pixels.
  final bool scaleToWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final k = scaleToWidth ? size.width : 1.0;
    for (final s in strokes) {
      final paint = Paint()
        ..color = colorFromKey(s.color)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final pts = s.points;
      if (pts.isEmpty) continue;
      if (pts.length == 1) {
        canvas.drawCircle(
          pts.first * k,
          s.width * k / 2,
          Paint()..color = paint.color,
        );
        continue;
      }
      // Smooth with quadratic curves through mid-points.
      final path = Path()..moveTo(pts[0].dx * k, pts[0].dy * k);
      for (var i = 1; i < pts.length - 1; i++) {
        final mid = (pts[i] + pts[i + 1]) / 2;
        path.quadraticBezierTo(
          pts[i].dx * k,
          pts[i].dy * k,
          mid.dx * k,
          mid.dy * k,
        );
      }
      path.lineTo(pts.last.dx * k, pts.last.dy * k);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(DrawingPainter old) => true;
}

/// Empty photo slot of a template.
class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot({required this.size});

  final Size size;

  @override
  Widget build(BuildContext context) {
    final icon = (size.shortestSide * 0.22).clamp(14.0, 40.0);
    return ColoredBox(
      color: const Color(0xFFEDEBE6),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.add_photo_alternate_outlined,
              size: icon,
              color: const Color(0xFF8A867E),
            ),
            if (size.width > 120) ...[
              const SizedBox(height: 4),
              const Text(
                'Tap to choose a photo',
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: 12, color: Color(0xFF8A867E)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
