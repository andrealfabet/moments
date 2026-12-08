import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import 'page_model.dart';

/// Paper color of the diary page. Stays light in dark mode, like real paper.
const pagePaper = Color(0xFFFCFBF8);

/// Paints one element at its unrotated [size]; rotation/position are applied
/// by the parent.
class PageElementView extends StatelessWidget {
  const PageElementView({
    super.key,
    required this.element,
    required this.pageWidth,
    required this.size,
    this.media,
  });

  final PageElement element;
  final double pageWidth;
  final Size size;
  final MediaItem? media;

  @override
  Widget build(BuildContext context) {
    final e = element;
    switch (e.type) {
      case ElementType.text:
        return Text(
          e.text.isEmpty ? ' ' : e.text,
          textAlign: e.align,
          textScaler: TextScaler.noScaling,
          style: elementTextStyle(e, pageWidth),
        );
      case ElementType.photo:
        final b = photoFrameWidth(e, pageWidth);
        final dpr = MediaQuery.devicePixelRatioOf(context);
        // Decode in 160 px buckets so resizing does not re-decode every frame.
        final target = ((size.width * dpr) / 160).ceil() * 160;
        final image = media == null
            ? const ColoredBox(color: Color(0xFFE7E5E0))
            : Image.file(
                File(media!.path),
                fit: BoxFit.cover,
                cacheWidth: target,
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
                        offset: Offset(0, 2)),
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

/// Reads the aspect ratio (height / width) of an image file cheaply by
/// decoding a tiny version.
Future<double> imageAspect(String path) {
  final completer = Completer<double>();
  final stream = ResizeImage(FileImage(File(path)), width: 32)
      .resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener((info, _) {
    final ui.Image img = info.image;
    completer.complete(img.height / img.width);
    stream.removeListener(listener);
  }, onError: (_, _) {
    completer.complete(1);
    stream.removeListener(listener);
  });
  stream.addListener(listener);
  return completer.future;
}
