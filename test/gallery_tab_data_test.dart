import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moments/data/database.dart';
import 'package:moments/data/models.dart';
import 'package:moments/data/repository.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'support/fake_gallery_channel.dart';

/// Gallery references, phase 4 (spec 022, F-29): the data behind the Home
/// Gallery tab, the tag-many sheet, the add-to-moment sheet and the viewer
/// panel, on a real SQLite database.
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
    dir = await Directory.systemTemp.createTemp('moments_gallery4_');
    db = await openMomentsDatabase(dir.path);
    repo = MomentsRepository.withDatabase(db);
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  /// Indexes gallery rows and returns their asset ids, in the given order.
  Future<List<int>> indexGallery(List<int> storeIds, {String? album}) async {
    await repo.upsertGalleryAssets([
      for (final id in storeIds)
        album == null ? galleryRow(id) : galleryRow(id, album: album),
    ]);
    return [for (final id in storeIds) (await repo.assetIdOfStoreId(id))!];
  }

  Future<int> assetOf(int storeId) async =>
      (await repo.assetIdOfStoreId(storeId))!;

  Future<void> markMissing(List<int> storeIds) => db.update('assets', {
    'missing_since': 1,
  }, where: 'store_id IN (${storeIds.join(',')})');

  /// An app-owned photo that has not moved into the gallery.
  Future<int> appAsset({required int takenAt}) {
    counter++;
    return db.insert('assets', {
      'source': 'app',
      'type': 'photo',
      'taken_at': takenAt,
      'path': '/media/app_$counter.jpg',
      'size': 10,
      'created_at': counter,
    });
  }

  Future<int> moment(
    String name, {
    String date = '2026-12-09',
    int createdAt = 1,
    bool locked = false,
  }) => db.insert('moments', {
    'name': name,
    'name_key': name.toLowerCase(),
    'moment_date': date,
    'created_at': createdAt,
    'updated_at': createdAt,
    if (locked) 'pin_hash': 'hash',
    if (locked) 'pin_salt': 'salt',
  });

  /// A moment item (or draft item with [momentId] null) for [assetId].
  Future<int> link(
    int? momentId,
    int assetId, {
    bool draft = false,
    int sortOrder = 0,
  }) async {
    counter++;
    return db.insert('media', {
      'moment_id': momentId,
      'asset_id': assetId,
      'is_draft': draft ? 1 : 0,
      'sort_order': sortOrder,
      'created_at': counter,
    });
  }

  Future<int> tagId(String name) async {
    await db.insert('tags', {
      'name': name,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    final rows = await db.query('tags', where: 'name = ?', whereArgs: [name]);
    return rows.first['id'] as int;
  }

  /// Puts [tags] on [assetId] straight in the database.
  Future<void> tag(int assetId, List<String> tags) async {
    for (final t in tags) {
      await db.insert('asset_tags', {
        'asset_id': assetId,
        'tag_id': await tagId(t),
      });
    }
  }

  Future<int> count(String sql, [List<Object?> args = const []]) async =>
      Sqflite.firstIntValue(await db.rawQuery(sql, args)) ?? 0;

  Future<List<String>> allTags() async => [
    for (final r in await db.query('tags', orderBy: 'name'))
      r['name'] as String,
  ];

  List<int?> storeIds(List<Asset> assets) => [
    for (final a in assets) a.storeId,
  ];

  group('galleryAssets', () {
    // Camera: 1, 2, 5, 6 (6 missing); WhatsApp Images: 3, 4 (4 a video).
    // A higher store id is taken later. Tagged: 1 (beach, family), 3
    // (beach), 6 (beach, missing) and an app photo (beach).
    setUp(() async {
      await repo.upsertGalleryAssets([
        galleryRow(1),
        galleryRow(2),
        galleryRow(3, album: 'WhatsApp Images'),
        galleryRow(4, type: MediaType.video, album: 'WhatsApp Images'),
        galleryRow(5),
        galleryRow(6),
      ]);
      await markMissing([6]);
      await tag(await assetOf(1), ['beach', 'family']);
      await tag(await assetOf(3), ['beach']);
      await tag(await assetOf(6), ['beach']);
      await tag(await appAsset(takenAt: 1765000000100), ['beach']);
    });

    test('lists present gallery items newest or oldest first', () async {
      expect(storeIds(await repo.galleryAssets()), [5, 4, 3, 2, 1]);
      expect(storeIds(await repo.galleryAssets(order: GalleryOrder.newest)), [
        5,
        4,
        3,
        2,
        1,
      ]);
      expect(storeIds(await repo.galleryAssets(order: GalleryOrder.oldest)), [
        1,
        2,
        3,
        4,
        5,
      ]);
      expect(
        storeIds(
          await repo.galleryAssets(album: 'Camera', order: GalleryOrder.oldest),
        ),
        [1, 2, 5],
      );
    });

    test('filters by tag, by album and to untagged items only', () async {
      expect(storeIds(await repo.galleryAssets(tag: 'beach')), [3, 1]);
      expect(
        storeIds(
          await repo.galleryAssets(tag: 'beach', order: GalleryOrder.oldest),
        ),
        [1, 3],
      );
      expect(storeIds(await repo.galleryAssets(tag: 'family')), [1]);
      expect(await repo.galleryAssets(tag: 'nothing'), isEmpty);
      expect(
        storeIds(
          await repo.galleryAssets(tag: 'beach', album: 'WhatsApp Images'),
        ),
        [3],
      );

      expect(storeIds(await repo.galleryAssets(untaggedOnly: true)), [5, 4, 2]);
      expect(
        storeIds(
          await repo.galleryAssets(
            untaggedOnly: true,
            order: GalleryOrder.oldest,
          ),
        ),
        [2, 4, 5],
      );
      expect(
        storeIds(
          await repo.galleryAssets(
            untaggedOnly: true,
            album: 'WhatsApp Images',
          ),
        ),
        [4],
      );
    });

    test('pages through the items in either order', () async {
      Future<List<int?>> page(
        int offset,
        int limit, {
        GalleryOrder order = GalleryOrder.newest,
        bool untaggedOnly = false,
      }) async => storeIds(
        await repo.galleryAssets(
          offset: offset,
          limit: limit,
          order: order,
          untaggedOnly: untaggedOnly,
        ),
      );

      expect(await page(0, 2), [5, 4]);
      expect(await page(2, 2), [3, 2]);
      expect(await page(4, 2), [1]);
      expect(await page(0, 2, order: GalleryOrder.oldest), [1, 2]);
      expect(await page(2, 2, order: GalleryOrder.oldest), [3, 4]);
      expect(await page(4, 2, order: GalleryOrder.oldest), [5]);
      expect(await page(6, 2, order: GalleryOrder.oldest), isEmpty);
      expect(await page(1, 1, untaggedOnly: true), [4]);
    });

    test('gives each item its tag count and size; missing and app items '
        'are left out', () async {
      final all = await repo.galleryAssets();
      expect(
        {for (final a in all) a.storeId: a.tagCount},
        {5: 0, 4: 0, 3: 1, 2: 0, 1: 2},
      );
      expect([for (final a in all) a.size], [1005, 1004, 1003, 1002, 1001]);
      for (final a in all) {
        expect(a.missing, isFalse);
        expect(a.path, '');
        expect(a.storeId, isNotNull);
      }
      expect(all.map((a) => a.storeId), isNot(contains(6)));

      final one = (await repo.asset(await assetOf(1)))!;
      expect(one.tagCount, 2);
      expect(one.size, 1001);
      expect(one.storeId, 1);
      final missing = (await repo.asset(await assetOf(6)))!;
      expect(missing.missing, isTrue);
      expect(missing.tagCount, 1);
      expect(await repo.asset(999999), isNull);
    });

    test('Asset.toMediaItem makes a viewer item with the negative asset id '
        'and no moment', () async {
      final video = (await repo.galleryAssets(album: 'WhatsApp Images')).first;
      expect(video.storeId, 4);

      final item = video.toMediaItem();
      expect(item.id, -video.id);
      expect(item.id, lessThan(0));
      expect(item.assetId, video.id);
      expect(item.momentId, isNull);
      expect(item.storeId, 4);
      expect(item.type, MediaType.video);
      expect(item.path, '');
      expect(item.capturedAt, 1765000000004);
      expect(item.originalName, 'VID_4.mp4');
      expect(item.missing, isFalse);

      const app = Asset(
        id: 7,
        type: MediaType.photo,
        takenAt: 55,
        path: '/media/a.jpg',
        missing: true,
      );
      final appItem = app.toMediaItem();
      expect(appItem.id, -7);
      expect(appItem.assetId, 7);
      expect(appItem.momentId, isNull);
      expect(appItem.storeId, isNull);
      expect(appItem.path, '/media/a.jpg');
      expect(appItem.capturedAt, 55);
      expect(appItem.missing, isTrue);
    });

    test('galleryCounts counts present gallery items, tagged and '
        'untagged', () async {
      final counts = await repo.galleryCounts();
      expect(counts.total, 5);
      expect(counts.tagged, 2);
      expect(counts.untagged, 3);

      await tag(await assetOf(5), ['sea', 'sun']);
      final after = await repo.galleryCounts();
      expect(after.total, 5);
      expect(after.tagged, 3);
      expect(after.untagged, 2);
    });
  });

  test('galleryCounts of an empty gallery is all zero', () async {
    await appAsset(takenAt: 1);
    final counts = await repo.galleryCounts();
    expect(counts.total, 0);
    expect(counts.tagged, 0);
    expect(counts.untagged, 0);
  });

  group('albums', () {
    test('tagAlbums counts present gallery and app items per tag, most '
        'items first, with the 4 newest as covers', () async {
      final ids = await indexGallery([1, 2, 3, 4, 5, 6, 7]);
      final app = await appAsset(takenAt: 1765000000100);
      for (final id in ids.take(6)) {
        await tag(id, ['beach']);
      }
      await tag(app, ['beach']);
      await tag(ids[0], ['family']);
      await tag(ids[1], ['family']);
      await tag(ids[6], ['sea']);
      await tag(ids[2], ['alps']);
      await tag(ids[5], ['gone']);
      await markMissing([6]);

      final albums = await repo.tagAlbums();

      expect(
        [for (final a in albums) (a.name, a.count)],
        [('beach', 6), ('family', 2), ('alps', 1), ('sea', 1)],
      );
      final beach = albums.first;
      expect(beach.covers, hasLength(4));
      expect(
        [for (final c in beach.covers) c.id],
        [app, ids[4], ids[3], ids[2]],
      );
      expect(beach.covers.first.path, isNotEmpty);
      expect(beach.covers.first.storeId, isNull);
      expect(beach.covers[1].storeId, 5);
      expect([for (final c in albums[1].covers) c.id], [ids[1], ids[0]]);
      expect([for (final c in albums[3].covers) c.storeId], [7]);
    });

    test('tagAlbums is empty without tags', () async {
      await indexGallery([1, 2]);
      expect(await repo.tagAlbums(), isEmpty);
    });

    test(
      'galleryAlbums gives up to 4 newest present items as covers',
      () async {
        await indexGallery([1, 2, 3, 5, 6, 7]);
        await indexGallery([4], album: 'WhatsApp Images');
        await markMissing([7]);
        await tag(await assetOf(5), ['sea']);

        final albums = await repo.galleryAlbums();

        expect(
          [for (final a in albums) (a.name, a.count)],
          [('Camera', 5), ('WhatsApp Images', 1)],
        );
        final camera = albums.first;
        expect(storeIds(camera.covers), [6, 5, 3, 2]);
        expect(camera.cover?.storeId, 6);
        expect(camera.covers[1].tagCount, 1);
        expect(camera.covers[0].tagCount, 0);
        final whatsApp = albums.last;
        expect(storeIds(whatsApp.covers), [4]);
        expect(whatsApp.cover?.storeId, 4);

        expect(const GalleryAlbum(name: 'Empty', count: 0).cover, isNull);
      },
    );
  });

  group('momentNamesOnDays', () {
    test(
      'gives the unlocked moment names per day, in creation order',
      () async {
        await moment('Dinner', date: '2026-12-07', createdAt: 20);
        await moment('Beach', date: '2026-12-07', createdAt: 10);
        await moment('Secret', date: '2026-12-07', createdAt: 15, locked: true);
        await moment('Home', date: '2026-12-08', createdAt: 30);
        await moment('Hidden', date: '2026-12-06', createdAt: 40, locked: true);
        await moment('Elsewhere', date: '2026-11-30', createdAt: 50);

        final names = await repo.momentNamesOnDays({
          '2026-12-07',
          '2026-12-08',
          '2026-12-06',
          '2026-12-01',
        });

        expect(names, {
          '2026-12-07': ['Beach', 'Dinner'],
          '2026-12-08': ['Home'],
        });
        expect(names.containsKey('2026-12-06'), isFalse);
        expect(names.containsKey('2026-12-01'), isFalse);
        expect(names.containsKey('2026-11-30'), isFalse);
      },
    );

    test('is empty for no days', () async {
      await moment('Beach', date: '2026-12-07');
      expect(await repo.momentNamesOnDays({}), isEmpty);
    });
  });

  group('tagging', () {
    late int a1, a2, a3, a4;

    setUp(() async {
      final ids = await indexGallery([1, 2, 3, 4]);
      a1 = ids[0];
      a2 = ids[1];
      a3 = ids[2];
      a4 = ids[3];
    });

    test('tagCountsOf tells how many of the items have each tag', () async {
      await tag(a1, ['beach', 'family']);
      await tag(a2, ['beach', 'family']);
      await tag(a3, ['beach']);
      await tag(a4, ['other']);

      final counts = await repo.tagCountsOf([a1, a2, a3]);
      expect(counts, {'beach': 3, 'family': 2});
      expect(counts.keys.toList(), ['beach', 'family']);

      expect(await repo.tagCountsOf([a3, a4]), {'beach': 1, 'other': 1});
      expect(await repo.tagCountsOf([a4]), {'other': 1});
      expect(await repo.tagCountsOf([]), isEmpty);
    });

    test('addTagToAssets normalizes the tag, creates it once and is '
        'idempotent', () async {
      final revision = repo.revision.value;
      await repo.addTagToAssets('Bali Trip', [a1, a2]);

      expect(repo.revision.value, greaterThan(revision));
      expect(await allTags(), ['bali-trip']);
      expect(await repo.tagsOfAsset(a1), ['bali-trip']);
      expect(await repo.tagsOfAsset(a2), ['bali-trip']);
      expect(await repo.tagsOfAsset(a3), isEmpty);
      expect(await repo.tagCountsOf([a1, a2, a3]), {'bali-trip': 2});

      await repo.addTagToAssets('bali-trip', [a1, a2, a3]);
      await repo.addTagToAssets('  BALI   trip ', [a1]);

      expect(await allTags(), ['bali-trip']);
      expect(await repo.tagCountsOf([a1, a2, a3]), {'bali-trip': 3});
      expect(await count('SELECT COUNT(*) FROM asset_tags'), 3);
      expect((await repo.asset(a3))!.tagCount, 1);
    });

    test('addTagToAssets ignores an empty tag and an empty list', () async {
      final revision = repo.revision.value;
      await repo.addTagToAssets(' !! ', [a1]);
      await repo.addTagToAssets('beach', []);

      expect(await allTags(), isEmpty);
      expect(await count('SELECT COUNT(*) FROM asset_tags'), 0);
      expect(repo.revision.value, revision);
    });

    test('removeTagFromAssets takes the tag off; the tag goes only when '
        'nothing uses it', () async {
      await repo.addTagToAssets('beach', [a1, a2, a3]);
      await repo.addTagToAssets('family', [a1]);

      await repo.removeTagFromAssets('beach', [a1, a2]);

      expect(await repo.tagsOfAsset(a1), ['family']);
      expect(await repo.tagsOfAsset(a2), isEmpty);
      expect(await repo.tagsOfAsset(a3), ['beach']);
      expect(await allTags(), ['beach', 'family']);

      await repo.removeTagFromAssets('beach', [a3]);

      expect(await repo.tagsOfAsset(a3), isEmpty);
      expect(await allTags(), ['family']);
      expect(await repo.tagsOfAsset(a1), ['family']);

      // Taking off a tag an item does not have changes nothing.
      await repo.removeTagFromAssets('family', [a2, a3]);
      expect(await repo.tagsOfAsset(a1), ['family']);
      expect(await allTags(), ['family']);
    });

    test('tagsOfAsset is sorted by name', () async {
      await tag(a1, ['zeta', 'alpha', 'mid']);
      expect(await repo.tagsOfAsset(a1), ['alpha', 'mid', 'zeta']);
      expect(await repo.tagsOfAsset(a2), isEmpty);
    });

    test('setAssetTags replaces the tags of a photo, normalized and without '
        'duplicates', () async {
      await tag(a1, ['old']);
      await tag(a2, ['beach']);

      await repo.setAssetTags(a1, [
        'Sunset',
        'beach',
        'sunset',
        '  ',
        'Bali Trip',
      ]);

      expect(await repo.tagsOfAsset(a1), ['bali-trip', 'beach', 'sunset']);
      expect(await repo.tagsOfAsset(a2), ['beach']);
      // "old" was only on a1.
      expect(await allTags(), ['bali-trip', 'beach', 'sunset']);
    });

    test('setAssetTags with an empty list removes every tag of the photo and '
        'deletes tags nothing else uses', () async {
      await tag(a1, ['beach', 'sunset']);
      await tag(a2, ['beach']);

      final revision = repo.revision.value;
      await repo.setAssetTags(a1, []);

      expect(repo.revision.value, greaterThan(revision));
      expect(await repo.tagsOfAsset(a1), isEmpty);
      expect((await repo.asset(a1))!.tagCount, 0);
      expect(await repo.tagsOfAsset(a2), ['beach']);
      expect(await allTags(), ['beach']);
      expect(
        storeIds(await repo.galleryAssets(untaggedOnly: true)),
        contains(1),
      );
    });

    test('recentTags gives the most recently used tags first', () async {
      await repo.addTagToAssets('first', [a1]);
      await repo.addTagToAssets('second', [a2]);
      await repo.addTagToAssets('third', [a3]);

      expect(await repo.recentTags(), ['third', 'second', 'first']);
      expect(await repo.recentTags(limit: 2), ['third', 'second']);
    });
  });

  group('moments of a photo', () {
    late int photo;

    setUp(() async {
      photo = (await indexGallery([1])).single;
    });

    test('momentsOfAsset lists unlocked moments newest first and only '
        'counts the locked ones', () async {
      final older = await moment('Older', date: '2026-12-01');
      final newest = await moment('Newest', date: '2026-12-08');
      final middle = await moment('Middle', date: '2026-12-05');
      final secret = await moment('Secret', date: '2026-12-09', locked: true);
      final hidden = await moment('Hidden', date: '2026-11-01', locked: true);
      final other = await moment('Other', date: '2026-12-09');
      for (final m in [older, newest, middle, secret, hidden]) {
        await link(m, photo);
      }
      await link(null, photo, draft: true);
      final otherPhoto = (await indexGallery([2])).single;
      await link(other, otherPhoto);

      final result = await repo.momentsOfAsset(photo);

      expect(
        [for (final m in result.moments) m.name],
        ['Newest', 'Middle', 'Older'],
      );
      expect([for (final m in result.moments) m.id], [newest, middle, older]);
      for (final m in result.moments) {
        expect(m.locked, isFalse);
      }
      expect(result.lockedCount, 2);
    });

    test('momentsOfAsset of a photo in no moment is empty', () async {
      await link(null, photo, draft: true);
      final result = await repo.momentsOfAsset(photo);
      expect(result.moments, isEmpty);
      expect(result.lockedCount, 0);
    });
  });

  group('addAssetsToMoment', () {
    Future<List<Map<String, Object?>>> items(int momentId) => db.query(
      'media',
      columns: ['id', 'asset_id', 'sort_order', 'is_draft'],
      where: 'moment_id = ?',
      whereArgs: [momentId],
      orderBy: 'sort_order, id',
    );

    test('appends with increasing sort order, skips photos already in the '
        'moment and sets the cover when there was none', () async {
      await repo.upsertGalleryAssets([
        galleryRow(1, type: MediaType.video),
        galleryRow(2),
        galleryRow(3),
      ]);
      final video = await assetOf(1);
      final p1 = await assetOf(2);
      final p2 = await assetOf(3);
      await tag(p1, ['beach']);
      final trip = await moment('Trip');
      expect((await repo.moment(trip))!.coverMediaId, isNull);

      var revision = repo.revision.value;
      expect(await repo.addAssetsToMoment(trip, [video, p1]), 2);
      expect(repo.revision.value, greaterThan(revision));

      var rows = await items(trip);
      expect([for (final r in rows) r['asset_id']], [video, p1]);
      expect([for (final r in rows) r['sort_order']], [0, 1]);
      expect([for (final r in rows) r['is_draft']], [0, 0]);
      // The first photo becomes the cover, not the video before it.
      final p1Item = rows[1]['id'] as int;
      expect((await repo.moment(trip))!.coverMediaId, p1Item);

      expect(await repo.addAssetsToMoment(trip, [p1, p2, p2]), 1);
      rows = await items(trip);
      expect([for (final r in rows) r['asset_id']], [video, p1, p2]);
      expect([for (final r in rows) r['sort_order']], [0, 1, 2]);
      expect((await repo.moment(trip))!.coverMediaId, p1Item);
      expect(
        [for (final m in await repo.mediaOfMoment(trip)) m.assetId],
        [video, p1, p2],
      );

      revision = repo.revision.value;
      expect(await repo.addAssetsToMoment(trip, [p1, video]), 0);
      expect(repo.revision.value, revision);
      expect(await repo.addAssetsToMoment(trip, []), 0);
      expect(await items(trip), hasLength(3));

      // Photos keep their tags.
      expect(await repo.tagsOfAsset(p1), ['beach']);
      expect((await repo.momentsOfAsset(p1)).moments.single.id, trip);
    });

    test('continues after the highest sort order and keeps an existing '
        'cover', () async {
      final ids = await indexGallery([1, 2, 3]);
      final trip = await moment('Trip');
      final first = await link(trip, ids[0], sortOrder: 5);
      await repo.setCover(trip, first);
      // A draft item of the same photo does not count as in the moment.
      await link(null, ids[1], draft: true);

      expect(await repo.addAssetsToMoment(trip, [ids[1], ids[2]]), 2);

      final rows = await items(trip);
      expect([for (final r in rows) r['asset_id']], ids);
      expect([for (final r in rows) r['sort_order']], [5, 6, 7]);
      expect((await repo.moment(trip))!.coverMediaId, first);
      expect(await count('SELECT COUNT(*) FROM media WHERE is_draft = 1'), 1);
    });
  });

  group('createMoment', () {
    test('finds a moment by name and date (case-insensitive) or creates '
        'it', () async {
      final revision = repo.revision.value;
      final bali = await repo.createMoment('  Bali  ', DateTime(2026, 12, 9));
      expect(repo.revision.value, greaterThan(revision));

      final created = (await repo.moment(bali))!;
      expect(created.name, 'Bali');
      expect(created.dateKey, '2026-12-09');
      expect(created.locked, isFalse);

      expect(
        await repo.createMoment('bali', DateTime(2026, 12, 9, 18, 30)),
        bali,
      );
      expect(await repo.createMoment('BALI ', DateTime(2026, 12, 9)), bali);

      final nextDay = await repo.createMoment('Bali', DateTime(2026, 12, 10));
      expect(nextDay, isNot(bali));
      expect((await repo.moment(nextDay))!.dateKey, '2026-12-10');

      final existing = await moment('Lunch', date: '2026-12-09');
      expect(await repo.createMoment('lunch', DateTime(2026, 12, 9)), existing);

      expect(await count('SELECT COUNT(*) FROM moments'), 3);
    });

    test('throws on an empty name', () async {
      await expectLater(
        repo.createMoment('', DateTime(2026, 12, 9)),
        throwsArgumentError,
      );
      await expectLater(
        repo.createMoment('   ', DateTime(2026, 12, 9)),
        throwsArgumentError,
      );
      expect(await count('SELECT COUNT(*) FROM moments'), 0);
    });
  });

  test('GalleryGroup and GalleryOrder read their setting names', () {
    expect(GalleryGroup.fromName('months'), GalleryGroup.months);
    expect(GalleryGroup.fromName('tags'), GalleryGroup.tags);
    expect(GalleryGroup.fromName('albums'), GalleryGroup.albums);
    expect(GalleryGroup.fromName(null), GalleryGroup.days);
    expect(GalleryGroup.fromName('nope'), GalleryGroup.days);
    expect(GalleryOrder.fromName('oldest'), GalleryOrder.oldest);
    expect(GalleryOrder.fromName(null), GalleryOrder.newest);
    expect(GalleryOrder.fromName('nope'), GalleryOrder.newest);
  });
}
