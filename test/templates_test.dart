import 'package:flutter_test/flutter_test.dart';
import 'package:moments/features/diary/page_model.dart';
import 'package:moments/features/diary/templates.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('six templates, each producing fresh elements', () {
    expect(pageTemplates, hasLength(6));
    for (final t in pageTemplates) {
      final a = t.build();
      final b = t.build();
      expect(a, isNotEmpty, reason: t.id);
      expect(
        a.map((e) => e.id).toSet().intersection(b.map((e) => e.id).toSet()),
        isEmpty,
        reason: 'ids must be new on every build (${t.id})',
      );
    }
  });

  test('template photo slots have no media and texts are placeholders', () {
    final els = pageTemplates.first.build();
    expect(
      els
          .where((e) => e.type == ElementType.photo)
          .every((e) => e.mediaId == null),
      isTrue,
    );
    expect(
      els.where((e) => e.type == ElementType.text).every((e) => e.placeholder),
      isTrue,
    );
  });

  test('placeholder flag survives JSON round-trip', () {
    final page = DiaryPageData(pageTemplates.last.build());
    final copy = DiaryPageData.parse(page.toJson());
    expect(copy.elements.every((e) => e.placeholder), isTrue);
  });

  test('contentBottom is 0 for empty page and grows with content', () {
    expect(contentBottom([]), 0);
    final els = pageTemplates.first.build();
    expect(contentBottom(els), greaterThan(1.0));
  });
}
