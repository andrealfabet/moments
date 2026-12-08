import 'package:flutter_test/flutter_test.dart';
import 'package:moments/core/tag_normalizer.dart';

void main() {
  group('normalizeTag', () {
    test('lowercases and trims', () {
      expect(normalizeTag('  Kuliner '), 'kuliner');
    });
    test('spaces become a single dash', () {
      expect(normalizeTag('Liburan Bali'), 'liburan-bali');
      expect(normalizeTag('liburan   bali'), 'liburan-bali');
    });
    test('keeps only a-z, 0-9 and dash', () {
      expect(normalizeTag('Café & Kopi #1'), 'caf-kopi-1');
    });
    test('collapses dashes and strips leading/trailing ones', () {
      expect(normalizeTag('--kuliner--malam-'), 'kuliner-malam');
    });
    test('empty when nothing valid', () {
      expect(normalizeTag('  ###  '), '');
    });
  });

  group('normalizeTagWhileTyping', () {
    test('keeps trailing dash so the next word can be typed', () {
      expect(normalizeTagWhileTyping('Liburan '), 'liburan-');
    });
    test('drops leading dash', () {
      expect(normalizeTagWhileTyping(' -bali'), 'bali');
    });
  });
}
