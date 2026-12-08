import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moments/data/repository.dart';

List<Map<String, Object?>> _elements(String? json) => [
  for (final e in (jsonDecode(json!) as Map)['elements'] as List)
    Map<String, Object?>.from(e as Map),
];

void main() {
  const a =
      '{"v":1,"elements":[{"id":"a","type":"text","x":0.5,"y":0.4,"w":0.6}]}';
  const b =
      '{"v":1,"elements":[{"id":"b","type":"text","x":0.5,"y":0.2,"w":0.5}]}';

  test('empty source keeps the target page', () {
    expect(mergeNotesJson(a, null), a);
    expect(mergeNotesJson(a, ''), a);
  });

  test('empty target takes the source page', () {
    expect(mergeNotesJson(null, b), b);
  });

  test('source elements are appended below target elements', () {
    final merged = _elements(mergeNotesJson(a, b));
    expect(merged.map((e) => e['id']), ['a', 'b']);
    final bottomOfA = 0.4 + 0.6;
    expect((merged[1]['y'] as num).toDouble(), greaterThan(bottomOfA));
  });
}
