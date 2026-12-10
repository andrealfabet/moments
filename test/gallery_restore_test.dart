import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moments/data/database.dart';
import 'package:moments/data/gallery/gallery_channel.dart';
import 'package:moments/data/models.dart';
import 'package:moments/data/repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'support/fake_gallery_channel.dart';

/// Gallery references, phase 6 (spec 022, F-29): a restore links every
/// backed-up gallery item to the same photo on this phone, keeps the others
/// as missing items and a later gallery sync re-links them. Runs on real
/// SQLite databases: the phone's and, as the "backup", a second one.
///
/// Not covered: restoring app files (voice notes, custom stickers, photos
/// still in the app folder). [MomentsRepository.importBackup] moves them into
/// the repository's media and sticker folders, which
/// [MomentsRepository.withDatabase] does not set. The backups below hold
/// gallery items only (with an empty staging folder), or — for the v7
/// backup — a file identical to one already on the phone, which is linked
/// instead of moved.
void main() {
  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });

  late Directory root;
  late Directory staging;
  late Database db; // The phone.
  late Database backup; // The backup's database (v8).
  late MomentsRepository repo;
  var counter = 0;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('moments_restore_');
    staging = await Directory(p.join(root.path, 'staging')).create();
    final phoneDir = await Directory(p.join(root.path, 'phone')).create();
    final backupDir = await Directory(p.join(root.path, 'backup')).create();
    db = await openMomentsDatabase(phoneDir.path);
    backup = await openMomentsDatabase(backupDir.path);
    repo = MomentsRepository.withDatabase(db);
  });

  tearDown(() async {
    await backup.close();
    await db.close();
    await root.delete(recursive: true);
  });

  // ------------------------------------------------------------- building

  /// A gallery row as MediaStore reports it, with this name and size.
  GalleryRow row(
    int storeId,
    String name,
    int size, {
    int takenAt = 1765000000000,
    String relativePath = 'DCIM/Camera/',
  }) => GalleryRow(
    id: storeId,
    type: MediaType.photo,
    takenAt: takenAt,
    modified: takenAt ~/ 1000,
    size: size,
    mime: 'image/jpeg',
    name: name,
    album: relativePath.split('/').where((s) => s.isNotEmpty).last,
    relativePath: relativePath,
  );

  Future<int> addMoment(
    Database d,
    String name, {
    String date = '2026-12-09',
  }) => d.insert('moments', {
    'name': name,
    'name_key': name.toLowerCase(),
    'moment_date': date,
    'created_at': 1,
    'updated_at': 1,
  });

  /// A gallery asset as a backup stores it (or the phone's index, with
  /// [missingSince]).
  Future<int> addGalleryAsset(
    Database d, {
    int? storeId,
    required String? name,
    required int? size,
    int takenAt = 1765000000000,
    int? missingSince,
  }) {
    counter++;
    return d.insert('assets', {
      'source': 'gallery',
      'store_id': storeId,
      'type': 'photo',
      'mime': 'image/jpeg',
      'display_name': name,
      'album': 'Camera',
      'relative_path': 'DCIM/Camera/',
      'taken_at': takenAt,
      'date_modified': takenAt ~/ 1000,
      'size': size,
      'missing_since': missingSince,
      'created_at': counter,
    });
  }

  /// A moment item (draft item with [momentId] null) for [assetId].
  Future<int> addItem(
    Database d,
    int? momentId,
    int assetId, {
    int sortOrder = 0,
  }) {
    counter++;
    return d.insert('media', {
      'moment_id': momentId,
      'asset_id': assetId,
      'is_draft': momentId == null ? 1 : 0,
      'sort_order': sortOrder,
      'created_at': counter,
    });
  }

  Future<void> addTags(Database d, int assetId, List<String> names) async {
    for (final name in names) {
      await d.insert('tags', {
        'name': name,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      final tag = (await d.query(
        'tags',
        where: 'name = ?',
        whereArgs: [name],
      )).single;
      await d.insert('asset_tags', {'asset_id': assetId, 'tag_id': tag['id']});
    }
  }

  /// A diary page with one photo element per moment item in [mediaIds].
  String page(List<int> mediaIds) => jsonEncode({
    'v': 1,
    'elements': [
      for (final (i, id) in mediaIds.indexed)
        {'id': 'e$i', 'type': 'photo', 'mediaId': id, 'y': 0.1 + i},
    ],
  });

  Future<void> setPage(
    Database d,
    int momentId,
    List<int> mediaIds, {
    int? cover,
  }) => d.update(
    'moments',
    {'notes': page(mediaIds), 'cover_media_id': cover},
    where: 'id = ?',
    whereArgs: [momentId],
  );

  Future<ImportResult> restore({bool replace = false}) => repo.importBackup(
    source: backup,
    stagingDir: staging.path,
    replace: replace,
  );

  // ------------------------------------------------------------ reading

  Future<int> count(String sql, [List<Object?> args = const []]) async =>
      Sqflite.firstIntValue(await db.rawQuery(sql, args)) ?? 0;

  Future<Map<String, Object?>> momentRow(String name) async =>
      (await db.query('moments', where: 'name = ?', whereArgs: [name])).single;

  Future<List<String>> momentNames() async => [
    for (final r in await db.query('moments', orderBy: 'name'))
      r['name'] as String,
  ];

  Future<List<Map<String, Object?>>> itemsOf(String moment) async => db.query(
    'media',
    where: 'moment_id = ?',
    whereArgs: [(await momentRow(moment))['id']],
    orderBy: 'sort_order, id',
  );

  /// The asset of the only item of [moment].
  Future<int> onlyAssetOf(String moment) async =>
      (await itemsOf(moment)).single['asset_id'] as int;

  Future<Map<String, Object?>?> assetRow(int id) async {
    final rows = await db.query('assets', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : rows.single;
  }

  Future<List<String>> tagsOf(int assetId) async => [
    for (final r in await db.rawQuery(
      'SELECT t.name FROM asset_tags x JOIN tags t ON t.id = x.tag_id '
      'WHERE x.asset_id = ? ORDER BY t.name',
      [assetId],
    ))
      r['name'] as String,
  ];

  Future<List<String>> allTags() async => [
    for (final r in await db.query('tags', orderBy: 'name'))
      r['name'] as String,
  ];

  List<int> pageMediaIds(Object? json) => [
    for (final e in (jsonDecode(json! as String) as Map)['elements'] as List)
      (e as Map)['mediaId'] as int,
  ];

  Future<int> missingCount() =>
      count('SELECT COUNT(*) FROM assets WHERE missing_since IS NOT NULL');

  // -------------------------------------------------------------- tests

  group('importBackup links gallery items', () {
    test('a photo that is on the phone (same MediaStore id, name and size) '
        'is linked: no new asset, tags merged, item and diary page point '
        'at it', () async {
      await repo.upsertGalleryAssets([galleryRow(7), galleryRow(8)]);
      final phoneAsset = (await repo.assetIdOfStoreId(7))!;
      await addTags(db, phoneAsset, ['family']);

      final src = await addGalleryAsset(
        backup,
        storeId: 7,
        name: 'IMG_7.jpg',
        size: 1007,
        takenAt: 1765000000007,
      );
      await addTags(backup, src, ['beach', 'family']);
      final bali = await addMoment(backup, 'Bali');
      final item = await addItem(backup, bali, src);
      await setPage(backup, bali, [item], cover: item);

      final result = await restore();

      expect(await count('SELECT COUNT(*) FROM assets'), 2);
      expect(await missingCount(), 0);
      expect(await tagsOf(phoneAsset), ['beach', 'family']);
      expect(await allTags(), ['beach', 'family']);
      final items = await itemsOf('Bali');
      expect(items, hasLength(1));
      expect(items.single['asset_id'], phoneAsset);
      final moment = await momentRow('Bali');
      expect(moment['cover_media_id'], items.single['id']);
      expect(pageMediaIds(moment['notes']), [items.single['id']]);

      expect(result.galleryItems, 1);
      expect(result.galleryFound, 1);
      expect(result.galleryMissing, 0);
      expect(result.moments, 1);
      expect(result.items, 1);
      expect(result.addedMoments, 1);
      expect(result.addedItems, 1);
      expect(result.tags, 2);
      expect(result.pages, 1);
    });

    test('a joined moment that already has the photo keeps its one item; '
        'the diary page points at it', () async {
      await repo.upsertGalleryAssets([galleryRow(7)]);
      final phoneAsset = (await repo.assetIdOfStoreId(7))!;
      final phoneBali = await addMoment(db, 'Bali');
      final kept = await addItem(db, phoneBali, phoneAsset);
      await db.update(
        'moments',
        {'cover_media_id': kept},
        where: 'id = ?',
        whereArgs: [phoneBali],
      );

      final src = await addGalleryAsset(
        backup,
        storeId: 7,
        name: 'IMG_7.jpg',
        size: 1007,
        takenAt: 1765000000007,
      );
      final bali = await addMoment(backup, 'Bali');
      final item = await addItem(backup, bali, src);
      await setPage(backup, bali, [item], cover: item);

      final result = await restore();

      expect(await momentNames(), ['Bali']);
      expect([for (final i in await itemsOf('Bali')) i['id']], [kept]);
      final moment = await momentRow('Bali');
      expect(moment['cover_media_id'], kept);
      expect(pageMediaIds(moment['notes']), [kept]);
      expect(result.addedMoments, 0);
      expect(result.addedItems, 0);
      expect(result.galleryFound, 1);
    });

    test('match order: MediaStore id + name + size, else name + size + date '
        'taken, else name + size; a different size or name, or no name, is '
        'not linked', () async {
      // Two phone photos named A.jpg with the same size: 10 is indexed
      // first, so the plain name + size rule would pick it.
      await repo.upsertGalleryAssets([
        row(10, 'A.jpg', 500, takenAt: 1000),
        row(11, 'A.jpg', 500, takenAt: 2000),
        row(12, 'B.jpg', 600, takenAt: 3000),
        row(13, 'C.jpg', 700, takenAt: 4000),
      ]);
      final a10 = (await repo.assetIdOfStoreId(10))!;
      final a11 = (await repo.assetIdOfStoreId(11))!;
      final a12 = (await repo.assetIdOfStoreId(12))!;

      Future<void> backedUp(
        String moment, {
        required int storeId,
        required String? name,
        required int size,
        required int takenAt,
      }) async {
        final asset = await addGalleryAsset(
          backup,
          storeId: storeId,
          name: name,
          size: size,
          takenAt: takenAt,
        );
        await addItem(backup, await addMoment(backup, moment), asset);
      }

      // Same MediaStore id wins over the date taken (which matches 10).
      await backedUp(
        'StoreId',
        storeId: 11,
        name: 'A.jpg',
        size: 500,
        takenAt: 1000,
      );
      // Another MediaStore id: name + size + date taken → 11, not 10.
      await backedUp(
        'TakenAt',
        storeId: 99,
        name: 'A.jpg',
        size: 500,
        takenAt: 2000,
      );
      // Another MediaStore id and date taken: name + size → 12.
      await backedUp(
        'NameSize',
        storeId: 98,
        name: 'B.jpg',
        size: 600,
        takenAt: 9999,
      );
      // Same MediaStore id, name and date taken, other size → missing.
      await backedUp(
        'OtherSize',
        storeId: 13,
        name: 'C.jpg',
        size: 701,
        takenAt: 4000,
      );
      // Same MediaStore id, size and date taken, other name → missing.
      await backedUp(
        'OtherName',
        storeId: 12,
        name: 'Z.jpg',
        size: 600,
        takenAt: 3000,
      );
      // No name → cannot be matched → missing. (Its own MediaStore id: a
      // backup, like the phone, has each id once.)
      await backedUp(
        'NoName',
        storeId: 14,
        name: null,
        size: 600,
        takenAt: 3000,
      );

      final result = await restore();

      expect(await onlyAssetOf('StoreId'), a11);
      expect(await onlyAssetOf('TakenAt'), a11);
      expect(await onlyAssetOf('NameSize'), a12);
      for (final moment in ['OtherSize', 'OtherName', 'NoName']) {
        final asset = (await assetRow(await onlyAssetOf(moment)))!;
        expect(asset['store_id'], isNull, reason: moment);
        expect(asset['missing_since'], isNotNull, reason: moment);
      }
      expect(await onlyAssetOf('OtherSize'), isNot(a10));
      expect(await count('SELECT COUNT(*) FROM assets'), 4 + 3);
      expect(await missingCount(), 3);
      expect(result.galleryItems, 6);
      expect(result.galleryFound, 3);
      expect(result.galleryMissing, 3);
    });

    test('a photo not on the phone becomes a missing gallery asset that '
        'keeps its tags, moment link and diary page; counts', () async {
      await repo.upsertGalleryAssets([galleryRow(8), galleryRow(9)]);

      final lost = await backup.insert('assets', {
        'source': 'gallery',
        'store_id': 5,
        'type': 'photo',
        'mime': 'image/jpeg',
        'display_name': 'IMG_5.jpg',
        'album': 'Camera',
        'relative_path': 'DCIM/Camera/',
        'taken_at': 1765000000123,
        'date_modified': 1765000000,
        'size': 4321,
        'created_at': 1,
      });
      await addTags(backup, lost, ['beach', 'sunset']);
      final found8 = await addGalleryAsset(
        backup,
        storeId: 8,
        name: 'IMG_8.jpg',
        size: 1008,
      );
      await addTags(backup, found8, ['family']);
      final found9 = await addGalleryAsset(
        backup,
        storeId: 9,
        name: 'IMG_9.jpg',
        size: 1009,
      );
      final bali = await addMoment(backup, 'Bali');
      final lostItem = await addItem(backup, bali, lost);
      final foundItem = await addItem(backup, bali, found8, sortOrder: 1);
      await setPage(backup, bali, [lostItem, foundItem], cover: lostItem);
      await addItem(backup, await addMoment(backup, 'Home'), found9);

      final result = await restore();

      final items = await itemsOf('Bali');
      expect(items, hasLength(2));
      final missingId = items[0]['asset_id'] as int;
      expect(items[1]['asset_id'], await repo.assetIdOfStoreId(8));
      final missing = (await assetRow(missingId))!;
      expect(missing['source'], 'gallery');
      expect(missing['store_id'], isNull);
      expect(missing['missing_since'], isNotNull);
      expect(missing['type'], 'photo');
      expect(missing['mime'], 'image/jpeg');
      expect(missing['display_name'], 'IMG_5.jpg');
      expect(missing['size'], 4321);
      expect(missing['taken_at'], 1765000000123);
      expect(missing['album'], 'Camera');
      expect(missing['relative_path'], 'DCIM/Camera/');
      expect(await tagsOf(missingId), ['beach', 'sunset']);
      expect(await tagsOf((await repo.assetIdOfStoreId(8))!), ['family']);
      final moment = await momentRow('Bali');
      expect(moment['cover_media_id'], items[0]['id']);
      expect(pageMediaIds(moment['notes']), [items[0]['id'], items[1]['id']]);
      expect(await onlyAssetOf('Home'), await repo.assetIdOfStoreId(9));
      expect(await missingCount(), 1);
      expect(await count('SELECT COUNT(*) FROM assets'), 3);

      expect(result.moments, 2);
      expect(result.items, 3);
      expect(result.addedMoments, 2);
      expect(result.addedItems, 3);
      expect(result.tags, 3);
      expect(result.pages, 1);
      expect(result.galleryItems, 3);
      expect(result.galleryFound, 2);
      expect(result.galleryMissing, 1);
    });
  });

  group('a later gallery sync re-links restored items', () {
    test('a photo with the same name + size replaces the missing item: '
        'moment item, tags, cover and diary page now use it', () async {
      final src = await addGalleryAsset(
        backup,
        storeId: 77,
        name: 'IMG_1.jpg',
        size: 1234,
        takenAt: 5000,
      );
      await addTags(backup, src, ['beach']);
      final other = await addGalleryAsset(
        backup,
        storeId: 78,
        name: 'IMG_2.jpg',
        size: 99,
      );
      final bali = await addMoment(backup, 'Bali');
      final item = await addItem(backup, bali, src);
      final otherItem = await addItem(backup, bali, other, sortOrder: 1);
      await setPage(backup, bali, [item, otherItem], cover: item);
      await restore();

      final before = await itemsOf('Bali');
      final restoredId = before[0]['asset_id'] as int;
      final otherId = before[1]['asset_id'] as int;
      expect(await missingCount(), 2);

      // Same name, other size; other name, same size: not linked.
      await repo.upsertGalleryAssets([
        row(40, 'IMG_1.jpg', 1235),
        row(41, 'IMG_3.jpg', 1234),
      ]);
      expect(await missingCount(), 2);
      expect((await itemsOf('Bali'))[0]['asset_id'], restoredId);

      // Back in the gallery (e.g. from the cloud backup) with a new
      // MediaStore id and another date taken: linked by name + size.
      await repo.upsertGalleryAssets([
        row(42, 'IMG_1.jpg', 1234, takenAt: 6000),
      ]);
      final gallery = (await repo.assetIdOfStoreId(42))!;

      expect(await assetRow(restoredId), isNull);
      expect((await assetRow(gallery))!['missing_since'], isNull);
      expect(await tagsOf(gallery), ['beach']);
      final after = await itemsOf('Bali');
      expect(
        [for (final i in after) i['id']],
        [for (final i in before) i['id']],
      );
      expect([for (final i in after) i['asset_id']], [gallery, otherId]);
      final moment = await momentRow('Bali');
      expect(moment['cover_media_id'], before[0]['id']);
      expect(pageMediaIds(moment['notes']), [before[0]['id'], before[1]['id']]);
      expect(await missingCount(), 1);
      expect(await assetRow(otherId), isNotNull);
    });

    test('a moment that already has that gallery photo drops the duplicate '
        'link; its diary page and cover point at the kept item', () async {
      // The phone's photo 7 is in Bali but missing (deleted from the
      // gallery) while the backup is restored, so the restore cannot link to
      // it and adds a missing item to the joined moment.
      await repo.upsertGalleryAssets([galleryRow(7)]);
      final gallery = (await repo.assetIdOfStoreId(7))!;
      await db.update(
        'assets',
        {'missing_since': 1},
        where: 'id = ?',
        whereArgs: [gallery],
      );
      final phoneBali = await addMoment(db, 'Bali');
      final kept = await addItem(db, phoneBali, gallery);

      final src = await addGalleryAsset(
        backup,
        storeId: 3,
        name: 'IMG_7.jpg',
        size: 1007,
      );
      await addTags(backup, src, ['beach']);
      final bali = await addMoment(backup, 'Bali');
      final item = await addItem(backup, bali, src);
      await setPage(backup, bali, [item], cover: item);

      final result = await restore();
      expect(result.galleryFound, 0);
      final restoredItems = await itemsOf('Bali');
      expect(restoredItems, hasLength(2));
      final dup = restoredItems[1]['id'] as int;
      final restoredId = restoredItems[1]['asset_id'] as int;
      expect(restoredId, isNot(gallery));
      expect((await momentRow('Bali'))['cover_media_id'], dup);
      expect(pageMediaIds((await momentRow('Bali'))['notes']), [dup]);

      // Photo 7 is back in the gallery.
      await repo.upsertGalleryAssets([galleryRow(7)]);

      expect(await assetRow(restoredId), isNull);
      expect((await assetRow(gallery))!['missing_since'], isNull);
      expect(await tagsOf(gallery), ['beach']);
      expect([for (final i in await itemsOf('Bali')) i['id']], [kept]);
      expect(await count('SELECT COUNT(*) FROM media WHERE id = ?', [dup]), 0);
      final moment = await momentRow('Bali');
      expect(moment['cover_media_id'], kept);
      expect(pageMediaIds(moment['notes']), [kept]);
      expect(await missingCount(), 0);
    });
  });

  group('replace', () {
    test('removes the phone\'s moments, items, tags, voice notes, stickers '
        'and app files first', () async {
      Future<String> file(String name) async {
        final f = File(p.join(root.path, 'phone', name));
        await f.writeAsBytes([1, 2, 3]);
        return f.path;
      }

      await repo.upsertGalleryAssets([galleryRow(7)]);
      final gallery = (await repo.assetIdOfStoreId(7))!;
      await addTags(db, gallery, ['old']);
      final home = await addMoment(db, 'Home');
      await addItem(db, home, gallery);
      final appPath = await file('app.jpg');
      final appAsset = await db.insert('assets', {
        'source': 'app',
        'type': 'photo',
        'taken_at': 1,
        'path': appPath,
        'size': 3,
        'created_at': 1,
      });
      await addItem(db, home, appAsset, sortOrder: 1);
      final voicePath = await file('voice.m4a');
      await db.insert('voice_notes', {
        'moment_id': home,
        'path': voicePath,
        'duration_ms': 1000,
        'waveform': '[]',
        'created_at': 1,
      });
      final stickerPath = await file('sticker.png');
      await db.insert('stickers', {'path': stickerPath, 'created_at': 1});

      final src = await addGalleryAsset(
        backup,
        storeId: 50,
        name: 'X.jpg',
        size: 55,
      );
      await addTags(backup, src, ['beach']);
      await addItem(backup, await addMoment(backup, 'Bali'), src);

      final result = await restore(replace: true);

      expect(await momentNames(), ['Bali']);
      expect(await allTags(), ['beach']);
      expect(await count('SELECT COUNT(*) FROM media'), 1);
      expect(await count('SELECT COUNT(*) FROM voice_notes'), 0);
      expect(await count('SELECT COUNT(*) FROM stickers'), 0);
      expect(
        await count("SELECT COUNT(*) FROM assets WHERE source = 'app'"),
        0,
      );
      expect(await File(appPath).exists(), isFalse);
      expect(await File(voicePath).exists(), isFalse);
      expect(await File(stickerPath).exists(), isFalse);
      final restored = (await assetRow(await onlyAssetOf('Bali')))!;
      expect(restored['display_name'], 'X.jpg');
      expect(restored['missing_since'], isNotNull);
      expect(await tagsOf(restored['id'] as int), ['beach']);
      expect(result.addedMoments, 1);
      expect(result.galleryItems, 1);
      expect(result.galleryFound, 0);
    });

    test(
      'keeps the phone\'s gallery index and links to photos on the phone',
      () async {
        await repo.upsertGalleryAssets([galleryRow(7), galleryRow(8)]);
        final src = await addGalleryAsset(
          backup,
          storeId: 7,
          name: 'IMG_7.jpg',
          size: 1007,
          takenAt: 1765000000007,
        );
        await addItem(backup, await addMoment(backup, 'Bali'), src);

        final result = await restore(replace: true);

        expect(result.galleryFound, 1);
        expect(await onlyAssetOf('Bali'), await repo.assetIdOfStoreId(7));
        expect(await repo.assetIdOfStoreId(8), isNotNull);
      },
    );
  });

  group('v7 backup', () {
    /// A backup database with the schema of the app before spec 022 (v7):
    /// one media row per file, tags on media rows, an Unsorted moment.
    Future<Database> createV7() async {
      final dir = await Directory(p.join(root.path, 'backup_v7')).create();
      final old = await databaseFactory.openDatabase(
        p.join(dir.path, 'moments.db'),
      );
      await old.execute('''
        CREATE TABLE moments (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          name_key TEXT NOT NULL,
          moment_date TEXT NOT NULL,
          notes TEXT,
          cover_media_id INTEGER,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          notes_text TEXT,
          note_color TEXT,
          pin_hash TEXT,
          pin_salt TEXT,
          lock_fails INTEGER NOT NULL DEFAULT 0,
          lock_first_fail_at INTEGER,
          lock_level INTEGER NOT NULL DEFAULT 0,
          lock_until INTEGER,
          is_unsorted INTEGER NOT NULL DEFAULT 0,
          UNIQUE (name_key, moment_date)
        )''');
      await old.execute('''
        CREATE TABLE media (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          moment_id INTEGER REFERENCES moments(id) ON DELETE CASCADE,
          type TEXT NOT NULL,
          path TEXT NOT NULL,
          original_name TEXT,
          captured_at INTEGER NOT NULL,
          created_at INTEGER NOT NULL,
          is_draft INTEGER NOT NULL DEFAULT 0,
          sort_order INTEGER NOT NULL DEFAULT 0
        )''');
      await old.execute('''
        CREATE TABLE tags (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL UNIQUE
        )''');
      await old.execute('''
        CREATE TABLE media_tags (
          media_id INTEGER NOT NULL REFERENCES media(id) ON DELETE CASCADE,
          tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
          PRIMARY KEY (media_id, tag_id)
        )''');
      await old.execute('''
        CREATE TABLE stickers (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          path TEXT NOT NULL,
          created_at INTEGER NOT NULL
        )''');
      await old.execute('''
        CREATE TABLE voice_notes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          moment_id INTEGER NOT NULL REFERENCES moments(id) ON DELETE CASCADE,
          path TEXT NOT NULL,
          duration_ms INTEGER NOT NULL,
          waveform TEXT NOT NULL,
          created_at INTEGER NOT NULL
        )''');
      await old.execute('''
        CREATE TABLE settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )''');
      await old.setVersion(7);
      return old;
    }

    test(
      'merge restore still works: a file identical to one on the phone '
      'is linked, Unsorted is dissolved, unstaged files are dropped',
      () async {
        // The phone has the same photo in its app folder.
        final phoneFile = File(p.join(root.path, 'phone', 'p.jpg'));
        await phoneFile.writeAsBytes([1, 2, 3, 4]);
        final phoneAsset = await db.insert('assets', {
          'source': 'app',
          'type': 'photo',
          'taken_at': 1,
          'path': phoneFile.path,
          'size': 4,
          'created_at': 1,
        });
        await addMoment(db, 'Bali');

        final old = await createV7();
        try {
          for (final (id, name) in const [(1, 'beach'), (2, 'family')]) {
            await old.insert('tags', {'id': id, 'name': name});
          }
          await old.insert('moments', {
            'id': 1,
            'name': 'Bali',
            'name_key': 'bali',
            'moment_date': '2026-12-09',
            'notes': page([1, 3]),
            'cover_media_id': 1,
            'created_at': 1,
            'updated_at': 1,
          });
          await old.insert('moments', {
            'id': 2,
            'name': 'Unsorted',
            'name_key': '',
            'moment_date': '0001-01-01',
            'is_unsorted': 1,
            'created_at': 2,
            'updated_at': 2,
          });
          for (final (id, momentId, tagId) in const [
            (1, 1, 1), // Staged, identical to the phone's file.
            (2, 2, 2), // In Unsorted, not staged.
            (3, 1, 2), // Not staged.
          ]) {
            await old.insert('media', {
              'id': id,
              'moment_id': momentId,
              'type': 'photo',
              'path': '/old/media/m$id.jpg',
              'original_name': 'IMG_$id.jpg',
              'captured_at': id * 1000,
              'created_at': id * 1000,
              'sort_order': id,
            });
            await old.insert('media_tags', {'media_id': id, 'tag_id': tagId});
          }
          final stagedMedia = await Directory(p.join(staging.path, 'media'))
              .create();
          await File(p.join(stagedMedia.path, '1')).writeAsBytes([1, 2, 3, 4]);

          final result = await repo.importBackup(
            source: old,
            stagingDir: staging.path,
            replace: false,
          );

          expect(await momentNames(), ['Bali']);
          final items = await itemsOf('Bali');
          expect(items, hasLength(1));
          expect(items.single['asset_id'], phoneAsset);
          expect(await count('SELECT COUNT(*) FROM assets'), 1);
          expect(await tagsOf(phoneAsset), ['beach']);
          // "family" was only on items that did not come back.
          expect(await allTags(), ['beach']);
          final moment = await momentRow('Bali');
          expect(moment['cover_media_id'], items.single['id']);
          expect(pageMediaIds(moment['notes']), [items.single['id']]);
          expect(await phoneFile.exists(), isTrue);
          expect(result.moments, 1);
          expect(result.addedMoments, 0);
          expect(result.addedItems, 1);
          expect(result.tags, 2);
          expect(result.pages, 1);
          expect(result.galleryItems, 0);
          expect(result.galleryMissing, 0);
        } finally {
          await old.close();
        }
      },
    );
  });

  group('galleryRowLike', () {
    Future<GalleryRow?> like(String name, int size) =>
        repo.galleryRowLike(name: name, size: size, folder: 'Pictures/moments');

    test('prefers an unused copy in the folder', () async {
      await repo.upsertGalleryAssets([
        row(1, 'A.jpg', 100), // Other folder.
        row(2, 'A.jpg', 100, relativePath: 'Pictures/moments/'), // In a moment.
        row(3, 'A.jpg', 100, relativePath: 'Pictures/moments/'), // Tagged.
        row(4, 'A.jpg', 100, relativePath: 'Pictures/moments/', takenAt: 7),
      ]);
      await addItem(
        db,
        await addMoment(db, 'Bali'),
        (await repo.assetIdOfStoreId(2))!,
      );
      await addTags(db, (await repo.assetIdOfStoreId(3))!, ['beach']);

      final found = (await like('A.jpg', 100))!;
      expect(found.id, 4);
      expect(found.name, 'A.jpg');
      expect(found.size, 100);
      expect(found.takenAt, 7);
      expect(found.type, MediaType.photo);
      expect(found.relativePath, 'Pictures/moments/');
      expect(found.album, 'moments');
    });

    test('else any gallery item with the same name + size, used or in '
        'another folder', () async {
      await repo.upsertGalleryAssets([
        row(1, 'A.jpg', 100, relativePath: 'DCIM/Camera/'),
        row(2, 'A.jpg', 101, relativePath: 'Pictures/moments/'),
        row(3, 'B.jpg', 100, relativePath: 'Pictures/moments/'),
      ]);
      final a1 = (await repo.assetIdOfStoreId(1))!;
      await addItem(db, await addMoment(db, 'Bali'), a1);
      await addTags(db, a1, ['beach']);

      expect((await like('A.jpg', 100))?.id, 1);
    });

    test('ignores missing items, also restored ones without a MediaStore '
        'id', () async {
      await repo.upsertGalleryAssets([
        row(1, 'A.jpg', 100, relativePath: 'Pictures/moments/'),
      ]);
      await db.update('assets', {'missing_since': 1});
      await addGalleryAsset(db, name: 'A.jpg', size: 100, missingSince: 1);

      expect(await like('A.jpg', 100), isNull);
      expect(await like('C.jpg', 100), isNull);
    });
  });
}
