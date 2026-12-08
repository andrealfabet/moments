import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moments/features/diary/page_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DiaryPageData', () {
    test('null / empty / invalid JSON gives an empty page', () {
      expect(DiaryPageData.parse(null).elements, isEmpty);
      expect(DiaryPageData.parse('').elements, isEmpty);
      expect(DiaryPageData.parse('{not json').elements, isEmpty);
    });

    test('round-trips photo and text elements', () {
      final page = DiaryPageData([
        PageElement(
          id: 'p1',
          type: ElementType.photo,
          x: 0.4,
          y: 0.7,
          w: 0.6,
          rotation: 0.1,
          mediaId: 12,
          aspect: 1.5,
          frame: false,
        ),
        PageElement(
          id: 't1',
          type: ElementType.text,
          x: 0.5,
          y: 1.2,
          w: 0.8,
          text: 'Hari yang cerah',
          fontSize: 0.075,
          color: 'red',
          bold: true,
          align: TextAlign.center,
          font: PageFont.display,
        ),
      ]);

      final copy = DiaryPageData.parse(page.toJson());
      expect(copy.elements, hasLength(2));

      final photo = copy.elements[0];
      expect(photo.type, ElementType.photo);
      expect(photo.mediaId, 12);
      expect(photo.aspect, 1.5);
      expect(photo.frame, isFalse);
      expect(photo.rotation, closeTo(0.1, 1e-9));

      final text = copy.elements[1];
      expect(text.text, 'Hari yang cerah');
      expect(text.fontSize, 0.075);
      expect(text.color, 'red');
      expect(text.bold, isTrue);
      expect(text.align, TextAlign.center);
      expect(text.font, PageFont.display);
      expect(copy.plainText, 'Hari yang cerah');
    });

    test('copyWith keeps content and changes id / position', () {
      final e = PageElement(
        id: 'a',
        type: ElementType.text,
        x: 0.5,
        y: 0.5,
        w: 0.5,
        text: 'x',
      );
      final c = e.copyWith(id: 'b', x: 0.6);
      expect(c.id, 'b');
      expect(c.x, 0.6);
      expect(c.y, 0.5);
      expect(c.text, 'x');
    });
  });

  group('layout', () {
    test('framed photo size keeps the image aspect inside the border', () {
      final e = PageElement(
        id: 'p',
        type: ElementType.photo,
        x: 0.5,
        y: 0.5,
        w: 0.5,
        aspect: 2,
      );
      const pageWidth = 400.0;
      final size = elementSize(e, pageWidth);
      final b = photoFrameWidth(e, pageWidth);
      expect(size.width, 200);
      expect(size.height, closeTo((200 - 2 * b) * 2 + 2 * b, 1e-9));
    });

    test('page grows below the lowest element and has a minimum height', () {
      expect(pageHeight([], 400, 560), 560);
      final low = PageElement(
        id: 'p',
        type: ElementType.photo,
        x: 0.5,
        y: 3,
        w: 0.5,
        aspect: 1,
        frame: false,
      );
      expect(pageHeight([low], 400, 560), greaterThan(3 * 400));
    });
  });

  group('sticker & drawing', () {
    test('sticker and drawing round-trip', () {
      final page = DiaryPageData([
        PageElement(
          id: 's',
          type: ElementType.sticker,
          x: 0.2,
          y: 0.3,
          w: 0.3,
          sticker: 'b:heart',
          aspect: 0.28,
        ),
        PageElement(
          id: 'd',
          type: ElementType.drawing,
          x: 0.5,
          y: 0.5,
          w: 0.4,
          aspect: 0.5,
          strokes: [
            DrawStroke(
              color: 'red',
              width: 0.02,
              points: const [
                Offset(0.1, 0.1),
                Offset(0.5, 0.25),
                Offset(0.9, 0.4),
              ],
            ),
          ],
        ),
      ]);
      final copy = DiaryPageData.parse(page.toJson());
      expect(copy.elements[0].sticker, 'b:heart');
      expect(copy.elements[0].aspect, 0.28);
      final d = copy.elements[1];
      expect(d.type, ElementType.drawing);
      expect(d.strokes.single.color, 'red');
      expect(d.strokes.single.points, hasLength(3));
      expect(d.strokes.single.points[1].dx, closeTo(0.5, 1e-4));
    });

    test('sticker and drawing size follow width and aspect', () {
      final e = PageElement(
        id: 's',
        type: ElementType.sticker,
        x: 0.5,
        y: 0.5,
        w: 0.5,
        aspect: 0.5,
      );
      expect(elementSize(e, 400), const Size(200, 100));
    });

    test('unknown element type falls back to text instead of crashing', () {
      final page = DiaryPageData.parse(
        '{"v":1,"elements":[{"id":"x","type":"future-type","x":0.5,"y":0.5,"w":0.5}]}',
      );
      expect(page.elements.single.type, ElementType.text);
    });
  });

  test('voice element round-trip', () {
    final page = DiaryPageData([
      PageElement(
        id: 'v',
        type: ElementType.voice,
        x: 0.5,
        y: 0.5,
        w: 0.66,
        aspect: voiceAspect,
        voiceId: 7,
      ),
    ]);
    final e = DiaryPageData.parse(page.toJson()).elements.single;
    expect(e.type, ElementType.voice);
    expect(e.voiceId, 7);
    expect(elementSize(e, 300).height, closeTo(300 * 0.66 * voiceAspect, 1e-9));
  });
}
