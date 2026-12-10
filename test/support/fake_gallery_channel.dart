import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:moments/data/gallery/gallery_channel.dart';
import 'package:moments/data/models.dart';

/// One call of [FakeGalleryChannel.scan].
typedef ScanCall = ({
  int afterId,
  int limit,
  int? sinceGeneration,
  int? sinceModified,
});

/// One call of [FakeGalleryChannel.saveToGallery].
typedef SaveCall = ({
  String path,
  MediaType type,
  String name,
  String relativePath,
  String? mime,
});

/// An in-memory phone gallery. Every [put] / [remove] bumps the MediaStore
/// generation, like Android 11+ does.
class FakeGalleryChannel implements GalleryChannel {
  GalleryAccess access = GalleryAccess.full;

  /// `false` = below Android 11: [generation] returns `null`.
  bool hasGeneration = true;

  /// Every [saveToGallery] call fails.
  bool failSaves = false;

  /// Only the [saveToGallery] call with this number (1-based) fails.
  int? failOnSave;

  int _generation = 0;

  /// Highest MediaStore id ever used; new items get the next one.
  int _maxId = 0;

  /// MediaStore id → (row, generation it was last modified in).
  final _rows = SplayTreeMap<int, (GalleryRow, int)>();

  final scans = <ScanCall>[];
  final saves = <SaveCall>[];
  int allIdsCalls = 0;
  final _changes = StreamController<void>.broadcast();

  int get currentGeneration => _generation;

  /// The gallery's items, by id.
  List<GalleryRow> get rows => [for (final e in _rows.values) e.$1];

  void put(GalleryRow row) {
    _generation++;
    _maxId = math.max(_maxId, row.id);
    _rows[row.id] = (row, _generation);
  }

  void remove(int id) {
    _generation++;
    _rows.remove(id);
  }

  void emitChange() => _changes.add(null);

  Future<void> close() => _changes.close();

  @override
  Future<GalleryAccess> permissionState() async => access;

  @override
  Future<GalleryAccess> requestPermission() async => access;

  @override
  Future<int?> generation() async => hasGeneration ? _generation : null;

  @override
  Future<List<GalleryRow>> scan({
    int afterId = 0,
    int limit = 500,
    int? sinceGeneration,
    int? sinceModified,
  }) async {
    scans.add((
      afterId: afterId,
      limit: limit,
      sinceGeneration: sinceGeneration,
      sinceModified: sinceModified,
    ));
    return [
      for (final e in _rows.entries)
        if (e.key > afterId &&
            (sinceGeneration == null || e.value.$2 > sinceGeneration) &&
            (sinceModified == null || e.value.$1.modified >= sinceModified))
          e.value.$1,
    ].take(limit).toList();
  }

  @override
  Future<Set<int>> allIds() async {
    allIdsCalls++;
    return _rows.keys.toSet();
  }

  @override
  Future<Uint8List?> thumbnail(int id, MediaType type, int px) async =>
      _rows.containsKey(id) ? Uint8List.fromList([id % 256]) : null;

  @override
  Future<Uint8List?> readBytes(int id, MediaType type) async =>
      _rows.containsKey(id) ? Uint8List.fromList([id % 256]) : null;

  @override
  Future<String> contentUri(int id, MediaType type) async =>
      'content://media/external/'
      '${type == MediaType.video ? 'video' : 'images'}/media/$id';

  /// Adds a new item (next free id) in [relativePath]; its album is the
  /// folder's last segment and its size the source file's length. Fails with
  /// a [PlatformException] as told by [failSaves] / [failOnSave].
  @override
  Future<GalleryRow> saveToGallery({
    required String path,
    required MediaType type,
    required String name,
    required String relativePath,
    String? mime,
  }) async {
    saves.add((
      path: path,
      type: type,
      name: name,
      relativePath: relativePath,
      mime: mime,
    ));
    if (failSaves || failOnSave == saves.length) {
      throw PlatformException(code: 'save_failed', message: 'Fake failure');
    }
    final size = await File(path).length();
    final now = DateTime.now().millisecondsSinceEpoch;
    final row = GalleryRow(
      id: _maxId + 1,
      type: type,
      takenAt: now,
      modified: now ~/ 1000,
      size: size,
      mime: mime,
      name: name,
      album: relativePath.split('/').where((s) => s.isNotEmpty).last,
      relativePath: '$relativePath/',
    );
    put(row);
    return row;
  }

  @override
  Stream<void> get changes => _changes.stream;
}

/// A gallery row as MediaStore would report it.
GalleryRow galleryRow(
  int id, {
  MediaType type = MediaType.photo,
  String? name,
  String album = 'Camera',
  int? modified,
}) => GalleryRow(
  id: id,
  type: type,
  takenAt: 1765000000000 + id,
  modified: modified ?? 1765000000 + id,
  size: 1000 + id,
  mime: type == MediaType.video ? 'video/mp4' : 'image/jpeg',
  name: name ?? (type == MediaType.video ? 'VID_$id.mp4' : 'IMG_$id.jpg'),
  album: album,
  relativePath: 'DCIM/$album/',
);
