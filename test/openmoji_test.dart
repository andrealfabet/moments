import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moments/features/diary/openmoji.dart';

void main() {
  late OpenMojiIndex index;

  setUpAll(() {
    index = OpenMojiIndex.parse(File(openMojiIndexAsset).readAsStringSync());
  });

  test('index matches OpenMoji 17.0.0 import', () {
    expect(index.version, '17.0.0');
    expect(index.items.length, greaterThan(2400));
    expect(index.total, greaterThan(4400));
  });

  test('every group has a label, a title and at least one emoji', () {
    for (var g = 0; g < index.groups.length; g++) {
      final id = index.groups[g];
      expect(openMojiGroupLabels.containsKey(id), isTrue, reason: id);
      expect(openMojiGroupTitles.containsKey(id), isTrue, reason: id);
      expect(index.inGroup(g), isNotEmpty, reason: id);
    }
  });

  test('every indexed emoji and skin-tone variant has an SVG asset', () {
    final missing = <String>[
      for (final i in index.items)
        if (!File(openMojiAsset(i.hexcode)).existsSync()) i.hexcode,
      for (final v in index.variants.values.expand((v) => v))
        if (!File(openMojiAsset(v)).existsSync()) v,
    ];
    expect(missing, isEmpty);
  });

  test('variants belong to an indexed base emoji', () {
    final bases = index.items.map((i) => i.hexcode).toSet();
    expect(index.variants.keys.every(bases.contains), isTrue);
    expect(index.variants['1F44B'], hasLength(5)); // waving hand, 5 tones
  });

  test('search matches word starts in name and tags, all words required', () {
    final cats = index.search('cat').map((i) => i.hexcode);
    expect(cats, contains('1F431'));
    expect(cats, isNot(contains('1F974'))); // "woozy" (intoxicated)
    expect(index.search('grinning face').first.hexcode, '1F600');
    expect(index.search(''), isEmpty);
    expect(index.search('zzzz-no-such-sticker'), isEmpty);
  });

  test('license file is bundled', () {
    expect(
      File('assets/openmoji/LICENSE.txt').readAsStringSync(),
      contains('CC BY-SA 4.0'),
    );
  });
}
