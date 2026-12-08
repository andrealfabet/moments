import 'dart:convert';

import 'package:flutter/services.dart';

/// OpenMoji sticker library (spec 013). Emoji designed by OpenMoji,
/// CC BY-SA 4.0 — see assets/openmoji/LICENSE.txt and the Credits screen.
///
/// Assets are produced by tool/openmoji_import.py:
/// `assets/openmoji/<HEXCODE>.svg` and `assets/openmoji/index.json`.
const openMojiIndexAsset = 'assets/openmoji/index.json';

String openMojiAsset(String hexcode) => 'assets/openmoji/$hexcode.svg';

/// Picker labels for the OpenMoji groups in index.json.
const openMojiGroupLabels = <String, String>{
  'smileys': 'Smileys',
  'people': 'People',
  'animals': 'Animals',
  'food': 'Food',
  'travel': 'Travel',
  'activities': 'Activities',
  'objects': 'Objects',
  'symbols': 'Symbols',
  'flags': 'Flags',
  'extras': 'Extras',
};

/// Section titles shown above a group's grid.
const openMojiGroupTitles = <String, String>{
  'smileys': 'Smileys & emotion',
  'people': 'People & body',
  'animals': 'Animals & nature',
  'food': 'Food & drink',
  'travel': 'Travel & places',
  'activities': 'Activities',
  'objects': 'Objects',
  'symbols': 'Symbols',
  'flags': 'Flags',
  'extras': 'OpenMoji extras',
};

class OpenMojiItem {
  const OpenMojiItem(this.hexcode, this.name, this.group, this.tags);

  final String hexcode;
  final String name;
  final int group;

  /// Lowercase space-separated search tags.
  final String tags;
}

class OpenMojiIndex {
  OpenMojiIndex._(this.version, this.groups, this.items, this.variants)
    : _byGroup = {
        for (var g = 0; g < groups.length; g++)
          g: [
            for (final i in items)
              if (i.group == g) i,
          ],
      },
      _names = {for (final i in items) i.hexcode: i.name},
      _words = [for (final i in items) searchWords('${i.name} ${i.tags}')];

  final String version;

  /// Group ids in picker order (keys of [openMojiGroupLabels]).
  final List<String> groups;

  /// Base emoji (no skin-tone variants).
  final List<OpenMojiItem> items;

  /// Skin-tone variants per base hexcode.
  final Map<String, List<String>> variants;

  final Map<int, List<OpenMojiItem>> _byGroup;
  final Map<String, String> _names;
  final List<List<String>> _words;

  /// Every sticker file available: base emoji + variants.
  int get total =>
      items.length + variants.values.fold<int>(0, (n, v) => n + v.length);

  static OpenMojiIndex? _cached;

  /// Loads index.json once from the bundle.
  static Future<OpenMojiIndex> load() async => _cached ??= OpenMojiIndex.parse(
    await rootBundle.loadString(openMojiIndexAsset),
  );

  factory OpenMojiIndex.parse(String json) {
    final map = jsonDecode(json) as Map<String, Object?>;
    return OpenMojiIndex._(
      map['v'] as String? ?? '',
      (map['groups'] as List).cast<String>(),
      [
        for (final row in (map['items'] as List))
          OpenMojiItem(
            (row as List)[0] as String,
            row[1] as String,
            row[2] as int,
            row[3] as String,
          ),
      ],
      {
        for (final e in (map['variants'] as Map<String, Object?>).entries)
          e.key: (e.value as List).cast<String>(),
      },
    );
  }

  List<OpenMojiItem> inGroup(int group) => _byGroup[group] ?? const [];

  String? nameOf(String hexcode) => _names[hexcode];

  /// Base emoji where every word of [query] starts a word of the name or
  /// tags ("cat" finds "cat face", not "intoxicated").
  List<OpenMojiItem> search(String query, {int limit = 240}) {
    final words = searchWords(query);
    if (words.isEmpty) return const [];
    final result = <OpenMojiItem>[];
    for (var n = 0; n < items.length; n++) {
      final hay = _words[n];
      if (words.every((w) => hay.any((h) => h.startsWith(w)))) {
        result.add(items[n]);
        if (result.length >= limit) break;
      }
    }
    return result;
  }
}

/// Lowercase words of [text] (letters and digits).
List<String> searchWords(String text) => text
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9]+'))
    .where((w) => w.isNotEmpty)
    .toList();
