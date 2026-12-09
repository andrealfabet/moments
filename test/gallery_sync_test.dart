import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moments/data/database.dart';
import 'package:moments/data/gallery/gallery_channel.dart';
import 'package:moments/data/gallery/gallery_sync.dart';
import 'package:moments/data/models.dart';
import 'package:moments/data/repository.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'support/fake_gallery_channel.dart';

/// Gallery references: sync from the phone's MediaStore and handling of
/// photos deleted from the gallery (spec 022, phase 2), on a real SQLite
/// database and a fake gallery.
void main() {
  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });

  late Directory dir;
  late Database db;
  late MomentsRepository repo;
  var counter = 0;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('moments_gallery_');
    db = await openMomentsDatabase(dir.path);
    repo = MomentsRepository.withDatabase(db);
  });

  tearDown(() async {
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

  /// A gallery asset for MediaStore id [storeId] with [tags].
  Future<int> galleryAsset(int storeId, [List<String> tags = const []]) async {
    counter++;
    final id = await db.insert('assets', {
      'source': 'gallery',
      'store_id': storeId,
      'type': 'photo',
      'mime': 'image/jpeg',
      'display_name': 'IMG_$storeId.jpg',
      'album': 'Camera',
      'relative_path': 'DCIM/Camera/',
      'taken_at': 1765000000000 + storeId,
      'date_modified': 1765000000 + storeId,
      'size': 1000 + storeId,
      'created_at': counter,
    });
    await tag(id, tags);
    return id;
  }

  /// An app-owned photo (no MediaStore id) with [tags].
  Future<int> appAsset([List<String> tags = const []]) async {
    counter++;
    final id = await db.insert('assets', {
      'source': 'app',
      'type': 'photo',
      'display_name': 'APP_$counter.jpg',
      'taken_at': counter,
      'path': '${dir.path}/app_$counter.jpg',
      'created_at': counter,
    });
    await tag(id, tags);
    return id;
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

  Future<List<Map<String, Object?>>> assetsByStore(int storeId) =>
      db.query('assets', where: 'store_id = ?', whereArgs: [storeId]);

  Future<List<String>> tagNames() async => [
    for (final r in await db.query('tags', orderBy: 'name'))
      r['name'] as String,
  ];

  Future<List<String>> tagsOfAsset(int assetId) async => [
    for (final r in await db.rawQuery(
      'SELECT t.name FROM tags t JOIN asset_tags at ON at.tag_id = t.id '
      'WHERE at.asset_id = ? ORDER BY t.name',
      [assetId],
    ))
      r['name'] as String,
  ];

  group('upsertGalleryAssets', () {
    test('inserts gallery assets and updates one by store_id without '
        'duplicating it', () async {
      await repo.upsertGalleryAssets([
        galleryRow(101),
        galleryRow(102, type: MediaType.video, album: 'WhatsApp Video'),
      ]);

      expect(await count('SELECT COUNT(*) FROM assets'), 2);
      final photo = (await assetsByStore(101)).single;
      expect(photo['source'], 'gallery');
      expect(photo['store_id'], 101);
      expect(photo['type'], 'photo');
      expect(photo['mime'], 'image/jpeg');
      expect(photo['display_name'], 'IMG_101.jpg');
      expect(photo['album'], 'Camera');
      expect(photo['relative_path'], 'DCIM/Camera/');
      expect(photo['taken_at'], 1765000000101);
      expect(photo['date_modified'], 1765000101);
      expect(photo['size'], 1101);
      expect(photo['missing_since'], isNull);

      final video = (await assetsByStore(102)).single;
      expect(video['source'], 'gallery');
      expect(video['type'], 'video');
      expect(video['mime'], 'video/mp4');
      expect(video['display_name'], 'VID_102.mp4');
      expect(video['album'], 'WhatsApp Video');
      expect(video['relative_path'], 'DCIM/WhatsApp Video/');

      final photoId = photo['id'] as int;
      await tag(photoId, ['beach']);

      await repo.upsertGalleryAssets([
        galleryRow(
          101,
          name: 'IMG_101_edited.jpg',
          album: 'Edited',
          modified: 1766000000,
        ),
      ]);

      expect(await count('SELECT COUNT(*) FROM assets'), 2);
      final updated = (await assetsByStore(101)).single;
      expect(updated['id'], photoId);
      expect(updated['display_name'], 'IMG_101_edited.jpg');
      expect(updated['album'], 'Edited');
      expect(updated['relative_path'], 'DCIM/Edited/');
      expect(updated['date_modified'], 1766000000);
      expect(await tagsOfAsset(photoId), ['beach']);
    });
  });

  group('applyGalleryDeletions', () {
    test('drops gone gallery assets, keeps the ones in a moment as missing '
        'and reports the tags no other item uses', () async {
      final trip = await moment('Trip');
      final untagged = await galleryAsset(1);
      final tagged = await galleryAsset(2, ['sunset', 'beach']);
      final inMoment = await galleryAsset(3, ['concert']);
      final inDraft = await galleryAsset(4);
      final present = await galleryAsset(5, ['beach']);
      final app = await appAsset(['family']);
      final appInMoment = await appAsset(['family']);

      final missingItem = await link(trip, inMoment);
      final presentItem = await link(trip, present);
      final appItem = await link(trip, appInMoment);
      final draftItem = await link(null, inDraft, draft: true);
      await repo.setCover(trip, missingItem);
      final revision = repo.revision.value;
      final before = DateTime.now().millisecondsSinceEpoch;

      final result = await repo.applyGalleryDeletions({5});

      expect(result.count, 4);
      expect(result.isEmpty, isFalse);
      expect(result.removedTags, ['concert', 'sunset']);
      expect(repo.revision.value, greaterThan(revision));

      // Gone and in no moment: deleted with their tags.
      expect(await assetRow(untagged), isNull);
      expect(await assetRow(tagged), isNull);
      expect(
        await count(
          'SELECT COUNT(*) FROM asset_tags WHERE asset_id IN (?, ?)',
          [untagged, tagged],
        ),
        0,
      );
      expect(await tagNames(), ['beach', 'family']);
      expect(await tagsOfAsset(present), ['beach']);

      // Gone but in a moment: kept as a missing item without tags.
      final missing = (await assetRow(inMoment))!;
      expect(missing['missing_since'], isNotNull);
      expect(missing['missing_since'] as int, greaterThanOrEqualTo(before));
      expect(await tagsOfAsset(inMoment), isEmpty);
      expect(
        await count('SELECT COUNT(*) FROM media WHERE id = ?', [missingItem]),
        1,
      );
      final items = await repo.mediaOfMoment(trip);
      expect(
        [for (final m in items) m.id],
        [missingItem, presentItem, appItem],
      );
      final missingMedia = items.first;
      expect(missingMedia.missing, isTrue);
      expect(missingMedia.assetId, inMoment);
      expect(missingMedia.storeId, 3);
      expect(missingMedia.originalName, 'IMG_3.jpg');
      expect(missingMedia.capturedAt, 1765000000003);
      expect(items[1].missing, isFalse);
      expect(items[2].missing, isFalse);
      expect(await repo.missingCount(trip), 1);
      expect((await repo.moment(trip))!.coverMediaId, presentItem);

      // Gone and only in the draft: the draft item goes with it.
      expect(
        await count('SELECT COUNT(*) FROM media WHERE id = ?', [draftItem]),
        0,
      );
      expect(await repo.draftItems(), isEmpty);
      expect(await assetRow(inDraft), isNull);

      // App-owned assets are never touched.
      expect(await assetRow(app), isNotNull);
      expect(await assetRow(appInMoment), isNotNull);
      expect(await tagsOfAsset(app), ['family']);
      expect(await tagsOfAsset(appInMoment), ['family']);
      expect((await assetRow(present))!['missing_since'], isNull);

      // A missing asset is not reported again.
      final again = await repo.applyGalleryDeletions({5});
      expect(again.count, 0);
      expect(again.isEmpty, isTrue);
      expect(again.removedTags, isEmpty);
      expect(await repo.missingCount(trip), 1);
      expect(await assetRow(inMoment), isNotNull);
    });

    test('nothing changes when every gallery asset is present', () async {
      final trip = await moment('Trip');
      final a = await galleryAsset(1, ['beach']);
      final b = await galleryAsset(2);
      await link(trip, a);

      final result = await repo.applyGalleryDeletions({1, 2, 3});

      expect(result.isEmpty, isTrue);
      expect(result.count, 0);
      expect(result.removedTags, isEmpty);
      expect(await assetRow(a), isNotNull);
      expect(await assetRow(b), isNotNull);
      expect(await tagsOfAsset(a), ['beach']);
      expect(await repo.missingCount(trip), 0);
    });
  });

  test('a missing asset that comes back from the trash is no longer '
      'missing, stays in its moment and gets no tags back', () async {
    final trip = await moment('Trip');
    final asset = await galleryAsset(7, ['sunset']);
    final item = await link(trip, asset);

    await repo.applyGalleryDeletions({});
    expect(await repo.missingCount(trip), 1);
    expect((await repo.mediaOfMoment(trip)).single.missing, isTrue);

    await repo.upsertGalleryAssets([galleryRow(7)]);

    final row = (await assetsByStore(7)).single;
    expect(row['id'], asset);
    expect(row['missing_since'], isNull);
    final items = await repo.mediaOfMoment(trip);
    expect([for (final m in items) m.id], [item]);
    expect(items.single.missing, isFalse);
    expect(await repo.missingCount(trip), 0);
    expect(await tagsOfAsset(asset), isEmpty);
    expect(await tagNames(), isEmpty);
  });

  group('GallerySync', () {
    late FakeGalleryChannel gallery;
    late GallerySync sync;

    setUp(() {
      gallery = FakeGalleryChannel();
      sync = GallerySync(repo, gallery);
    });

    tearDown(() async {
      sync.stop();
      await gallery.close();
    });

    test('without access nothing is scanned', () async {
      gallery.access = GalleryAccess.none;
      for (var id = 1; id <= 3; id++) {
        gallery.put(galleryRow(id));
      }

      await sync.sync();

      expect(gallery.scans, isEmpty);
      expect(gallery.allIdsCalls, 0);
      expect(await count('SELECT COUNT(*) FROM assets'), 0);
      expect(await repo.setting('gallery.last_sync_at'), isNull);
      expect(sync.lastDeletion.value, isNull);
    });

    test('the first sync scans the whole gallery page by page', () async {
      // More rows than one page holds, whatever the page size is.
      const total = 1201;
      for (var id = 1; id <= total; id++) {
        gallery.put(galleryRow(id));
      }

      await sync.sync();

      final scans = gallery.scans;
      expect(scans.length, greaterThanOrEqualTo(2));
      expect(scans.first.limit, lessThan(total));
      expect(scans.first.afterId, 0);
      for (final s in scans) {
        expect(s.sinceGeneration, isNull);
        expect(s.sinceModified, isNull);
      }
      // Ids are 1..total, so each page starts after the last id of the
      // previous one.
      for (var i = 1; i < scans.length; i++) {
        final previous = scans[i - 1];
        final lastId = previous.afterId + previous.limit;
        expect(scans[i].afterId, lastId < total ? lastId : total);
      }
      expect(
        await count("SELECT COUNT(*) FROM assets WHERE source = 'gallery'"),
        total,
      );
      expect(
        await count(
          'SELECT COUNT(DISTINCT store_id) FROM assets '
          'WHERE store_id BETWEEN 1 AND ?',
          [total],
        ),
        total,
      );
      expect(
        await repo.setting('gallery.last_generation'),
        '${gallery.currentGeneration}',
      );
      expect(await repo.setting('gallery.last_sync_at'), isNotNull);
      expect(sync.lastDeletion.value, isNull);
    });

    test('the next sync only scans what changed since the last '
        'generation', () async {
      gallery.put(galleryRow(1));
      gallery.put(galleryRow(2));
      await sync.sync();
      final firstGeneration = gallery.currentGeneration;
      expect(await repo.setting('gallery.last_generation'), '$firstGeneration');

      gallery.put(
        galleryRow(2, name: 'IMG_2_edited.jpg', modified: 1766000000),
      );
      gallery.put(galleryRow(3));
      gallery.scans.clear();

      await sync.sync();

      expect(gallery.scans, isNotEmpty);
      expect(gallery.scans.first.sinceGeneration, firstGeneration);
      expect(gallery.scans.first.afterId, 0);
      expect(await count('SELECT COUNT(*) FROM assets'), 3);
      expect(
        (await assetsByStore(2)).single['display_name'],
        'IMG_2_edited.jpg',
      );
      expect((await assetsByStore(3)).single['source'], 'gallery');
      expect(
        await repo.setting('gallery.last_generation'),
        '${gallery.currentGeneration}',
      );
    });

    test('without a MediaStore generation the next sync scans by date '
        'modified', () async {
      gallery.hasGeneration = false;
      gallery.put(galleryRow(1));
      final before = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await sync.sync();
      final after = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      expect(await repo.setting('gallery.last_sync_at'), isNotNull);

      gallery.put(galleryRow(2, modified: after + 60));
      gallery.scans.clear();

      await sync.sync();

      expect(gallery.scans, isNotEmpty);
      final scan = gallery.scans.first;
      expect(scan.sinceGeneration, isNull);
      expect(scan.sinceModified, isNotNull);
      expect(scan.sinceModified!, inInclusiveRange(before - 2, after + 1));
      expect(await count('SELECT COUNT(*) FROM assets'), 2);
      expect((await assetsByStore(2)).single['source'], 'gallery');
    });

    test('with full access a sync applies deletions and sets '
        'lastDeletion', () async {
      final trip = await moment('Trip');
      for (var id = 1; id <= 3; id++) {
        gallery.put(galleryRow(id));
      }
      await sync.sync();
      expect(sync.lastDeletion.value, isNull);
      final inMoment = (await assetsByStore(1)).single['id'] as int;
      final tagged = (await assetsByStore(2)).single['id'] as int;
      await link(trip, inMoment);
      await tag(tagged, ['sunset']);

      gallery.remove(1);
      gallery.remove(2);
      await sync.sync();

      expect(gallery.allIdsCalls, greaterThanOrEqualTo(1));
      final deletion = sync.lastDeletion.value;
      expect(deletion, isNotNull);
      expect(deletion!.count, 2);
      expect(deletion.removedTags, ['sunset']);
      expect(await assetRow(tagged), isNull);
      expect((await assetRow(inMoment))!['missing_since'], isNotNull);
      expect(await repo.missingCount(trip), 1);
      expect(await assetsByStore(3), hasLength(1));
      expect(await tagNames(), isEmpty);
    });

    test('a sync that removes nothing leaves lastDeletion alone', () async {
      gallery.put(galleryRow(1));
      await sync.sync();
      gallery.put(galleryRow(2));
      await sync.sync();

      expect(sync.lastDeletion.value, isNull);
      expect(await count('SELECT COUNT(*) FROM assets'), 2);
    });

    test('with partial access vanished rows keep their asset and '
        'tags', () async {
      gallery.access = GalleryAccess.partial;
      gallery.put(galleryRow(1));
      gallery.put(galleryRow(2));
      await sync.sync();
      final asset = (await assetsByStore(2)).single['id'] as int;
      await tag(asset, ['sunset']);

      gallery.remove(2);
      await sync.sync();

      expect(gallery.allIdsCalls, 0);
      expect(sync.lastDeletion.value, isNull);
      final row = (await assetRow(asset))!;
      expect(row['missing_since'], isNull);
      expect(await tagsOfAsset(asset), ['sunset']);
      expect(await tagNames(), ['sunset']);
    });

    test('syncs started together do not duplicate assets', () async {
      for (var id = 1; id <= 20; id++) {
        gallery.put(galleryRow(id));
      }

      await Future.wait([sync.sync(), sync.sync(), sync.sync()]);

      expect(await count('SELECT COUNT(*) FROM assets'), 20);
      expect(await count('SELECT COUNT(DISTINCT store_id) FROM assets'), 20);
    });
  });
}
