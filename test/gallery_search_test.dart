import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moments/data/database.dart';
import 'package:moments/data/gallery/gallery_channel.dart';
import 'package:moments/data/models.dart';
import 'package:moments/data/repository.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

/// Gallery search, phase 5 (spec 022, F-29): the data behind the search
/// route — results, suggestions while typing, "Narrow down" and recent
/// searches — on a real SQLite database.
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
    dir = await Directory.systemTemp.createTemp('moments_gallery5_');
    db = await openMomentsDatabase(dir.path);
    repo = MomentsRepository.withDatabase(db);
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  /// Milliseconds of mid-day local time on that date: the search queries
  /// read years and months in local time.
  int at(int year, int month, [int day = 12]) =>
      DateTime(year, month, day, 12).millisecondsSinceEpoch;

  /// A gallery row as MediaStore would report it, taken at [takenAt].
  GalleryRow row(
    int id,
    int takenAt, {
    MediaType type = MediaType.photo,
    String album = 'Camera',
  }) => GalleryRow(
    id: id,
    type: type,
    takenAt: takenAt,
    modified: takenAt ~/ 1000,
    size: 1000 + id,
    mime: type == MediaType.video ? 'video/mp4' : 'image/jpeg',
    name: type == MediaType.video ? 'VID_$id.mp4' : 'IMG_$id.jpg',
    album: album,
    relativePath: 'DCIM/$album/',
  );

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
    bool locked = false,
  }) {
    counter++;
    return db.insert('moments', {
      'name': name,
      'name_key': name.toLowerCase(),
      'moment_date': date,
      'created_at': counter,
      'updated_at': counter,
      if (locked) 'pin_hash': 'hash',
      if (locked) 'pin_salt': 'salt',
    });
  }

  /// Puts [assetIds] in moment [momentId] (not drafts).
  Future<void> link(int momentId, List<int> assetIds) async {
    for (final a in assetIds) {
      counter++;
      await db.insert('media', {
        'moment_id': momentId,
        'asset_id': a,
        'is_draft': 0,
        'sort_order': counter,
        'created_at': counter,
      });
    }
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

  List<int?> storeIds(List<Asset> assets) => [
    for (final a in assets) a.storeId,
  ];

  /// Suggestions as comparable records: (kind, value, label, count).
  List<(SearchKind, String, String, int)> sug(List<SearchSuggestion> list) => [
    for (final s in list) (s.token.kind, s.token.value, s.token.label, s.count),
  ];

  SearchToken tagT(String name) => SearchToken(SearchKind.tag, name, name);
  SearchToken yearT(int y) => SearchToken(SearchKind.year, '$y', '$y');
  SearchToken monthT(int m, String label) =>
      SearchToken(SearchKind.month, '$m', label);
  SearchToken albumT(String name) => SearchToken(SearchKind.album, name, name);
  SearchToken momentT(int id, String name) =>
      SearchToken(SearchKind.moment, '$id', name);
  const untaggedT = SearchToken(SearchKind.untagged, '', 'Untagged');
  const videoT = SearchToken(SearchKind.video, '', 'Videos');

  group('search', () {
    // Present gallery items (newest first):
    //   5  2026-12-12 Camera           beach, sunset   Kuta Beach, Beach Secret
    //   4  2026-12-10 Camera  (video)  —
    //   3  2026-03-12 WhatsApp Images  family, bali-trip
    //   2  2025-12-12 Camera           beach, family   Kuta Beach
    //   1  2025-03-12 Camera           beach           Beach Secret
    // Never returned: 6 (2026-12-11, missing, beach, Kuta Beach), 7
    // (2024-06-12, Old Phone, missing, beach) and an app photo (2023-12-12,
    // beach, Kuta Beach). "Beach Secret" is locked; "Beach Day" has no
    // items.
    late int kuta, secret;

    setUp(() async {
      await repo.upsertGalleryAssets([
        row(1, at(2025, 3)),
        row(2, at(2025, 12)),
        row(3, at(2026, 3), album: 'WhatsApp Images'),
        row(4, at(2026, 12, 10), type: MediaType.video),
        row(5, at(2026, 12, 12)),
        row(6, at(2026, 12, 11)),
        row(7, at(2024, 6), album: 'Old Phone'),
      ]);
      await markMissing([6, 7]);
      final app = await appAsset(takenAt: at(2023, 12));

      await tag(await assetOf(1), ['beach']);
      await tag(await assetOf(2), ['beach', 'family']);
      await tag(await assetOf(3), ['family', 'bali-trip']);
      await tag(await assetOf(5), ['beach', 'sunset']);
      await tag(await assetOf(6), ['beach']);
      await tag(await assetOf(7), ['beach']);
      await tag(app, ['beach']);

      kuta = await moment('Kuta Beach', date: '2026-12-12');
      secret = await moment('Beach Secret', date: '2026-12-01', locked: true);
      await moment('Beach Day', date: '2026-11-01');
      await link(kuta, [await assetOf(2), await assetOf(5), await assetOf(6)]);
      await link(kuta, [app]);
      await link(secret, [await assetOf(1), await assetOf(5)]);
    });

    group('searchAssets / searchCount', () {
      Future<List<int?>> find(
        List<SearchToken> tokens, {
        GalleryOrder order = GalleryOrder.newest,
      }) async => storeIds(await repo.searchAssets(tokens, order: order));

      test('without tokens gives every present gallery item', () async {
        expect(await find(const []), [5, 4, 3, 2, 1]);
        expect(await repo.searchCount(const []), 5);
      });

      test('a tag token gives the items with that tag', () async {
        expect(await find([tagT('beach')]), [5, 2, 1]);
        expect(await repo.searchCount([tagT('beach')]), 3);
        expect(await find([tagT('family')]), [3, 2]);
        expect(await find([tagT('bali-trip')]), [3]);
        expect(await find([tagT('nothing')]), isEmpty);
        expect(await repo.searchCount([tagT('nothing')]), 0);
      });

      test(
        'a moment token gives the items of an unlocked moment only',
        () async {
          expect(await find([momentT(kuta, 'Kuta Beach')]), [5, 2]);
          expect(await repo.searchCount([momentT(kuta, 'Kuta Beach')]), 2);

          // A locked moment matches nothing, even though it has items.
          expect(await find([momentT(secret, 'Beach Secret')]), isEmpty);
          expect(await repo.searchCount([momentT(secret, 'Beach Secret')]), 0);

          expect(await find([momentT(999999, 'Gone')]), isEmpty);
          expect(
            await find([const SearchToken(SearchKind.moment, 'x', 'x')]),
            isEmpty,
          );
        },
      );

      test('an album token gives the items of that album', () async {
        expect(await find([albumT('WhatsApp Images')]), [3]);
        expect(await find([albumT('Camera')]), [5, 4, 2, 1]);
        expect(await repo.searchCount([albumT('Camera')]), 4);
        // Only a missing item is in it.
        expect(await find([albumT('Old Phone')]), isEmpty);
        expect(await repo.searchCount([albumT('Old Phone')]), 0);
      });

      test(
        'a year token gives the items taken that year (local time)',
        () async {
          expect(await find([yearT(2026)]), [5, 4, 3]);
          expect(await repo.searchCount([yearT(2026)]), 3);
          expect(await find([yearT(2025)]), [2, 1]);
          // Only a missing item / an app photo were taken then.
          expect(await find([yearT(2024)]), isEmpty);
          expect(await find([yearT(2023)]), isEmpty);
        },
      );

      test('a month token gives the items of that month in any year', () async {
        expect(await find([monthT(12, 'December')]), [5, 4, 2]);
        expect(await repo.searchCount([monthT(12, 'December')]), 3);
        expect(await find([monthT(3, 'March')]), [3, 1]);
        // June only has a missing item.
        expect(await find([monthT(6, 'June')]), isEmpty);
        expect(await find([monthT(1, 'January')]), isEmpty);
      });

      test('the untagged token gives the items without tags', () async {
        expect(await find(const [untaggedT]), [4]);
        expect(await repo.searchCount(const [untaggedT]), 1);
      });

      test('the video token gives the videos', () async {
        expect(await find(const [videoT]), [4]);
        expect(await repo.searchCount(const [videoT]), 1);
      });

      test('missing items and app photos are never returned', () async {
        final everything = <int?>{};
        for (final tokens in [
          const <SearchToken>[],
          [tagT('beach')],
          [momentT(kuta, 'Kuta Beach')],
          [yearT(2023)],
          [yearT(2024)],
          [monthT(12, 'December')],
          [albumT('Old Phone')],
        ]) {
          final found = await repo.searchAssets(tokens);
          for (final a in found) {
            expect(a.storeId, isNotNull);
            expect(a.missing, isFalse);
          }
          everything.addAll(storeIds(found));
        }
        expect(everything, {1, 2, 3, 4, 5});
      });

      test('every token narrows the result (AND)', () async {
        expect(await find([tagT('beach'), yearT(2026)]), [5]);
        expect(await repo.searchCount([tagT('beach'), yearT(2026)]), 1);
        expect(await find([tagT('beach'), tagT('family')]), [2]);
        expect(await repo.searchCount([tagT('beach'), tagT('family')]), 1);
        expect(await find([tagT('family'), tagT('bali-trip')]), [3]);
        expect(
          await find([tagT('beach'), tagT('family'), yearT(2026)]),
          isEmpty,
        );
        expect(
          await repo.searchCount([tagT('beach'), tagT('family'), yearT(2026)]),
          0,
        );
        expect(await find([monthT(12, 'December'), yearT(2026)]), [5, 4]);
        expect(await find([momentT(kuta, 'Kuta Beach'), yearT(2025)]), [2]);
        expect(await find([albumT('Camera'), tagT('family')]), [2]);
        expect(await find(const [videoT, untaggedT]), [4]);
        expect(await find([videoT, tagT('beach')]), isEmpty);
      });

      test('orders newest or oldest first and gives each item its tag '
          'count', () async {
        expect(await find([tagT('beach')], order: GalleryOrder.oldest), [
          1,
          2,
          5,
        ]);
        expect(await find([yearT(2026)], order: GalleryOrder.oldest), [
          3,
          4,
          5,
        ]);
        final beach = await repo.searchAssets([tagT('beach')]);
        expect(
          {for (final a in beach) a.storeId: a.tagCount},
          {5: 2, 2: 2, 1: 1},
        );
      });

      test('pages through the result in either order', () async {
        Future<List<int?>> page(
          List<SearchToken> tokens,
          int offset,
          int limit, {
          GalleryOrder order = GalleryOrder.newest,
        }) async => storeIds(
          await repo.searchAssets(
            tokens,
            offset: offset,
            limit: limit,
            order: order,
          ),
        );

        expect(await page(const [], 0, 2), [5, 4]);
        expect(await page(const [], 2, 2), [3, 2]);
        expect(await page(const [], 4, 2), [1]);
        expect(await page(const [], 6, 2), isEmpty);
        expect(await page(const [], 0, 2, order: GalleryOrder.oldest), [1, 2]);
        expect(await page(const [], 2, 2, order: GalleryOrder.oldest), [3, 4]);
        expect(await page([tagT('beach')], 1, 1), [2]);
        expect(await page([tagT('beach')], 1, 5, order: GalleryOrder.oldest), [
          2,
          5,
        ]);
      });
    });

    group('searchSuggestions', () {
      test('digits suggest the years with items, biggest first', () async {
        final expected = [
          (SearchKind.year, '2026', '2026', 3),
          (SearchKind.year, '2025', '2025', 2),
        ];
        expect(sug(await repo.searchSuggestions('20')), expected);
        expect(sug(await repo.searchSuggestions('2')), expected);
        expect(sug(await repo.searchSuggestions('2026')), [
          (SearchKind.year, '2026', '2026', 3),
        ]);
        // Years with only a missing item or an app photo are not offered.
        expect(await repo.searchSuggestions('2024'), isEmpty);
        expect(await repo.searchSuggestions('2023'), isEmpty);
        expect(await repo.searchSuggestions('2027'), isEmpty);
      });

      test('3 or more letters of a month name suggest that month', () async {
        const december = [(SearchKind.month, '12', 'December', 3)];
        expect(sug(await repo.searchSuggestions('dec')), december);
        expect(sug(await repo.searchSuggestions('DEC')), december);
        expect(sug(await repo.searchSuggestions('  Dec ')), december);
        expect(sug(await repo.searchSuggestions('december')), december);
        expect(sug(await repo.searchSuggestions('mar')), [
          (SearchKind.month, '3', 'March', 2),
        ]);
        // Fewer than 3 letters: no month.
        expect(await repo.searchSuggestions('de'), isEmpty);
        // June only has a missing item.
        expect(await repo.searchSuggestions('jun'), isEmpty);
      });

      test('an empty word suggests nothing', () async {
        expect(await repo.searchSuggestions(''), isEmpty);
        expect(await repo.searchSuggestions('   '), isEmpty);
      });

      test('moments match on the start of any word of the name; locked and '
          'empty moments never show', () async {
        final kutaBeach = (SearchKind.moment, '$kuta', 'Kuta Beach', 2);
        // "bea" is also the start of the tag "beach"; "Beach Secret" is
        // locked and "Beach Day" has no items.
        expect(sug(await repo.searchSuggestions('bea')), [
          kutaBeach,
          (SearchKind.tag, 'beach', 'beach', 3),
        ]);
        expect(sug(await repo.searchSuggestions('kuta')), [kutaBeach]);
        expect(sug(await repo.searchSuggestions('KUTA b')), [kutaBeach]);
        // Not the middle of a word.
        expect(await repo.searchSuggestions('each'), isEmpty);
        expect(await repo.searchSuggestions('secret'), isEmpty);
      });

      test('tags match by prefix of the normalized word', () async {
        const baliTrip = [(SearchKind.tag, 'bali-trip', 'bali-trip', 1)];
        expect(sug(await repo.searchSuggestions('Bali T')), baliTrip);
        expect(sug(await repo.searchSuggestions('bali')), baliTrip);
        expect(sug(await repo.searchSuggestions('bali-tr')), baliTrip);
        expect(sug(await repo.searchSuggestions('SUN')), [
          (SearchKind.tag, 'sunset', 'sunset', 1),
        ]);
        expect(sug(await repo.searchSuggestions('fam')), [
          (SearchKind.tag, 'family', 'family', 2),
        ]);
        // Tags match on their start only.
        expect(await repo.searchSuggestions('trip'), isEmpty);
      });

      test('albums match by prefix of any word, case-insensitive', () async {
        const whatsApp = [
          (SearchKind.album, 'WhatsApp Images', 'WhatsApp Images', 1),
        ];
        expect(sug(await repo.searchSuggestions('whats')), whatsApp);
        expect(sug(await repo.searchSuggestions('WHATSAPP')), whatsApp);
        expect(sug(await repo.searchSuggestions('images')), whatsApp);
        expect(sug(await repo.searchSuggestions('Cam')), [
          (SearchKind.album, 'Camera', 'Camera', 4),
        ]);
        expect(await repo.searchSuggestions('amera'), isEmpty);
        // Its only item is missing.
        expect(await repo.searchSuggestions('old'), isEmpty);
      });

      test('with current tokens the counts are combined and zero-count '
          'suggestions are left out', () async {
        expect(
          sug(await repo.searchSuggestions('20', current: [tagT('beach')])),
          [
            (SearchKind.year, '2025', '2025', 2),
            (SearchKind.year, '2026', '2026', 1),
          ],
        );
        expect(
          sug(await repo.searchSuggestions('20', current: const [videoT])),
          [(SearchKind.year, '2026', '2026', 1)],
        );
        expect(
          sug(await repo.searchSuggestions('dec', current: [yearT(2026)])),
          [(SearchKind.month, '12', 'December', 2)],
        );
        expect(
          sug(await repo.searchSuggestions('mar', current: [tagT('beach')])),
          [(SearchKind.month, '3', 'March', 1)],
        );
        expect(
          sug(await repo.searchSuggestions('bea', current: [yearT(2025)])),
          [
            (SearchKind.moment, '$kuta', 'Kuta Beach', 1),
            (SearchKind.tag, 'beach', 'beach', 2),
          ],
        );
        expect(
          sug(await repo.searchSuggestions('cam', current: const [videoT])),
          [(SearchKind.album, 'Camera', 'Camera', 1)],
        );
        expect(
          await repo.searchSuggestions('bea', current: const [videoT]),
          isEmpty,
        );
        expect(
          await repo.searchSuggestions('dec', current: [monthT(3, 'March')]),
          isEmpty,
        );
      });

      test('tokens already in the search are not suggested again', () async {
        expect(
          sug(await repo.searchSuggestions('bea', current: [tagT('beach')])),
          [(SearchKind.moment, '$kuta', 'Kuta Beach', 2)],
        );
        expect(
          sug(
            await repo.searchSuggestions(
              'bea',
              current: [momentT(kuta, 'Kuta Beach')],
            ),
          ),
          [(SearchKind.tag, 'beach', 'beach', 2)],
        );
        // 2026 is in the search and 2025 would leave nothing.
        expect(
          await repo.searchSuggestions('20', current: [yearT(2026)]),
          isEmpty,
        );
        // Equality ignores the label.
        expect(
          await repo.searchSuggestions(
            'dec',
            current: [monthT(12, 'Something else')],
          ),
          isEmpty,
        );
      });
    });

    group('recentSearches / saveRecentSearch', () {
      test('is empty at first and ignores an empty search', () async {
        expect(await repo.recentSearches(), isEmpty);
        await repo.saveRecentSearch(const []);
        expect(await repo.recentSearches(), isEmpty);
        expect(await repo.setting(MomentsRepository.recentSearchesKey), isNull);
      });

      test('keeps the newest first', () async {
        await repo.saveRecentSearch([tagT('beach')]);
        await repo.saveRecentSearch([yearT(2026)]);
        await repo.saveRecentSearch([tagT('family'), monthT(12, 'December')]);

        expect(await repo.recentSearches(), [
          [tagT('family'), monthT(12, 'December')],
          [yearT(2026)],
          [tagT('beach')],
        ]);
      });

      test('keeps at most 8', () async {
        for (var i = 1; i <= 10; i++) {
          await repo.saveRecentSearch([tagT('t$i')]);
        }
        final recent = await repo.recentSearches();
        expect(recent, hasLength(8));
        expect(
          [for (final s in recent) s.single.value],
          ['t10', 't9', 't8', 't7', 't6', 't5', 't4', 't3'],
        );
      });

      test('the same search again moves to the top, not duplicated', () async {
        await repo.saveRecentSearch([tagT('beach'), yearT(2026)]);
        await repo.saveRecentSearch([tagT('family')]);
        await repo.saveRecentSearch([albumT('Camera')]);

        await repo.saveRecentSearch([tagT('beach'), yearT(2026)]);

        expect(await repo.recentSearches(), [
          [tagT('beach'), yearT(2026)],
          [albumT('Camera')],
          [tagT('family')],
        ]);

        // Same tokens with another label count as the same search; the new
        // labels are kept.
        await repo.saveRecentSearch([
          const SearchToken(SearchKind.tag, 'family', 'Family!'),
        ]);
        final recent = await repo.recentSearches();
        expect(recent, [
          [tagT('family')],
          [tagT('beach'), yearT(2026)],
          [albumT('Camera')],
        ]);
        expect(recent.first.single.label, 'Family!');
      });

      test('a full list stays at 8 when a kept search moves up', () async {
        for (var i = 1; i <= 8; i++) {
          await repo.saveRecentSearch([tagT('t$i')]);
        }
        await repo.saveRecentSearch([tagT('t1')]);
        final recent = await repo.recentSearches();
        expect(
          [for (final s in recent) s.single.value],
          ['t1', 't8', 't7', 't6', 't5', 't4', 't3', 't2'],
        );
      });

      test('every kind of token survives the JSON round trip', () async {
        final all = [
          tagT('bali-trip'),
          momentT(kuta, 'Kuta Beach'),
          albumT('WhatsApp Images'),
          monthT(12, 'December'),
          yearT(2026),
          untaggedT,
          videoT,
        ];
        expect({for (final t in all) t.kind}, SearchKind.values.toSet());

        await repo.saveRecentSearch(all);

        final back = (await repo.recentSearches()).single;
        expect(back, all);
        expect(
          [for (final t in back) (t.kind, t.value, t.label)],
          [for (final t in all) (t.kind, t.value, t.label)],
        );
      });

      test(
        'a corrupt setting gives an empty list and can be saved over',
        () async {
          const key = MomentsRepository.recentSearchesKey;
          for (final raw in [
            'not json',
            '',
            '{"k":"tag","v":"beach","l":"beach"}',
            '[[{"k":"tag","v":"beach","l":"beach"}], "junk"]',
            '[[{"k":"tag","v":1,"l":"beach"}]]',
          ]) {
            await repo.setSetting(key, raw);
            expect(await repo.recentSearches(), isEmpty, reason: raw);
          }

          await repo.saveRecentSearch([tagT('beach')]);
          expect(await repo.recentSearches(), [
            [tagT('beach')],
          ]);
        },
      );

      test('unknown kinds are skipped and searches left empty are '
          'dropped', () async {
        await repo.setSetting(
          MomentsRepository.recentSearchesKey,
          '[[{"k":"nope","v":"x","l":"x"}],'
          '[{"k":"tag","v":"beach","l":"beach"},{"k":"nope"}],'
          '[{"k":"video"}]]',
        );
        final recent = await repo.recentSearches();
        expect(recent, [
          [tagT('beach')],
          [videoT],
        ]);
        expect(recent.last.single.value, '');
        expect(recent.last.single.label, '');
      });
    });
  });

  group('searchSuggestions order and limit', () {
    test('years, months, moments, tags, albums', () async {
      await repo.upsertGalleryAssets([
        row(101, at(2026, 5)),
        row(102, at(2026, 6), album: '2026 Holiday'),
        row(103, at(2025, 5)),
        row(104, at(2026, 1), album: 'Maybe Later'),
      ]);
      final recap = await moment('2026 Recap', date: '2026-12-31');
      final mayDay = await moment('May Day', date: '2025-05-01');
      await link(recap, [await assetOf(101)]);
      await link(mayDay, [await assetOf(103)]);
      await tag(await assetOf(101), ['2026-trip']);
      await tag(await assetOf(102), ['2026-trip']);
      await tag(await assetOf(103), ['mayflower']);

      expect(sug(await repo.searchSuggestions('20')), [
        (SearchKind.year, '2026', '2026', 3),
        (SearchKind.year, '2025', '2025', 1),
        (SearchKind.moment, '$recap', '2026 Recap', 1),
        (SearchKind.tag, '2026-trip', '2026-trip', 2),
        (SearchKind.album, '2026 Holiday', '2026 Holiday', 1),
      ]);
      expect(sug(await repo.searchSuggestions('may')), [
        (SearchKind.month, '5', 'May', 2),
        (SearchKind.moment, '$mayDay', 'May Day', 1),
        (SearchKind.tag, 'mayflower', 'mayflower', 1),
        (SearchKind.album, 'Maybe Later', 'Maybe Later', 1),
      ]);
    });

    test('up to perKind per kind, biggest first', () async {
      await repo.upsertGalleryAssets([
        for (var id = 201; id <= 204; id++) row(id, at(2026, 7)),
        row(205, at(2026, 7), album: 'Seaside'),
      ]);
      // sea-n is on n items.
      for (var n = 1; n <= 4; n++) {
        for (var id = 201; id < 201 + n; id++) {
          await tag(await assetOf(id), ['sea-$n']);
        }
      }

      expect(sug(await repo.searchSuggestions('sea')), [
        (SearchKind.tag, 'sea-4', 'sea-4', 4),
        (SearchKind.tag, 'sea-3', 'sea-3', 3),
        (SearchKind.tag, 'sea-2', 'sea-2', 2),
        (SearchKind.album, 'Seaside', 'Seaside', 1),
      ]);
      expect(sug(await repo.searchSuggestions('sea', perKind: 2)), [
        (SearchKind.tag, 'sea-4', 'sea-4', 4),
        (SearchKind.tag, 'sea-3', 'sea-3', 3),
        (SearchKind.album, 'Seaside', 'Seaside', 1),
      ]);
      expect(sug(await repo.searchSuggestions('sea', perKind: 1)), [
        (SearchKind.tag, 'sea-4', 'sea-4', 4),
        (SearchKind.album, 'Seaside', 'Seaside', 1),
      ]);
    });
  });

  group('narrowDown', () {
    // Present: 301–306 (December 2026). beach: 301–305, family: 301–303,
    // sunset: 301, food: 306. Kuta Beach: 301, 302 (+ missing 307 and an
    // app photo). Secret (locked): 301–304.
    late int kuta;

    setUp(() async {
      await repo.upsertGalleryAssets([
        for (var id = 301; id <= 307; id++) row(id, at(2026, 12, id - 300)),
      ]);
      await markMissing([307]);
      final app = await appAsset(takenAt: at(2026, 12, 20));
      for (var id = 301; id <= 305; id++) {
        await tag(await assetOf(id), ['beach']);
      }
      for (var id = 301; id <= 303; id++) {
        await tag(await assetOf(id), ['family']);
      }
      await tag(await assetOf(301), ['sunset']);
      await tag(await assetOf(306), ['food']);
      await tag(await assetOf(307), ['family', 'sunset']);
      await tag(app, ['family', 'sunset']);

      kuta = await moment('Kuta Beach', date: '2026-12-02');
      final secret = await moment('Secret', date: '2026-12-03', locked: true);
      await link(kuta, [
        await assetOf(301),
        await assetOf(302),
        await assetOf(307),
        app,
      ]);
      await link(secret, [
        for (var id = 301; id <= 304; id++) await assetOf(id),
      ]);
    });

    test('offers co-occurring tags and unlocked moments with their counts, '
        'biggest first', () async {
      expect(sug(await repo.narrowDown([tagT('beach')])), [
        (SearchKind.tag, 'family', 'family', 3),
        (SearchKind.moment, '$kuta', 'Kuta Beach', 2),
        (SearchKind.tag, 'sunset', 'sunset', 1),
      ]);
      expect(sug(await repo.narrowDown([yearT(2026)], limit: 3)), [
        (SearchKind.tag, 'beach', 'beach', 5),
        (SearchKind.tag, 'family', 'family', 3),
        (SearchKind.moment, '$kuta', 'Kuta Beach', 2),
      ]);
    });

    test('leaves out tokens already in the search and ones every item '
        'has', () async {
      // beach is on all 3 family items.
      expect(sug(await repo.narrowDown([tagT('family')])), [
        (SearchKind.moment, '$kuta', 'Kuta Beach', 2),
        (SearchKind.tag, 'sunset', 'sunset', 1),
      ]);
      expect(sug(await repo.narrowDown([momentT(kuta, 'Kuta Beach')])), [
        (SearchKind.tag, 'sunset', 'sunset', 1),
      ]);
      expect(await repo.narrowDown([tagT('food')]), isEmpty);
      expect(sug(await repo.narrowDown([tagT('beach'), tagT('family')])), [
        (SearchKind.moment, '$kuta', 'Kuta Beach', 2),
        (SearchKind.tag, 'sunset', 'sunset', 1),
      ]);
    });

    test('keeps to the limit', () async {
      expect(sug(await repo.narrowDown([tagT('beach')], limit: 2)), [
        (SearchKind.tag, 'family', 'family', 3),
        (SearchKind.moment, '$kuta', 'Kuta Beach', 2),
      ]);
      expect(sug(await repo.narrowDown([tagT('beach')], limit: 1)), [
        (SearchKind.tag, 'family', 'family', 3),
      ]);
    });

    test('is empty without tokens or without results', () async {
      expect(await repo.narrowDown(const []), isEmpty);
      expect(await repo.narrowDown(const [videoT]), isEmpty);
      expect(await repo.narrowDown([tagT('nothing')]), isEmpty);
    });
  });

  group('SearchToken', () {
    test('equality and hash use kind and value, not the label', () {
      const a = SearchToken(SearchKind.tag, 'beach', 'beach');
      const b = SearchToken(SearchKind.tag, 'beach', 'Beach!');
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect({a, b}, hasLength(1));
      expect(a, isNot(const SearchToken(SearchKind.album, 'beach', 'beach')));
      expect(a, isNot(const SearchToken(SearchKind.tag, 'sea', 'beach')));
      expect([a].contains(b), isTrue);
    });

    test('toJson / fromJson', () {
      const t = SearchToken(SearchKind.month, '12', 'December');
      expect(t.toJson(), {'k': 'month', 'v': '12', 'l': 'December'});
      final back = SearchToken.fromJson(t.toJson())!;
      expect(back.kind, SearchKind.month);
      expect(back.value, '12');
      expect(back.label, 'December');

      for (final k in SearchKind.values) {
        final token = SearchToken(k, 'v', 'l');
        final r = SearchToken.fromJson(token.toJson())!;
        expect((r.kind, r.value, r.label), (k, 'v', 'l'));
      }

      expect(SearchToken.fromJson(null), isNull);
      expect(SearchToken.fromJson('tag'), isNull);
      expect(SearchToken.fromJson(const {'k': 'nope', 'v': 'x'}), isNull);
      expect(SearchToken.fromJson(const {'v': 'x'}), isNull);
      final bare = SearchToken.fromJson(const {'k': 'untagged'})!;
      expect(
        (bare.kind, bare.value, bare.label),
        (SearchKind.untagged, '', ''),
      );
    });
  });
}
