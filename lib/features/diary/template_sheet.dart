import 'package:material_ui/material_ui.dart';

import 'page_elements.dart';
import 'page_model.dart';
import 'templates.dart';

/// Template picker as a horizontal carousel with live previews (FR-11.8).
Future<PageTemplate?> showTemplateSheet(
  BuildContext context, {
  required bool pageHasContent,
}) {
  return showModalBottomSheet<PageTemplate>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _TemplateSheet(pageHasContent: pageHasContent),
  );
}

class _TemplateSheet extends StatefulWidget {
  const _TemplateSheet({required this.pageHasContent});

  final bool pageHasContent;

  @override
  State<_TemplateSheet> createState() => _TemplateSheetState();
}

class _TemplateSheetState extends State<_TemplateSheet> {
  final _pages = PageController(viewportFraction: 0.68);
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final height = (MediaQuery.sizeOf(context).height * 0.45).clamp(
      280.0,
      460.0,
    );
    final current = pageTemplates[_index];
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(
              'Template',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Text(
              widget.pageHasContent
                  ? 'Geser untuk melihat. Template ditambahkan di bawah isi halaman.'
                  : 'Geser untuk melihat, ketuk untuk memakai.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          SizedBox(
            height: height,
            child: PageView.builder(
              controller: _pages,
              itemCount: pageTemplates.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final t = pageTemplates[i];
                return AnimatedScale(
                  duration: const Duration(milliseconds: 180),
                  scale: i == _index ? 1 : 0.92,
                  child: Semantics(
                    button: true,
                    label: 'Template ${t.name}',
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context, t),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: _TemplatePreview(template: t),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Text(
            current.name,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: FilledButton(
              onPressed: () => Navigator.pop(context, current),
              child: const Text('Pakai template ini'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Miniature render of a template using the real element widgets.
class _TemplatePreview extends StatelessWidget {
  const _TemplatePreview({required this.template});

  final PageTemplate template;

  @override
  Widget build(BuildContext context) {
    final elements = template.build();
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final h = c.maxHeight;
        return DecoratedBox(
          decoration: const BoxDecoration(
            color: pagePaper,
            boxShadow: [
              BoxShadow(
                color: Color(0x22000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: ClipRect(
            child: SizedBox(
              width: w,
              height: h,
              child: Stack(
                children: [
                  for (final e in elements)
                    () {
                      final size = elementSize(e, w);
                      return Positioned(
                        left: e.x * w - size.width / 2,
                        top: e.y * w - size.height / 2,
                        width: size.width,
                        height: size.height,
                        child: Transform.rotate(
                          angle: e.rotation,
                          child: PageElementView(
                            element: e,
                            pageWidth: w,
                            size: size,
                          ),
                        ),
                      );
                    }(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
