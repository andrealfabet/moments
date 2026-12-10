import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moments/data/database.dart';
import 'package:moments/data/gallery/gallery_capture.dart';
import 'package:moments/data/gallery/gallery_migration.dart';
import 'package:moments/data/models.dart';
import 'package:moments/data/repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'support/fake_gallery_channel.dart';

/// Gallery references, phase 3 (spec 022): camera shots saved into the
/// phone's gallery, the in-app picker's queries and the one-time move of
/// moments' own files into the gallery, on a real SQLite database, real temp
/// files and a fake gallery.
void main() {
  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });

  late Directory dir;
  late Database db;
  late MomentsRepository repo;
  late FakeGalleryChannel gallery;
  var counter = 0;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('moments_gallery3_');
    db = await openMomentsDatabase(dir.path);
    repo = MomentsRepository.withDatabase(db);
    gallery = FakeGalleryChannel();
  });

  tearDown(() async {
    await gallery.close();
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<int> moment(String name, [String date = '2026-12-09']) =>
      db.insert('moments', {
        'name': name,
        'name_key': name.toLowerCase(),
        'moment_date': date,
        'created_at': 1,
        'updated_at': 1,
      });

  Future<int> tagId(String name) async {
    await db.insert('tags', {
      'name': name,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    final rows = await db.query('tags', where: 'name = ?', whereArgs: [name]);
    return rows.first['id'] as int;
  }

  Future<void> tag(int assetId, List<String> tags) async {
    for (final t in tags) {
      await db.insert('asset_tags', {
        'asset_id': assetId,
        'tag_id': await tagId(t),
      });
    }
  }

  /// A real file of [bytes] bytes under the temp dir.
  Future<File> file(String relative, int bytes) async {
    final f = File(p.join(dir.path, relative));
    await f.create(recursive: true);
    await f.writeAsBytes(List.filled(bytes, bytes % 256));
    return f;
  }

  /// An app-owned photo/video (spec 022 before the move) backed by a real
  /// file `media/<name>` of [bytes] bytes.
  Future<(int, File)> appAsset(
    String name, {
    MediaType type = MediaType.photo,
    int bytes = 100,
    int? takenAt,
    String? displayName,
  }) async {
    counter++;
    final f = await file(p.join('media', name), bytes);
    final id = await db.insert('assets', {
      'source': 'app',
      'type': type.name,
      'display_name': displayName,
      'taken_at': takenAt ?? counter,
      'path': f.path,
      'size': bytes,
      'created_at': counter,
    });
    return (id, f);
  }

  /// A moment item (or draft item with [momentId] null) for [assetId].
  Future<int> link(int? momentId, int assetId, {bool draft = false}) async {
    counter++;
    return db.insert('media', {
      'moment_id': momentId,
      'asset_id': assetId,
      'is_draft': draft ? 1 : 0,
      'sort_order': counter,
      'created_at': counter,
    });
  }

  Future<int> count(String sql, [List<Object?> args = const []]) async =>
      Sqflite.firstIntValue(await db.rawQuery(sql, args)) ?? 0;

  Future<Map<String, Object?>?> assetRow(int id) async {
    final rows = await db.query('assets', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : rows.single;
  }

  Future<List<String>> tagsOfAsset(int assetId) async => [
    for (final r in await db.rawQuery(
      'SELECT t.name FROM tags t JOIN asset_tags at ON at.tag_id = t.id '
      'WHERE at.asset_id = ? ORDER BY t.name',
      [assetId],
    ))
      r['name'] as String,
  ];

  group('captureToGallery', () {
    final shotAt = DateTime(2026, 12, 9, 8, 5, 3);

    test('saves a photo into DCIM/Camera, indexes it, adds it to the draft '
        'and deletes the temp file', () async {
      final temp = await file(p.join('cache', 'camera_123.jpg'), 321);

      final item = await captureToGallery(
        temp.path,
        MediaType.photo,
        repository: repo,
        channel: gallery,
        now: shotAt,
      );

      final save = gallery.saves.single;
      expect(save.path, temp.path);
      expect(save.type, MediaType.photo);
      expect(save.name, 'IMG_20261209_080503.jpg');
      expect(save.relativePath, 'DCIM/Camera');
      expect(save.mime, 'image/jpeg');
      final saved = gallery.rows.single;

      final assetId = await repo.assetIdOfStoreId(saved.id);
      expect(assetId, isNotNull);
      final row = (await assetRow(assetId!))!;
      expect(row['source'], 'gallery');
      expect(row['store_id'], saved.id);
      expect(row['type'], 'photo');
      expect(row['mime'], 'image/jpeg');
      expect(row['display_name'], 'IMG_20261209_080503.jpg');
      expect(row['album'], 'Camera');
      expect(row['relative_path'], 'DCIM/Camera/');
      expect(row['size'], 321);
      expect(row['path'], isNull);
      expect(await count('SELECT COUNT(*) FROM assets'), 1);

      expect(item.assetId, assetId);
      expect(item.storeId, saved.id);
      expect(item.path, '');
      expect(item.type, MediaType.photo);
      expect(item.originalName, 'IMG_20261209_080503.jpg');
      expect(item.missing, isFalse);

      final draft = await repo.draftItems();
      expect([for (final d in draft) d.id], [item.id]);
      expect(draft.single.storeId, saved.id);
      expect(draft.single.path, '');

      expect(await temp.exists(), isFalse);
    });

    test('saves a video as VID_yyyyMMdd_HHmmss.mp4', () async {
      final temp = await file(p.join('cache', 'camera_456.mp4'), 654);

      final item = await captureToGallery(
        temp.path,
        MediaType.video,
        repository: repo,
        channel: gallery,
        now: shotAt,
      );

      final save = gallery.saves.single;
      expect(save.type, MediaType.video);
      expect(save.name, 'VID_20261209_080503.mp4');
      expect(save.relativePath, 'DCIM/Camera');
      expect(save.mime, 'video/mp4');
      final saved = gallery.rows.single;

      final row = (await assetRow(item.assetId))!;
      expect(row['source'], 'gallery');
      expect(row['store_id'], saved.id);
      expect(row['type'], 'video');
      expect(row['mime'], 'video/mp4');
      expect(row['size'], 654);
      expect(row['path'], isNull);

      expect(item.type, MediaType.video);
      expect(item.storeId, saved.id);
      expect(item.path, '');
      expect(item.originalName, 'VID_20261209_080503.mp4');
      final draft = await repo.draftItems();
      expect([for (final d in draft) d.id], [item.id]);
      expect(await temp.exists(), isFalse);
    });

    // When the gallery refuses the shot, captureToGallery falls back to
    // addDraft(move: true), which needs the repository's media folder.
    // MomentsRepository.withDatabase has none, so here the fallback throws;
    // what is checked is that the shot is not lost on the way.
    test('when the gallery refuses the shot, nothing is indexed and the temp '
        'file is kept for the app-file fallback', () async {
      gallery.failSaves = true;
      final temp = await file(p.join('cache', 'camera_789.jpg'), 99);

      await expectLater(
        captureToGallery(
          temp.path,
          MediaType.photo,
          repository: repo,
          channel: gallery,
          now: shotAt,
        ),
        throwsA(isA<Error>()),
      );

      expect(gallery.saves, hasLength(1));
      expect(gallery.rows, isEmpty);
      expect(await count('SELECT COUNT(*) FROM assets'), 0);
      expect(await repo.draftItems(), isEmpty);
      expect(await temp.exists(), isTrue);
      expect(await temp.length(), 99);
    });
  });

  group('picker queries', () {
    test('addDraftAssets adds new draft items, skips assets already in the '
        'draft and returns only the new items', () async {
      await repo.upsertGalleryAssets([
        galleryRow(1),
        galleryRow(2, type: MediaType.video),
        galleryRow(3),
      ]);
      final a1 = (await repo.assetIdOfStoreId(1))!;
      final a2 = (await repo.assetIdOfStoreId(2))!;
      final a3 = (await repo.assetIdOfStoreId(3))!;
      expect(await repo.assetIdOfStoreId(999), isNull);

      expect(await repo.addDraftAssets([]), isEmpty);

      final first = await repo.addDraftAssets([a1]);
      expect([for (final m in first) m.assetId], [a1]);
      expect(first.single.storeId, 1);
      expect(first.single.path, '');

      var revision = repo.revision.value;
      final second = await repo.addDraftAssets([a1, a2, a3, a2]);
      expect([for (final m in second) m.assetId], [a2, a3]);
      expect([for (final m in second) m.storeId], [2, 3]);
      expect(second.first.type, MediaType.video);
      for (final m in second) {
        expect(m.path, '');
        expect(m.momentId, isNull);
      }
      expect(repo.revision.value, greaterThan(revision));

      revision = repo.revision.value;
      expect(await repo.addDraftAssets([a1, a3]), isEmpty);
      expect(repo.revision.value, revision);

      final draft = await repo.draftItems();
      expect([for (final m in draft) m.assetId], [a1, a2, a3]);
      expect(
        [for (final m in draft) m.id],
        [first.single.id, second[0].id, second[1].id],
      );
      expect(await count('SELECT COUNT(*) FROM media WHERE is_draft = 1'), 3);
    });

    test('galleryAlbums counts present gallery items per album, biggest '
        'first, with the newest item as cover', () async {
      // galleryRow: a higher id is taken later.
      await repo.upsertGalleryAssets([
        galleryRow(1),
        galleryRow(2),
        galleryRow(3, album: 'WhatsApp Images'),
        galleryRow(4, type: MediaType.video, album: 'WhatsApp Images'),
        galleryRow(5),
        galleryRow(6, album: 'Screenshots'),
        galleryRow(7),
        galleryRow(8, album: 'Download'),
        galleryRow(9, album: 'Download'),
      ]);
      // Deleted from the gallery but kept in a moment.
      await db.update('assets', {
        'missing_since': 1,
      }, where: 'store_id IN (6, 7)');
      await appAsset('app.jpg', takenAt: 1765000000100);

      final albums = await repo.galleryAlbums();

      expect(
        [for (final a in albums) (a.name, a.count)],
        [('Camera', 3), ('Download', 2), ('WhatsApp Images', 2)],
      );
      expect([for (final a in albums) a.cover?.storeId], [5, 9, 4]);
      final whatsApp = albums.last.cover!;
      expect(whatsApp.type, MediaType.video);
      expect(whatsApp.album, 'WhatsApp Images');
      expect(whatsApp.path, '');
      expect(whatsApp.missing, isFalse);
    });

    test('galleryAssets lists present gallery items newest first, by album '
        'and page by page', () async {
      await repo.upsertGalleryAssets([
        galleryRow(1),
        galleryRow(2),
        galleryRow(3, album: 'WhatsApp Images'),
        galleryRow(4, type: MediaType.video, album: 'WhatsApp Images'),
        galleryRow(5),
        galleryRow(6),
      ]);
      await db.update('assets', {'missing_since': 1}, where: 'store_id = 6');
      await appAsset('app.jpg', takenAt: 1765000000100);

      List<int?> storeIds(List<Asset> assets) => [
        for (final a in assets) a.storeId,
      ];

      final all = await repo.galleryAssets();
      expect(storeIds(all), [5, 4, 3, 2, 1]);
      for (final a in all) {
        expect(a.path, '');
        expect(a.missing, isFalse);
      }
      final video = all[1];
      expect(video.type, MediaType.video);
      expect(video.album, 'WhatsApp Images');
      expect(video.displayName, 'VID_4.mp4');
      expect(video.takenAt, 1765000000004);
      expect(video.id, await repo.assetIdOfStoreId(4));

      expect(storeIds(await repo.galleryAssets(album: 'WhatsApp Images')), [
        4,
        3,
      ]);
      expect(storeIds(await repo.galleryAssets(album: 'Camera')), [5, 2, 1]);
      expect(await repo.galleryAssets(album: 'Nowhere'), isEmpty);

      expect(storeIds(await repo.galleryAssets(limit: 2)), [5, 4]);
      expect(storeIds(await repo.galleryAssets(offset: 2, limit: 2)), [3, 2]);
      expect(storeIds(await repo.galleryAssets(offset: 4, limit: 2)), [1]);
      expect(await repo.galleryAssets(offset: 6, limit: 2), isEmpty);
      expect(
        storeIds(
          await repo.galleryAssets(album: 'Camera', offset: 1, limit: 1),
        ),
        [2],
      );
    });
  });

  group('GalleryMigration', () {
    late GalleryMigration migration;

    setUp(() {
      migration = GalleryMigration(repo, gallery);
    });

    test('moves app photos and videos into the gallery, keeping their id, '
        'tags, moment items and cover', () async {
      final trip = await moment('Trip');
      final (photo, photoFile) = await appAsset(
        'a.jpg',
        bytes: 500,
        takenAt: 100,
        displayName: 'IMG_old.jpg',
      );
      final (video, videoFile) = await appAsset(
        'b.mp4',
        type: MediaType.video,
        bytes: 800,
        takenAt: 200,
      );
      await tag(photo, ['beach']);
      final photoItem = await link(trip, photo);
      final videoItem = await link(trip, video);
      await repo.setCover(trip, videoItem);
      // Not a photo or video: stays an app file.
      final (other, otherFile) = await appAsset(
        'c.pdf',
        type: MediaType.file,
        takenAt: 50,
      );
      await repo.upsertGalleryAssets([galleryRow(500)]);

      expect(
        [for (final a in await repo.appAssetsToMove()) a.id],
        [photo, video],
      );
      expect(await migration.pendingCount(), 2);

      final progress = <(int, int)>[];
      final done = await migration.run(
        onProgress: (d, t) => progress.add((d, t)),
      );

      expect(done, isTrue);
      expect(progress, [(0, 2), (1, 2), (2, 2)]);

      expect(gallery.saves, hasLength(2));
      final photoSave = gallery.saves[0];
      expect(photoSave.path, photoFile.path);
      expect(photoSave.type, MediaType.photo);
      expect(photoSave.name, 'IMG_old.jpg');
      expect(photoSave.relativePath, 'Pictures/moments');
      expect(photoSave.mime, 'image/jpeg');
      final videoSave = gallery.saves[1];
      expect(videoSave.path, videoFile.path);
      expect(videoSave.type, MediaType.video);
      expect(videoSave.name, 'b.mp4');
      expect(videoSave.relativePath, 'Movies/moments');
      expect(videoSave.mime, 'video/mp4');

      final photoStore = gallery.rows.singleWhere(
        (r) => r.name == 'IMG_old.jpg',
      );
      final videoStore = gallery.rows.singleWhere((r) => r.name == 'b.mp4');

      final photoRow = (await assetRow(photo))!;
      expect(photoRow['source'], 'gallery');
      expect(photoRow['store_id'], photoStore.id);
      expect(photoRow['type'], 'photo');
      expect(photoRow['path'], isNull);
      expect(photoRow['album'], 'moments');
      expect(photoRow['relative_path'], 'Pictures/moments/');
      expect(photoRow['display_name'], 'IMG_old.jpg');
      expect(photoRow['mime'], 'image/jpeg');
      expect(photoRow['size'], 500);
      expect(photoRow['missing_since'], isNull);

      final videoRow = (await assetRow(video))!;
      expect(videoRow['source'], 'gallery');
      expect(videoRow['store_id'], videoStore.id);
      expect(videoRow['type'], 'video');
      expect(videoRow['path'], isNull);
      expect(videoRow['album'], 'moments');
      expect(videoRow['relative_path'], 'Movies/moments/');
      expect(videoRow['display_name'], 'b.mp4');
      expect(videoRow['size'], 800);

      // The same assets, no new ones.
      expect(await count('SELECT COUNT(*) FROM assets'), 4);
      expect(await repo.assetIdOfStoreId(photoStore.id), photo);
      expect(await repo.assetIdOfStoreId(videoStore.id), video);
      expect(await tagsOfAsset(photo), ['beach']);
      final items = await repo.mediaOfMoment(trip);
      expect([for (final m in items) m.id], [photoItem, videoItem]);
      expect([for (final m in items) m.assetId], [photo, video]);
      expect(
        [for (final m in items) m.storeId],
        [photoStore.id, videoStore.id],
      );
      expect([for (final m in items) m.path], ['', '']);
      expect((await repo.moment(trip))!.coverMediaId, videoItem);
      final summary = (await repo.momentSummaries()).single;
      expect(summary.coverStoreId, videoStore.id);
      expect(summary.coverPath, isNull);
      expect(summary.coverType, MediaType.video);

      expect(await photoFile.exists(), isFalse);
      expect(await videoFile.exists(), isFalse);
      expect(await otherFile.exists(), isTrue);
      expect((await assetRow(other))!['source'], 'app');

      expect(await repo.setting(GalleryMigration.doneKey), '1');
      expect(await repo.setting('gallery.migrated'), '1');
      expect(await migration.pendingCount(), 0);
      expect(await repo.appAssetsToMove(), isEmpty);
    });

    test('stops at the first failure and continues at the next run', () async {
      final trip = await moment('Trip');
      final (first, firstFile) = await appAsset('a.jpg', takenAt: 100);
      final (second, secondFile) = await appAsset(
        'b.mp4',
        type: MediaType.video,
        bytes: 300,
        takenAt: 200,
      );
      await tag(second, ['sunset']);
      final secondItem = await link(trip, second);
      gallery.failOnSave = 2;

      final progress = <(int, int)>[];
      final done = await migration.run(
        onProgress: (d, t) => progress.add((d, t)),
      );

      expect(done, isFalse);
      expect(progress, [(0, 2), (1, 2)]);
      expect(gallery.saves, hasLength(2));
      expect(gallery.rows, hasLength(1));

      final firstRow = (await assetRow(first))!;
      expect(firstRow['source'], 'gallery');
      expect(firstRow['store_id'], gallery.rows.single.id);
      expect(firstRow['path'], isNull);
      expect(await firstFile.exists(), isFalse);

      final untouched = (await assetRow(second))!;
      expect(untouched['source'], 'app');
      expect(untouched['store_id'], isNull);
      expect(untouched['path'], secondFile.path);
      expect(await secondFile.exists(), isTrue);
      expect(await secondFile.length(), 300);
      expect(await tagsOfAsset(second), ['sunset']);

      expect(await repo.setting(GalleryMigration.doneKey), isNull);
      expect(await migration.pendingCount(), 1);

      gallery.failOnSave = null;
      progress.clear();
      expect(
        await migration.run(onProgress: (d, t) => progress.add((d, t))),
        isTrue,
      );

      expect(progress, [(0, 1), (1, 1)]);
      expect(gallery.saves, hasLength(3));
      expect(gallery.saves.last.path, secondFile.path);
      expect(gallery.saves.last.relativePath, 'Movies/moments');
      expect(gallery.rows, hasLength(2));
      final secondStore = gallery.rows.last;
      final moved = (await assetRow(second))!;
      expect(moved['source'], 'gallery');
      expect(moved['store_id'], secondStore.id);
      expect(moved['path'], isNull);
      expect(moved['size'], 300);
      expect(await secondFile.exists(), isFalse);
      expect(await tagsOfAsset(second), ['sunset']);
      final items = await repo.mediaOfMoment(trip);
      expect([for (final m in items) m.id], [secondItem]);
      expect(items.single.storeId, secondStore.id);
      expect(await count('SELECT COUNT(*) FROM assets'), 2);
      expect(await repo.setting(GalleryMigration.doneKey), '1');
      expect(await migration.pendingCount(), 0);
    });

    test('an app file that is already gone becomes a missing item in its '
        'moment and is not pending any more', () async {
      final trip = await moment('Trip');
      final (gone, goneFile) = await appAsset('gone.jpg', takenAt: 100);
      await tag(gone, ['beach', 'lost']);
      final goneItem = await link(trip, gone);
      await repo.setCover(trip, goneItem);
      await repo.upsertGalleryAssets([galleryRow(5)]);
      final present = (await repo.assetIdOfStoreId(5))!;
      await tag(present, ['beach']);
      final presentItem = await link(trip, present);
      // Only in the capture draft: removed with its draft item.
      final (drafted, draftedFile) = await appAsset('draft.jpg', takenAt: 200);
      await link(null, drafted, draft: true);
      await goneFile.delete();
      await draftedFile.delete();
      expect(await migration.pendingCount(), 2);

      expect(await migration.run(), isTrue);

      expect(gallery.saves, isEmpty);
      final row = (await assetRow(gone))!;
      expect(row['missing_since'], isNotNull);
      expect(row['source'], 'app');
      expect(await tagsOfAsset(gone), isEmpty);
      expect(await tagsOfAsset(present), ['beach']);
      expect(await count("SELECT COUNT(*) FROM tags WHERE name = 'lost'"), 0);
      final items = await repo.mediaOfMoment(trip);
      expect([for (final m in items) m.id], [goneItem, presentItem]);
      expect(items.first.missing, isTrue);
      expect(items.last.missing, isFalse);
      expect(await repo.missingCount(trip), 1);
      expect((await repo.moment(trip))!.coverMediaId, presentItem);

      expect(await assetRow(drafted), isNull);
      expect(await repo.draftItems(), isEmpty);

      expect(await repo.appAssetsToMove(), isEmpty);
      expect(await migration.pendingCount(), 0);
      expect(await repo.setting(GalleryMigration.doneKey), '1');
    });
  });

  test('convertAppAssetToGallery merges an asset the sync already indexed for '
      'the same gallery item into the original one', () async {
    final trip = await moment('Trip');
    final (original, _) = await appAsset('a.jpg', takenAt: 100);
    await tag(original, ['beach']);
    final momentItem = await link(trip, original);

    // The sync saw the moved copy before the conversion.
    await repo.upsertGalleryAssets([galleryRow(42, album: 'moments')]);
    final indexed = (await repo.assetIdOfStoreId(42))!;
    expect(indexed, isNot(original));
    await tag(indexed, ['beach', 'sunset']);
    final draftItem = await link(null, indexed, draft: true);

    await repo.convertAppAssetToGallery(
      original,
      galleryRow(42, album: 'moments'),
    );

    expect(await count('SELECT COUNT(*) FROM assets'), 1);
    expect(await assetRow(indexed), isNull);
    expect(await repo.assetIdOfStoreId(42), original);
    final row = (await assetRow(original))!;
    expect(row['source'], 'gallery');
    expect(row['store_id'], 42);
    expect(row['path'], isNull);
    expect(row['album'], 'moments');
    expect(row['relative_path'], 'DCIM/moments/');
    expect(row['display_name'], 'IMG_42.jpg');
    expect(row['size'], 1042);

    expect(await tagsOfAsset(original), ['beach', 'sunset']);
    expect(
      await count('SELECT COUNT(*) FROM asset_tags WHERE asset_id = ?', [
        indexed,
      ]),
      0,
    );
    final items = await repo.mediaOfMoment(trip);
    expect([for (final m in items) m.id], [momentItem]);
    expect(items.single.storeId, 42);
    final draft = await repo.draftItems();
    expect([for (final m in draft) m.id], [draftItem]);
    expect(draft.single.assetId, original);
    expect(draft.single.storeId, 42);
  });

  test('momentSummaries and tagSummaries give the MediaStore id of a gallery '
      'cover', () async {
    final beach = await moment('Beach', '2026-12-08');
    final home = await moment('Home', '2026-12-07');
    await repo.upsertGalleryAssets([galleryRow(11)]);
    final galleryPhoto = (await repo.assetIdOfStoreId(11))!;
    final (appPhoto, appFile) = await appAsset('home.jpg');
    await repo.setCover(beach, await link(beach, galleryPhoto));
    await repo.setCover(home, await link(home, appPhoto));
    await tag(galleryPhoto, ['sea']);
    await tag(appPhoto, ['family']);

    final moments = {
      for (final s in await repo.momentSummaries()) s.moment.name: s,
    };
    expect(moments['Beach']!.coverStoreId, 11);
    expect(moments['Beach']!.coverPath, isNull);
    expect(moments['Beach']!.coverType, MediaType.photo);
    expect(moments['Beach']!.mediaCount, 1);
    expect(moments['Home']!.coverStoreId, isNull);
    expect(moments['Home']!.coverPath, appFile.path);
    expect(moments['Home']!.coverType, MediaType.photo);

    final tags = {for (final t in await repo.tagSummaries()) t.name: t};
    expect(tags['sea']!.coverStoreId, 11);
    expect(tags['sea']!.coverPath, isNull);
    expect(tags['sea']!.coverType, MediaType.photo);
    expect(tags['sea']!.mediaCount, 1);
    expect(tags['family']!.coverStoreId, isNull);
    expect(tags['family']!.coverPath, appFile.path);
  });
}
