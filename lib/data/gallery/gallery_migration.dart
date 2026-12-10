import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models.dart';
import '../repository.dart';
import 'gallery_capture.dart';
import 'gallery_channel.dart';
import 'media_source.dart';

/// Gallery folders for the photos and videos moments kept in its own folder
/// before spec 022. Android 10+ accepts videos only under DCIM/ or Movies/;
/// both folders show as the album "moments".
const movedPhotosFolder = 'Pictures/moments';
const movedVideosFolder = 'Movies/moments';

/// The one-time move of moments' own photo and video copies into the phone's
/// gallery (spec 022). Each item is copied into the gallery, checked, linked
/// and only then deleted from the app folder, one at a time, so a crash or a
/// closed app loses nothing and the move continues at the next start.
class GalleryMigration {
  GalleryMigration(this._repo, this._channel);

  static final GalleryMigration instance = GalleryMigration(
    MomentsRepository.instance,
    galleryChannel,
  );

  static const doneKey = 'gallery.migrated';

  final MomentsRepository _repo;
  final GalleryChannel _channel;

  /// Photos and videos still in the app folder.
  Future<int> pendingCount() async => (await _repo.appAssetsToMove()).length;

  /// Moves everything still pending. Returns `true` when nothing is left;
  /// `false` when an item could not be moved (tried again next time).
  Future<bool> run({void Function(int done, int total)? onProgress}) async {
    final pending = await _repo.appAssetsToMove();
    final total = pending.length;
    var done = 0;
    onProgress?.call(done, total);
    for (final asset in pending) {
      if (!await _move(asset)) return false;
      onProgress?.call(++done, total);
    }
    await _repo.setSetting(doneKey, '1');
    return true;
  }

  Future<bool> _move(Asset asset) async {
    final file = File(asset.path);
    if (!await file.exists()) {
      // The file is already gone: show it as missing, nothing to move.
      await _repo.markAssetMissing(asset.id);
      return true;
    }
    final size = await file.length();
    final name = asset.displayName?.trim().isNotEmpty == true
        ? asset.displayName!
        : p.basename(asset.path);
    final folder = asset.type == MediaType.video
        ? movedVideosFolder
        : movedPhotosFolder;
    try {
      // A copy saved by an earlier, interrupted run is reused, not saved
      // again.
      final row =
          await _repo.galleryRowLike(name: name, size: size, folder: folder) ??
          await _channel.saveToGallery(
            path: asset.path,
            type: asset.type,
            name: name,
            mime: mimeOfFile(name) ?? mimeOfFile(asset.path),
            relativePath: folder,
          );
      // Some older phones report 0 until the media scanner has run.
      if (row.size > 0 && row.size != size) {
        throw StateError('Size differs: ${row.size} != $size');
      }
      await _repo.convertAppAssetToGallery(asset.id, row);
      await file.delete();
      return true;
    } on Object catch (e) {
      debugPrint('Moving ${asset.path} into the gallery failed: $e');
      return false;
    }
  }
}
