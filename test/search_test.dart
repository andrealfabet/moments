import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moments/data/notes_text.dart';
import 'package:moments/data/repository.dart';
import 'package:moments/features/search/search_screen.dart';

void main() {
  group('notesPlainText', () {
    test('null / empty / invalid', () {
      expect(notesPlainText(null), isNull);
      expect(notesPlainText(''), isNull);
      expect(notesPlainText('{oops'), isNull);
    });

    test('keeps text elements, skips placeholders and other types', () {
      const json =
          '{"v":1,"elements":['
          '{"type":"text","text":"Sunset at the beach"},'
          '{"type":"text","text":"Moment title","ph":true},'
          '{"type":"photo","mediaId":1},'
          '{"type":"text","text":"  We swam  "}]}';
      expect(notesPlainText(json), 'Sunset at the beach\nWe swam');
    });

    test('page with only placeholders has no text', () {
      expect(
        notesPlainText('{"elements":[{"type":"text","text":"x","ph":true}]}'),
        isNull,
      );
    });
  });

  test('escapeLike escapes wildcard characters', () {
    // Every backslash in the input is doubled, % and _ get a backslash.
    expect(escapeLike(r'50%_off\x'), r'50\%\_off\\x');
  });

  group('textSnippet', () {
    test('returns null without a match', () {
      expect(textSnippet('hello world', 'xyz'), isNull);
      expect(textSnippet(null, 'a'), isNull);
    });

    test('cuts around the match with ellipses', () {
      final long = '${'a' * 100} beach ${'b' * 100}';
      final s = textSnippet(long, 'BEACH', radius: 10)!;
      expect(s.startsWith('…'), isTrue);
      expect(s.endsWith('…'), isTrue);
      expect(s.toLowerCase(), contains('beach'));
    });
  });

  test('highlight bolds every case-insensitive match', () {
    final span = highlight(
      'Beach day at the beach',
      'beach',
      const TextStyle(),
    );
    final bold = span.children!
        .cast<TextSpan>()
        .where((c) => c.style?.fontWeight == FontWeight.w700)
        .map((c) => c.text)
        .toList();
    expect(bold, ['Beach', 'beach']);
  });
}
