import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import '../models.dart';
import '../repository.dart';
import 'gallery_channel.dart';
import 'media_source.dart';

/// Gallery folder for shots from the phone's camera app (spec 022).
const cameraFolder = 'DCIM/Camera';

/// Puts a shot from the phone's camera app into the phone's gallery
/// ([cameraFolder]) and the capture draft, then deletes the camera app's
/// temporary file (spec 022). If the gallery refuses it (e.g. Android 8–9
/// without storage permission), the shot is kept as an app file instead, so
/// it is never lost.
Future<MediaItem> captureToGallery(
  String tempPath,
  MediaType type, {
  MomentsRepository? repository,
  GalleryChannel? channel,
  DateTime? now,
}) async {
  final repo = repository ?? MomentsRepository.instance;
  final gallery = channel ?? galleryChannel;
  final ext = _extension(tempPath, type);
  final stamp = DateFormat('yyyyMMdd_HHmmss').format(now ?? DateTime.now());
  final name = '${type == MediaType.video ? 'VID' : 'IMG'}_$stamp$ext';
  final GalleryRow row;
  try {
    row = await gallery.saveToGallery(
      path: tempPath,
      type: type,
      name: name,
      mime: _mime(ext),
      relativePath: cameraFolder,
    );
  } on Object catch (e) {
    debugPrint('Saving to the gallery failed, keeping an app file: $e');
    return repo.addDraft(tempPath, type: type, move: true, originalName: name);
  }
  // The shot is in the gallery now: from here on a failure must not keep a
  // second copy as an app file (the next gallery sync indexes it anyway).
  try {
    await repo.upsertGalleryAssets([row]);
    final assetId = await repo.assetIdOfStoreId(row.id);
    if (assetId == null) throw StateError('Gallery item not indexed');
    final items = await repo.addDraftAssets([assetId]);
    if (items.isNotEmpty) return items.first;
    return (await repo.draftItems()).lastWhere((i) => i.assetId == assetId);
  } finally {
    try {
      await File(tempPath).delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}

String _extension(String path, MediaType type) {
  final ext = p.extension(path).toLowerCase();
  if (ext.isNotEmpty) return ext;
  return type == MediaType.video ? '.mp4' : '.jpg';
}

String? _mime(String ext) => switch (ext) {
  '.jpg' || '.jpeg' => 'image/jpeg',
  '.png' => 'image/png',
  '.webp' => 'image/webp',
  '.heic' => 'image/heic',
  '.heif' => 'image/heif',
  '.gif' => 'image/gif',
  '.mp4' || '.m4v' => 'video/mp4',
  '.3gp' => 'video/3gpp',
  '.webm' => 'video/webm',
  '.mkv' => 'video/x-matroska',
  '.mov' => 'video/quicktime',
  _ => null,
};

/// MIME type for a file name, as the gallery expects it.
String? mimeOfFile(String path) => _mime(p.extension(path).toLowerCase());
