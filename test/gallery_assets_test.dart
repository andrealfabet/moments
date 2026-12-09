import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moments/data/database.dart';
import 'package:moments/data/repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

/// Photos and videos as assets with their own tags, moment items as links
/// (spec 022, phase 1), on a real SQLite database.
void main() {
  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });

  group('repository on assets', () {
    late Directory dir;
    late Database db;
    late MomentsRepository repo;
    var counter = 0;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('moments_assets_');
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

    String assetPath(int id) => p.join(dir.path, 'a$id.jpg');

    /// An app-owned photo with a real file and [tags].
    Future<int> asset(List<String> tags) async {
      counter++;
      final path = p.join(dir.path, 'a$counter.jpg');
      await File(path).writeAsBytes([counter % 256]);
      final id = await db.insert('assets', {
        'id': counter,
        'source': 'app',
        'type': 'photo',
        'display_name': 'IMG_$counter.jpg',
        'taken_at': counter,
        'path': path,
        'created_at': counter,
      });
      for (final t in tags) {
        await db.insert('asset_tags', {
          'asset_id': id,
          'tag_id': await tagId(t),
        });
      }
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

    Future<List<int>> itemIds(int momentId) async => [
      for (final m in await repo.mediaOfMoment(momentId)) m.id,
    ];

    String page(List<Map<String, Object?>> elements) =>
        jsonEncode({'v': 1, 'elements': elements});

    test('commitDraft tags the assets; a shared asset shows the same tags '
        'in both moments', () async {
      final a = await asset([]);
      final b = await asset([]);
      await link(null, a, draft: true);
      await link(null, b, draft: true);

      final bali = await repo.commitDraft(
        tags: ['Beach', 'family'],
        newMomentName: 'Bali',
        newMomentDate: DateTime(2026, 12, 9),
      );

      expect(await repo.draftItems(), isEmpty);
      expect(await tagsOfAsset(a), ['beach', 'family']);
      expect(await tagsOfAsset(b), ['beach', 'family']);
      final items = await repo.mediaOfMoment(bali);
      expect([for (final m in items) m.assetId], [a, b]);
      expect(items.first.path, assetPath(a));
      expect((await repo.moment(bali))!.coverMediaId, items.first.id);

      final concert = await moment('Concert', '2026-12-01');
      final again = await link(concert, a);

      final concertItems = await repo.mediaOfMoment(concert);
      expect([for (final m in concertItems) m.id], [again]);
      expect(concertItems.single.assetId, a);
      expect(concertItems.single.path, assetPath(a));
      expect(await repo.tagsOfMedia(again), ['beach', 'family']);
      expect(await repo.tagsOfMedia(items.first.id), ['beach', 'family']);
      expect(
        await repo.tagsOfMoment(concert),
        unorderedEquals(['beach', 'family']),
      );
      expect(
        await repo.tagsOfMoment(bali),
        unorderedEquals(['beach', 'family']),
      );
    });

    test('deleteMoment removes the moment, its items and voice notes; '
        'assets and tags stay', () async {
      final trip = await moment('Trip');
      final other = await moment('Other', '2026-12-01');
      final a = await asset(['beach', 'family']);
      final b = await asset(['concert']);
      await link(trip, a);
      await link(trip, b);
      final kept = await link(other, a);
      await db.insert('voice_notes', {
        'moment_id': trip,
        'path': p.join(dir.path, 'voice.m4a'),
        'duration_ms': 1000,
        'waveform': '[0.5]',
        'created_at': 1,
      });
      await repo.saveNotes(
        trip,
        page([
          {'id': 't', 'type': 'text', 'text': 'Sunset', 'y': 0.1},
        ]),
      );

      expect(await repo.deleteMoment(trip), 2);

      expect(await repo.moment(trip), isNull);
      expect(
        await count('SELECT COUNT(*) FROM media WHERE moment_id = ?', [trip]),
        0,
      );
      expect(
        await count('SELECT COUNT(*) FROM voice_notes WHERE moment_id = ?', [
          trip,
        ]),
        0,
      );
      expect(await count('SELECT COUNT(*) FROM assets'), 2);
      expect(await count('SELECT COUNT(*) FROM asset_tags'), 3);
      expect(await tagNames(), ['beach', 'concert', 'family']);
      expect(await tagsOfAsset(b), ['concert']);
      expect(File(assetPath(a)).existsSync(), isTrue);
      expect(File(assetPath(b)).existsSync(), isTrue);
      expect(await itemIds(other), [kept]);
      expect(await repo.tagsOfMedia(kept), ['beach', 'family']);
    });

    test('deleteMoment of an empty moment returns 0', () async {
      final empty = await moment('Empty');
      expect(await repo.deleteMoment(empty), 0);
      expect(await repo.moment(empty), isNull);
    });

    test(
      'removeFromMoment removes only the links and moves the cover',
      () async {
        final trip = await moment('Trip');
        final a = await asset(['beach']);
        final b = await asset(['beach']);
        final c = await asset(['sea']);
        final ma = await link(trip, a);
        final mb = await link(trip, b);
        final mc = await link(trip, c);
        await repo.setCover(trip, ma);

        Future<int?> cover() async => (await repo.moment(trip))!.coverMediaId;
        Future<void> remove(int mediaId) async => repo.removeFromMoment([
          for (final m in await repo.mediaOfMoment(trip))
            if (m.id == mediaId) m,
        ]);

        await remove(mb);
        expect(await itemIds(trip), [ma, mc]);
        expect(await cover(), ma);

        await remove(ma);
        expect(await itemIds(trip), [mc]);
        expect(await cover(), mc);

        await repo.removeFromMoment(await repo.mediaOfMoment(trip));
        expect(await itemIds(trip), isEmpty);
        expect(await cover(), isNull);
        expect(await repo.moment(trip), isNotNull);

        expect(await count('SELECT COUNT(*) FROM media'), 0);
        expect(await count('SELECT COUNT(*) FROM assets'), 3);
        expect(await tagsOfAsset(a), ['beach']);
        expect(await tagsOfAsset(b), ['beach']);
        expect(await tagsOfAsset(c), ['sea']);
        expect(await tagNames(), ['beach', 'sea']);
        for (final id in [a, b, c]) {
          expect(File(assetPath(id)).existsSync(), isTrue);
        }
      },
    );

    test('setMediaTags changes the asset tags in every moment and deletes '
        'unused tags', () async {
      final first = await moment('First');
      final second = await moment('Second', '2026-12-01');
      final shared = await asset(['beach', 'old']);
      final other = await asset(['beach']);
      final m1 = await link(first, shared);
      final m2 = await link(second, shared);
      await link(second, other);

      await repo.setMediaTags(m1, ['Sunset']);

      expect(await tagsOfAsset(shared), ['sunset']);
      expect(await repo.tagsOfMedia(m1), ['sunset']);
      expect(await repo.tagsOfMedia(m2), ['sunset']);
      expect(await repo.tagsOfMoment(first), ['sunset']);
      expect(
        await repo.tagsOfMoment(second),
        unorderedEquals(['beach', 'sunset']),
      );
      expect(await tagNames(), ['beach', 'sunset']);

      await expectLater(repo.setMediaTags(m1, ['  ']), throwsArgumentError);
      expect(await tagsOfAsset(shared), ['sunset']);
    });

    test(
      'mediaByTag groups unlocked moments and ends with the Gallery group',
      () async {
        final old = await moment('Old', '2026-01-01');
        final recent = await moment('New', '2026-12-01');
        final secret = await moment('Secret', '2026-06-01');
        await db.update(
          'moments',
          {'pin_hash': 'hash', 'pin_salt': 'salt'},
          where: 'id = ?',
          whereArgs: [secret],
        );

        final inNew = await asset(['beach']);
        final inOld = await asset(['beach']);
        final inBoth = await asset(['beach']);
        final onlyLocked = await asset(['beach']);
        final lockedAndOld = await asset(['beach']);
        final free = await asset(['beach']);
        final untagged = await asset(['sea']);
        final sunny = await asset(['sun']);
        await link(recent, inNew);
        await link(recent, inBoth);
        await link(old, inOld);
        await link(old, inBoth);
        await link(secret, onlyLocked);
        await link(secret, lockedAndOld);
        await link(old, lockedAndOld);
        await link(recent, sunny);

        final groups = await repo.mediaByTag('beach');

        expect([for (final g in groups) g.moment?.id], [recent, old, null]);
        List<int> assets(int i) => [for (final m in groups[i].items) m.assetId];
        expect(assets(0), unorderedEquals([inNew, inBoth]));
        expect(assets(1), unorderedEquals([inOld, inBoth, lockedAndOld]));
        expect(assets(2), unorderedEquals([onlyLocked, free]));
        expect(assets(2), isNot(contains(untagged)));

        final sea = await repo.mediaByTag('sea');
        expect(sea, hasLength(1));
        expect(sea.single.moment, isNull);
        expect([for (final m in sea.single.items) m.assetId], [untagged]);

        final sun = await repo.mediaByTag('sun');
        expect([for (final g in sun) g.moment?.id], [recent]);
      },
    );

    test(
      'the items of a deleted moment are listed in the Gallery group',
      () async {
        final trip = await moment('Trip');
        final a = await asset(['concert']);
        await link(trip, a);

        await repo.deleteMoment(trip);

        final groups = await repo.mediaByTag('concert');
        expect(groups, hasLength(1));
        expect(groups.single.moment, isNull);
        expect([for (final m in groups.single.items) m.assetId], [a]);
      },
    );

    test(
      'mergeMoments keeps one link per asset and remaps the diary page',
      () async {
        final into = await moment('Into', '2026-12-01');
        final from = await moment('From', '2026-12-02');
        final shared = await asset(['beach']);
        final own = await asset(['sea']);
        final kept = await link(into, shared);
        final duplicate = await link(from, shared);
        final ownItem = await link(from, own);
        await repo.saveNotes(
          into,
          page([
            {'id': 't', 'type': 'text', 'text': 'Day one', 'y': 0.1, 'w': 0.5},
          ]),
        );
        await repo.saveNotes(
          from,
          page([
            {'id': 'p1', 'type': 'photo', 'mediaId': duplicate, 'y': 0.1},
            {'id': 'p2', 'type': 'photo', 'mediaId': ownItem, 'y': 0.5},
          ]),
        );

        await repo.mergeMoments(fromId: from, intoId: into);

        expect(await repo.moment(from), isNull);
        expect(await itemIds(into), [kept, ownItem]);
        expect(
          await count('SELECT COUNT(*) FROM media WHERE asset_id = ?', [
            shared,
          ]),
          1,
        );
        expect(
          await count('SELECT COUNT(*) FROM media WHERE id = ?', [duplicate]),
          0,
        );
        expect(await repo.tagsOfMedia(kept), ['beach']);

        final notes = (await repo.moment(into))!.notes!;
        final elements = (jsonDecode(notes) as Map)['elements'] as List;
        final byId = <Object?, Map<Object?, Object?>>{
          for (final e in elements) (e as Map)['id']: e,
        };
        expect(byId.keys, containsAll(['t', 'p1', 'p2']));
        expect(byId['p1']!['mediaId'], kept);
        expect(byId['p2']!['mediaId'], ownItem);
        expect([
          for (final e in elements) (e as Map)['mediaId'],
        ], isNot(contains(duplicate)));
      },
    );
  });

  group('migration v7 → v8', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('moments_migration_');
    });

    tearDown(() async {
      await dir.delete(recursive: true);
    });

    /// Creates `moments.db` with the v7 schema (or v6, without
    /// `moments.is_unsorted`) as the app before spec 022 did.
    Future<Database> createOld({int version = 7}) async {
      final db = await databaseFactory.openDatabase(
        p.join(dir.path, 'moments.db'),
      );
      await db.execute('''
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
          ${version >= 7 ? 'is_unsorted INTEGER NOT NULL DEFAULT 0,' : ''}
          UNIQUE (name_key, moment_date)
        )''');
      await db.execute('''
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
      await db.execute('CREATE INDEX idx_media_moment ON media(moment_id)');
      await db.execute('CREATE INDEX idx_media_draft ON media(is_draft)');
      await db.execute('''
        CREATE TABLE tags (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL UNIQUE
        )''');
      await db.execute('''
        CREATE TABLE media_tags (
          media_id INTEGER NOT NULL REFERENCES media(id) ON DELETE CASCADE,
          tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
          PRIMARY KEY (media_id, tag_id)
        )''');
      await db.execute('CREATE INDEX idx_media_tags_tag ON media_tags(tag_id)');
      await db.execute('''
        CREATE TABLE stickers (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          path TEXT NOT NULL,
          created_at INTEGER NOT NULL
        )''');
      await db.execute('''
        CREATE TABLE voice_notes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          moment_id INTEGER NOT NULL REFERENCES moments(id) ON DELETE CASCADE,
          path TEXT NOT NULL,
          duration_ms INTEGER NOT NULL,
          waveform TEXT NOT NULL,
          created_at INTEGER NOT NULL
        )''');
      await db.execute(
        'CREATE INDEX idx_voice_moment ON voice_notes(moment_id)',
      );
      await db.execute('''
        CREATE TABLE settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )''');
      await db.setVersion(version);
      return db;
    }

    Future<void> oldItem(
      Database db, {
      required int id,
      required int? momentId,
      required String type,
      required List<int> tagIds,
      bool draft = false,
      int sort = 0,
    }) async {
      await db.insert('media', {
        'id': id,
        'moment_id': momentId,
        'type': type,
        'path': p.join(dir.path, 'media', 'm$id'),
        'original_name': 'IMG_$id',
        'captured_at': id * 1000,
        'created_at': id * 1000 + 1,
        'is_draft': draft ? 1 : 0,
        'sort_order': sort,
      });
      for (final t in tagIds) {
        await db.insert('media_tags', {'media_id': id, 'tag_id': t});
      }
    }

    test(
      'items become assets with the same ids; Unsorted is dissolved',
      () async {
        final notes = jsonEncode({
          'v': 1,
          'elements': [
            {'id': 'p', 'type': 'photo', 'mediaId': 1, 'y': 0.1},
          ],
        });
        final old = await createOld();
        for (final (id, name) in const [
          (1, 'beach'),
          (2, 'family'),
          (3, 'old'),
        ]) {
          await old.insert('tags', {'id': id, 'name': name});
        }
        await old.insert('moments', {
          'id': 1,
          'name': 'Bali',
          'name_key': 'bali',
          'moment_date': '2026-12-09',
          'notes': notes,
          'cover_media_id': 2,
          'created_at': 1,
          'updated_at': 1,
        });
        await old.insert('moments', {
          'id': 2,
          'name': 'Unsorted',
          'name_key': '',
          'moment_date': '0001-01-01',
          'cover_media_id': 3,
          'is_unsorted': 1,
          'created_at': 2,
          'updated_at': 2,
        });
        await oldItem(old, id: 1, momentId: 1, type: 'photo', tagIds: [1, 2]);
        await oldItem(
          old,
          id: 2,
          momentId: 1,
          type: 'video',
          tagIds: [1],
          sort: 1,
        );
        await oldItem(old, id: 3, momentId: 2, type: 'photo', tagIds: [3]);
        await oldItem(
          old,
          id: 4,
          momentId: null,
          type: 'photo',
          tagIds: [],
          draft: true,
        );
        await old.close();

        final db = await openMomentsDatabase(dir.path);
        addTearDown(db.close);

        expect(await db.getVersion(), 8);

        final assets = await db.query('assets', orderBy: 'id');
        expect([for (final a in assets) a['id']], [1, 2, 3, 4]);
        for (final a in assets) {
          final id = a['id'] as int;
          expect(a['source'], 'app', reason: 'asset $id');
          expect(a['path'], p.join(dir.path, 'media', 'm$id'));
          expect(a['display_name'], 'IMG_$id');
          expect(a['taken_at'], id * 1000);
          expect(a['store_id'], isNull);
          expect(a['missing_since'], isNull);
        }
        expect(
          [for (final a in assets) a['type']],
          ['photo', 'video', 'photo', 'photo'],
        );

        final assetTags = await db.query(
          'asset_tags',
          orderBy: 'asset_id, tag_id',
        );
        expect(
          [for (final r in assetTags) (r['asset_id'], r['tag_id'])],
          [(1, 1), (1, 2), (2, 1), (3, 3)],
        );
        expect(
          [for (final r in await db.query('tags', orderBy: 'id')) r['name']],
          ['beach', 'family', 'old'],
        );

        final media = await db.query('media', orderBy: 'id');
        expect([for (final m in media) m['id']], [1, 2, 4]);
        expect([for (final m in media) m['asset_id']], [1, 2, 4]);
        expect([for (final m in media) m['moment_id']], [1, 1, null]);
        expect([for (final m in media) m['is_draft']], [0, 0, 1]);
        expect([for (final m in media) m['sort_order']], [0, 1, 0]);

        final moments = await db.query('moments');
        expect([for (final m in moments) m['id']], [1]);
        expect(moments.single['cover_media_id'], 2);
        expect(moments.single['notes'], notes);

        final tables = [
          for (final r in await db.query(
            'sqlite_master',
            columns: ['name'],
            where: "type = 'table'",
          ))
            r['name'],
        ];
        expect(tables, isNot(contains('media_tags')));
        expect(tables, isNot(contains('media_v8')));

        final repo = MomentsRepository.withDatabase(db);
        final items = await repo.mediaOfMoment(1);
        expect([for (final m in items) m.id], [1, 2]);
        expect([for (final m in items) m.assetId], [1, 2]);
        expect(await repo.tagsOfMedia(1), ['beach', 'family']);
        expect([for (final m in await repo.draftItems()) m.id], [4]);
        final groups = await repo.mediaByTag('old');
        expect(groups, hasLength(1));
        expect(groups.single.moment, isNull);
        expect([for (final m in groups.single.items) m.assetId], [3]);
      },
    );

    test(
      'items kept without a moment before v7 become assets in no moment',
      () async {
        final old = await createOld(version: 6);
        await old.insert('tags', {'id': 1, 'name': 'kept'});
        await oldItem(old, id: 1, momentId: null, type: 'photo', tagIds: [1]);
        await old.close();

        final db = await openMomentsDatabase(dir.path);
        addTearDown(db.close);

        expect(await db.getVersion(), 8);
        expect(await db.query('moments'), isEmpty);
        expect(await db.query('media'), isEmpty);
        final assets = await db.query('assets');
        expect([for (final a in assets) a['id']], [1]);
        expect(
          [for (final r in await db.query('asset_tags')) r['tag_id']],
          [1],
        );
        expect([for (final r in await db.query('tags')) r['name']], ['kept']);
      },
    );
  });
}
