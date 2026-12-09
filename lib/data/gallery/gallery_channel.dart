import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../models.dart';

/// How much of the phone's gallery moments may read (spec 022).
enum GalleryAccess {
  /// Every photo and video.
  full,

  /// Only the photos the user picked ("Allow limited access", Android 14+).
  partial,

  /// No access: the Gallery tab shows the "Allow access" screen.
  none;

  static GalleryAccess fromName(Object? name) => switch (name) {
    'full' => full,
    'partial' => partial,
    _ => none,
  };
}

/// One photo or video as the phone's MediaStore describes it.
class GalleryRow {
  const GalleryRow({
    required this.id,
    required this.type,
    required this.takenAt,
    required this.modified,
    required this.size,
    this.mime,
    this.name,
    this.album,
    this.relativePath,
  });

  /// MediaStore `_ID` (= `assets.store_id`).
  final int id;
  final MediaType type;

  /// When it was taken, in milliseconds (DATE_TAKEN, else DATE_ADDED).
  final int takenAt;

  /// DATE_MODIFIED in seconds.
  final int modified;
  final int size;
  final String? mime;
  final String? name;

  /// Folder name shown as the album (BUCKET_DISPLAY_NAME), e.g. "Camera".
  final String? album;

  /// e.g. `DCIM/Camera/` (Android 10+).
  final String? relativePath;

  factory GalleryRow.fromMap(Map<Object?, Object?> m) => GalleryRow(
    id: (m['id'] as num).toInt(),
    type: m['type'] == 'video' ? MediaType.video : MediaType.photo,
    takenAt: (m['takenAt'] as num? ?? 0).toInt(),
    modified: (m['modified'] as num? ?? 0).toInt(),
    size: (m['size'] as num? ?? 0).toInt(),
    mime: m['mime'] as String?,
    name: m['name'] as String?,
    album: m['album'] as String?,
    relativePath: m['relativePath'] as String?,
  );
}

/// Access to the phone's gallery (MediaStore). An interface, so tests can
/// use a fake.
abstract class GalleryChannel {
  Future<GalleryAccess> permissionState();

  /// Shows the system dialog and returns the access afterwards.
  Future<GalleryAccess> requestPermission();

  /// MediaStore generation (Android 11+), `null` below.
  Future<int?> generation();

  /// Rows with `_ID > afterId`, ordered by id, at most [limit]. With
  /// [sinceGeneration] / [sinceModified] only rows changed since then.
  Future<List<GalleryRow>> scan({
    int afterId = 0,
    int limit = 500,
    int? sinceGeneration,
    int? sinceModified,
  });

  /// Ids of every photo and video currently in the gallery.
  Future<Set<int>> allIds();

  /// JPEG thumbnail at about [px] × [px], `null` when the item is gone.
  Future<Uint8List?> thumbnail(int id, MediaType type, int px);

  /// The whole file, `null` when the item is gone.
  Future<Uint8List?> readBytes(int id, MediaType type);

  /// `content://` URI, e.g. for the video player.
  Future<String> contentUri(int id, MediaType type);

  /// Copies an app file into the gallery folder [relativePath] (e.g.
  /// `DCIM/Camera`) and returns the new gallery item. The app file stays.
  Future<GalleryRow> saveToGallery({
    required String path,
    required MediaType type,
    required String name,
    required String relativePath,
    String? mime,
  });

  /// Fires (debounced) when photos or videos change in the gallery, while
  /// it is listened to.
  Stream<void> get changes;
}

/// [GalleryChannel] over the `moments/gallery` platform channel
/// (MainActivity / GalleryChannel.kt).
class AndroidGalleryChannel implements GalleryChannel {
  static const _channel = MethodChannel('moments/gallery');
  static const _events = EventChannel('moments/gallery/changes');

  String _type(MediaType t) => t == MediaType.video ? 'video' : 'photo';

  @override
  Future<GalleryAccess> permissionState() async =>
      GalleryAccess.fromName(await _channel.invokeMethod('permissionState'));

  @override
  Future<GalleryAccess> requestPermission() async =>
      GalleryAccess.fromName(await _channel.invokeMethod('requestPermission'));

  @override
  Future<int?> generation() async =>
      (await _channel.invokeMethod<num>('generation'))?.toInt();

  @override
  Future<List<GalleryRow>> scan({
    int afterId = 0,
    int limit = 500,
    int? sinceGeneration,
    int? sinceModified,
  }) async {
    final rows = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'scan',
      {
        'afterId': afterId,
        'limit': limit,
        'sinceGeneration': sinceGeneration,
        'sinceModified': sinceModified,
      },
    );
    return [for (final r in rows ?? const []) GalleryRow.fromMap(r)];
  }

  @override
  Future<Set<int>> allIds() async {
    final ids = await _channel.invokeMethod<Object?>('allIds');
    if (ids is Int64List) return ids.toSet();
    if (ids is List) return {for (final i in ids) (i as num).toInt()};
    return {};
  }

  @override
  Future<Uint8List?> thumbnail(int id, MediaType type, int px) =>
      _channel.invokeMethod<Uint8List>('thumbnail', {
        'id': id,
        'type': _type(type),
        'px': px,
      });

  @override
  Future<Uint8List?> readBytes(int id, MediaType type) => _channel
      .invokeMethod<Uint8List>('readBytes', {'id': id, 'type': _type(type)});

  @override
  Future<String> contentUri(int id, MediaType type) async => (await _channel
      .invokeMethod<String>('contentUri', {'id': id, 'type': _type(type)}))!;

  @override
  Future<GalleryRow> saveToGallery({
    required String path,
    required MediaType type,
    required String name,
    required String relativePath,
    String? mime,
  }) async {
    final row = await _channel.invokeMapMethod<Object?, Object?>(
      'saveToGallery',
      {
        'path': path,
        'type': _type(type),
        'name': name,
        'mime': mime,
        'relativePath': relativePath,
      },
    );
    return GalleryRow.fromMap(row!);
  }

  @override
  Stream<void> get changes => _events.receiveBroadcastStream().map((_) {});
}
