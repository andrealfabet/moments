import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moments/data/database.dart';
import 'package:moments/data/models.dart';
import 'package:moments/data/repository.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

/// The Unsorted moment (spec 021) on a real SQLite database.
void main() {
  late Directory dir;
  late Database db;
  late MomentsRepository repo;
  var counter = 0;

  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('moments_unsorted_');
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

  Future<int> item(
    int? momentId,
    List<String> tags, {
    bool draft = false,
  }) async {
    counter++;
    final id = await db.insert('media', {
      'moment_id': momentId,
      'type': 'photo',
      'path': '${dir.path}/m$counter.jpg',
      'captured_at': counter,
      'created_at': counter,
      'is_draft': draft ? 1 : 0,
      'sort_order': counter,
    });
    for (final t in tags) {
      await db.insert('tags', {
        'name': t,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      final tag = await db.query('tags', where: 'name = ?', whereArgs: [t]);
      await db.insert('media_tags', {
        'media_id': id,
        'tag_id': tag.first['id'],
      });
    }
    return id;
  }

  Future<Moment?> unsorted() async {
    final rows = await db.query('moments', where: 'is_unsorted = 1');
    expect(rows.length, lessThanOrEqualTo(1));
    return rows.isEmpty ? null : Moment.fromRow(rows.first);
  }

  Future<List<String>> tagNames() async => [
    for (final r in await db.query('tags', orderBy: 'name'))
      r['name'] as String,
  ];

  test('deleting a moment with items moves them into a new Unsorted', () async {
    final bali = await moment('Bali Trip');
    final a = await item(bali, ['beach', 'family']);
    final b = await item(bali, ['beach']);

    expect(await repo.deleteMomentToUnsorted(bali), 2);

    expect(await repo.moment(bali), isNull);
    final u = (await unsorted())!;
    expect(u.name, unsortedName);
    expect(u.isUnsorted, isTrue);
    expect([for (final m in await repo.mediaOfMoment(u.id)) m.id], [a, b]);
    expect(await repo.tagsOfMedia(a), ['beach', 'family']);
    expect(await tagNames(), ['beach', 'family']);
  });

  test('a second delete reuses Unsorted and adds its items after', () async {
    final first = await moment('First');
    final second = await moment('Second');
    final a = await item(first, ['x']);
    final b = await item(second, ['y']);
    final c = await item(second, ['y']);

    await repo.deleteMomentToUnsorted(first);
    final id = (await unsorted())!.id;
    expect(await repo.deleteMomentToUnsorted(second), 2);

    expect((await unsorted())!.id, id);
    expect([for (final m in await repo.mediaOfMoment(id)) m.id], [a, b, c]);
  });

  test('a moment without items is deleted without creating Unsorted', () async {
    final empty = await moment('Empty');
    expect(await repo.deleteMomentToUnsorted(empty), 0);
    expect(await repo.moment(empty), isNull);
    expect(await unsorted(), isNull);
  });

  test('deleting Unsorted deletes its items and only unused tags', () async {
    final kept = await moment('Kept');
    final gone = await moment('Gone');
    final keptItem = await item(kept, ['beach']);
    await item(gone, ['beach', 'concert']);
    await item(gone, ['concert']);

    await repo.deleteMomentToUnsorted(gone);
    await repo.deleteMoment((await unsorted())!.id);

    expect(await unsorted(), isNull);
    expect(await tagNames(), ['beach']);
    expect([for (final m in await repo.mediaOfMoment(kept)) m.id], [keptItem]);
    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM media'),
    );
    expect(count, 1);
  });

  test('deleting the last item of Unsorted removes Unsorted', () async {
    final m = await moment('One');
    await item(m, ['solo']);
    await repo.deleteMomentToUnsorted(m);
    final u = (await unsorted())!;

    final items = await repo.mediaOfMoment(u.id);
    await repo.deleteMediaItems(items);

    expect(await unsorted(), isNull);
    expect(await tagNames(), isEmpty);
  });

  test('Home lists Unsorted first; capture never offers it', () async {
    final old = await moment('Old', '2026-01-01');
    final recent = await moment('Recent', '2026-12-01');
    await item(recent, ['r']);
    for (var i = 0; i < 6; i++) {
      await item(old, ['o']);
    }
    await repo.deleteMomentToUnsorted(old);

    final home = await repo.momentSummaries();
    expect(home.first.moment.isUnsorted, isTrue);
    expect(home.first.mediaCount, 6);
    expect(home.first.preview, hasLength(4));
    expect(home[1].moment.name, 'Recent');

    final offered = await repo.suggestMoments('');
    expect(offered.any((m) => m.isUnsorted), isFalse);
    final found = await repo.momentSummaries(search: 'unsorted');
    expect(found.any((s) => s.moment.isUnsorted), isFalse);
  });

  test('a moment the user calls "Unsorted" does not clash', () async {
    final own = await moment('Unsorted');
    final other = await moment('Other');
    await item(other, ['t']);

    await repo.deleteMomentToUnsorted(other);

    expect((await repo.moment(own))!.isUnsorted, isFalse);
    expect((await unsorted())!.id, isNot(own));
  });

  test('Tags show Unsorted as the last group', () async {
    final m = await moment('Trip');
    final gone = await moment('Gone');
    await item(gone, ['beach']);
    await item(m, ['beach']);
    await repo.deleteMomentToUnsorted(gone);

    final groups = await repo.mediaByTag('beach');
    expect([for (final g in groups) g.moment.isUnsorted], [false, true]);
  });

  test(
    'items kept from moments deleted before v7 move into Unsorted',
    () async {
      final kept = await item(null, ['old']);
      final draft = await item(null, ['draft'], draft: true);

      await adoptKeptItems(db);

      final u = (await unsorted())!;
      expect([for (final m in await repo.mediaOfMoment(u.id)) m.id], [kept]);
      final draftRow = await db.query(
        'media',
        where: 'id = ?',
        whereArgs: [draft],
      );
      expect(draftRow.first['moment_id'], isNull);
    },
  );
}
