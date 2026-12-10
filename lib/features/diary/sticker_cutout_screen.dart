import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../data/gallery/media_source.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';

/// Make a sticker by tracing around an object in a photo (FR-11.4, manual
/// cutout). Works fully offline: the cutout is rendered with dart:ui into a
/// transparent PNG, optionally with a white sticker outline.
class StickerCutoutScreen extends StatefulWidget {
  const StickerCutoutScreen({super.key, required this.photo});

  /// The photo to cut from: an app file or a photo of the phone's gallery
  /// (spec 022).
  final MediaItem photo;

  @override
  State<StickerCutoutScreen> createState() => _StickerCutoutScreenState();
}

class _StickerCutoutScreenState extends State<StickerCutoutScreen> {
  static const _maxSide = 1024;

  ui.Image? _image;
  final List<Offset> _points = []; // image coordinates
  bool _closed = false;
  bool _outline = true;
  bool _saving = false;

  // Mapping between widget and image coordinates.
  Rect _imageRect = Rect.zero;
  double _scale = 1;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    final photo = widget.photo;
    final bytes = await mediaBytes(
      path: photo.path,
      storeId: photo.storeId,
      type: photo.type,
    );
    if (bytes == null) {
      if (!mounted) return;
      showAppMessage('This photo is no longer on your phone.');
      Navigator.of(context).pop();
      return;
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final longest = math.max(descriptor.width, descriptor.height);
    final ratio = longest > _maxSide ? _maxSide / longest : 1.0;
    final codec = await descriptor.instantiateCodec(
      targetWidth: (descriptor.width * ratio).round(),
      targetHeight: (descriptor.height * ratio).round(),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    setState(() => _image = frame.image);
  }

  Offset _toImage(Offset local) => (local - _imageRect.topLeft) / _scale;

  void _onPanStart(DragStartDetails d) {
    setState(() {
      _points
        ..clear()
        ..add(_toImage(d.localPosition));
      _closed = false;
    });
  }

  void _onPanUpdate(DragUpdateDetails d) {
    final p = _toImage(d.localPosition);
    if ((p - _points.last).distance * _scale < 3) return;
    setState(() => _points.add(p));
  }

  void _onPanEnd(DragEndDetails d) => setState(() => _closed = true);

  bool get _canSave {
    if (!_closed || _points.length < 8 || _saving) return false;
    final b = _lasso().getBounds();
    return b.width > 16 && b.height > 16;
  }

  Path _lasso() => Path()..addPolygon(_points, true);

  Future<void> _save() async {
    final image = _image;
    if (image == null) return;
    setState(() => _saving = true);
    final imageBounds = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final path = _lasso();
    final bounds = path.getBounds().intersect(imageBounds);
    final o = _outline ? math.max(4.0, bounds.longestSide * 0.03) : 0.0;
    final width = (bounds.width + o * 2).ceil();
    final height = (bounds.height + o * 2).ceil();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.translate(o - bounds.left, o - bounds.top);
    if (_outline) {
      canvas.drawPath(path, Paint()..color = Colors.white);
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = o * 2
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.save();
    canvas.clipPath(path);
    canvas.drawImage(
      image,
      Offset.zero,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
    final picture = recorder.endRecording();
    final out = await picture.toImage(width, height);
    picture.dispose();
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    if (png == null) {
      if (mounted) setState(() => _saving = false);
      return;
    }
    final sticker = await MomentsRepository.instance.addSticker(
      png.buffer.asUint8List(),
    );
    if (mounted) Navigator.of(context).pop<CustomSticker>(sticker);
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Theme(
      data: buildTheme(Brightness.dark),
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: const Text('Make sticker'),
        ),
        body: SafeArea(
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  'Trace around an object in one stroke.',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
              Expanded(
                child: image == null
                    ? const SizedBox.expand()
                    : LayoutBuilder(
                        builder: (context, c) {
                          final fitted = applyBoxFit(
                            BoxFit.contain,
                            Size(
                              image.width.toDouble(),
                              image.height.toDouble(),
                            ),
                            c.biggest,
                          ).destination;
                          _imageRect = Alignment.center.inscribe(
                            fitted,
                            Offset.zero & c.biggest,
                          );
                          _scale = fitted.width / image.width;
                          return GestureDetector(
                            onPanStart: _onPanStart,
                            onPanUpdate: _onPanUpdate,
                            onPanEnd: _onPanEnd,
                            child: CustomPaint(
                              size: c.biggest,
                              painter: _CutoutPainter(
                                image: image,
                                rect: _imageRect,
                                scale: _scale,
                                points: _points,
                                closed: _closed,
                              ),
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: _points.isEmpty
                          ? null
                          : () => setState(() {
                              _points.clear();
                              _closed = false;
                            }),
                      child: const Text('Redo'),
                    ),
                    const Spacer(),
                    const Text(
                      'White outline',
                      style: TextStyle(color: Colors.white70),
                    ),
                    Switch(
                      value: _outline,
                      onChanged: (v) => setState(() => _outline = v),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(96, 48),
                      ),
                      onPressed: _canSave ? _save : null,
                      child: Text(_saving ? 'Saving…' : 'Save'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CutoutPainter extends CustomPainter {
  _CutoutPainter({
    required this.image,
    required this.rect,
    required this.scale,
    required this.points,
    required this.closed,
  });

  final ui.Image image;
  final Rect rect;
  final double scale;
  final List<Offset> points;
  final bool closed;

  @override
  void paint(Canvas canvas, Size size) {
    paintImage(canvas: canvas, rect: rect, image: image, fit: BoxFit.fill);
    if (points.length < 2) return;
    final path = Path()
      ..addPolygon([for (final p in points) rect.topLeft + p * scale], closed);
    if (closed) {
      // Dim everything outside the selection.
      final outside = Path.combine(
        PathOperation.difference,
        Path()..addRect(rect),
        path,
      );
      canvas.drawPath(outside, Paint()..color = const Color(0xA6000000));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CutoutPainter old) => true;
}
