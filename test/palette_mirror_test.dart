import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moments/features/diary/page_model.dart';

void main() {
  group('palette', () {
    test('has 30 unique colors in 5 rows of 6', () {
      expect(colorPalette, hasLength(30));
      expect(
        colorPalette.map((c) => c.hex.toUpperCase()).toSet(),
        hasLength(30),
      );
    });

    test('default recent colors are 6 palette colors', () {
      final hexes = colorPalette.map((c) => c.hex).toSet();
      expect(defaultRecentColors, hasLength(6));
      expect(defaultRecentColors.every(hexes.contains), isTrue);
    });
  });

  group('colorFromKey', () {
    test('reads #RRGGBB hex', () {
      expect(colorFromKey('#1E88E5'), const Color(0xFF1E88E5));
    });

    test('keeps legacy color names working', () {
      expect(colorFromKey('red'), const Color(0xFFFF4D2E));
      expect(colorFromKey('ink'), const Color(0xFF141414));
    });

    test('falls back to ink for unknown values', () {
      expect(colorFromKey('nope'), const Color(0xFF141414));
      expect(colorFromKey('#12'), const Color(0xFF141414));
    });
  });

  group('pushRecentColor', () {
    test('moves the color to the front without duplicates', () {
      final r = pushRecentColor(['#AAAAAA', '#BBBBBB', '#CCCCCC'], '#bbbbbb');
      expect(r, ['#bbbbbb', '#AAAAAA', '#CCCCCC']);
    });

    test('keeps at most 6', () {
      final r = pushRecentColor(defaultRecentColors, '#000001');
      expect(r, hasLength(6));
      expect(r.first, '#000001');
      expect(r.contains(defaultRecentColors.last), isFalse);
    });
  });

  test('flipX survives JSON round-trip and is omitted when false', () {
    final flipped = PageElement(
      id: 'a',
      type: ElementType.sticker,
      x: 0.5,
      y: 0.5,
      w: 0.3,
      sticker: 'b:arrow',
      aspect: 0.8,
      flipX: true,
    );
    final page = DiaryPageData([flipped]);
    expect(DiaryPageData.parse(page.toJson()).elements.single.flipX, isTrue);

    final plain = PageElement(
      id: 'b',
      type: ElementType.sticker,
      x: 0.5,
      y: 0.5,
      w: 0.3,
    );
    expect(plain.toJson().containsKey('fx'), isFalse);
  });
}
