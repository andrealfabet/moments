import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../models.dart';
import 'gallery_channel.dart';

/// The one gallery channel the app uses (shared with the gallery sync).
final GalleryChannel galleryChannel = AndroidGalleryChannel();

/// Image of a photo, from an app file ([path]) or the phone's gallery
/// ([storeId], spec 022). [px] is the thumbnail size in physical pixels;
/// `null` loads the full image.
ImageProvider mediaImage({
  required String path,
  int? storeId,
  required MediaType type,
  int? px,
}) {
  if (storeId != null && path.isEmpty) {
    return GalleryImage(storeId: storeId, type: type, px: px);
  }
  final file = FileImage(File(path));
  return px == null
      ? file
      : ResizeImage(file, width: px, allowUpscaling: false);
}

ImageProvider mediaItemImage(MediaItem item, {int? px}) =>
    mediaImage(path: item.path, storeId: item.storeId, type: item.type, px: px);

ImageProvider assetImage(Asset asset, {int? px}) => mediaImage(
  path: asset.path,
  storeId: asset.storeId,
  type: asset.type,
  px: px,
);

/// The whole file of a photo or video, `null` when it is gone.
Future<Uint8List?> mediaBytes({
  required String path,
  int? storeId,
  required MediaType type,
}) async {
  if (storeId != null && path.isEmpty) {
    return galleryChannel.readBytes(storeId, type);
  }
  final file = File(path);
  return await file.exists() ? file.readAsBytes() : null;
}

/// Where a video can be played from: a `file://` or a `content://` uri.
Future<Uri?> mediaVideoUri({
  required String path,
  int? storeId,
  required MediaType type,
}) async {
  if (storeId != null && path.isEmpty) {
    return Uri.parse(await galleryChannel.contentUri(storeId, type));
  }
  return path.isEmpty ? null : Uri.file(path);
}

/// An [ImageProvider] for a photo or video thumbnail of the phone's gallery,
/// loaded through the gallery channel. Videos only have thumbnails.
@immutable
class GalleryImage extends ImageProvider<GalleryImage> {
  const GalleryImage({required this.storeId, required this.type, this.px});

  final int storeId;
  final MediaType type;

  /// Thumbnail size in physical pixels; `null` = the full photo.
  final int? px;

  @override
  Future<GalleryImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    GalleryImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _load(decode),
    scale: 1,
    debugLabel: 'gallery:$storeId@${px ?? 'full'}',
  );

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final bytes = px != null || type == MediaType.video
        ? await galleryChannel.thumbnail(storeId, type, px ?? 1024)
        : await galleryChannel.readBytes(storeId, type);
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Gallery item $storeId is gone');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) =>
      other is GalleryImage &&
      other.storeId == storeId &&
      other.type == type &&
      other.px == px;

  @override
  int get hashCode => Object.hash(storeId, type, px);
}
