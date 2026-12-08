import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Renders the diary page (a [RepaintBoundary]) to a PNG file (FR-11.7).
/// The whole page is exported as one tall image, 1440 px wide when possible,
/// limited so very long pages stay within safe image sizes.
Future<File> renderPagePng(
  RenderRepaintBoundary boundary, {
  required double pageWidth,
  required double pageHeight,
  required String fileName,
}) async {
  const targetWidth = 1440.0;
  const maxHeight = 12000.0;
  var ratio = math.min(targetWidth / pageWidth, 4.0);
  if (pageHeight * ratio > maxHeight) ratio = maxHeight / pageHeight;
  final image = await boundary.toImage(pixelRatio: ratio);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final dir = await getTemporaryDirectory();
  final file = File(p.join(dir.path, fileName));
  await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
  return file;
}

/// Shows "save to gallery" / "share" for an exported page.
Future<void> showExportSheet(BuildContext context, File file) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => _ExportSheet(file: file),
  );
}

class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.file});

  final File file;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  String? _status;

  Future<void> _save() async {
    try {
      if (!await Gal.hasPermission(toAlbum: true)) {
        await Gal.requestPermission(toAlbum: true);
      }
      await Gal.putImage(widget.file.path, album: 'moments');
      setState(() => _status = 'Tersimpan di galeri (album "moments").');
    } on GalException catch (e) {
      setState(
        () => _status = e.type == GalExceptionType.permissionDenied
            ? 'Izin galeri ditolak.'
            : 'Gagal menyimpan ke galeri.',
      );
    }
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(widget.file.path)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ekspor halaman',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: Image.file(
                widget.file,
                fit: BoxFit.contain,
                cacheHeight: 600,
              ),
            ),
            const SizedBox(height: 16),
            if (_status != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _status!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _save,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.onSurface,
                      minimumSize: const Size.fromHeight(52),
                      side: BorderSide(color: scheme.outline),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Simpan'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _share,
                    icon: const Icon(Icons.ios_share),
                    label: const Text('Bagikan'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
