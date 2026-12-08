import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/tag_normalizer.dart';
import '../data/repository.dart';

/// Tag chips + input with live normalization and suggestions.
/// Used by the tag step, the new-moment form and per-media tag editing.
/// Not scrollable itself: place it inside a ListView / scroll view.
class TagEditor extends StatefulWidget {
  const TagEditor({
    super.key,
    required this.controller,
    this.autofocus = false,
    this.onSubmitEmpty,
    this.maxSuggestions = 6,
  });

  final TagEditorController controller;
  final bool autofocus;

  /// Called when the user presses Enter on an empty field.
  final VoidCallback? onSubmitEmpty;
  final int maxSuggestions;

  @override
  State<TagEditor> createState() => _TagEditorState();
}

/// Holds selected tags and the text being typed.
class TagEditorController extends ChangeNotifier {
  TagEditorController([Iterable<String> initial = const []])
    : _tags = [...initial];

  final List<String> _tags;
  final TextEditingController text = TextEditingController();

  List<String> get tags => List.unmodifiable(_tags);

  String get pending => normalizeTag(text.text);

  /// Selected tags plus whatever is still typed in the field.
  List<String> get effectiveTags {
    final p = pending;
    return p.isEmpty || _tags.contains(p) ? tags : [..._tags, p];
  }

  bool get hasAny => effectiveTags.isNotEmpty;

  void add(String raw) {
    final tag = normalizeTag(raw);
    if (tag.isNotEmpty && !_tags.contains(tag)) _tags.add(tag);
    text.clear();
    notifyListeners();
  }

  void remove(String tag) {
    _tags.remove(tag);
    notifyListeners();
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }
}

class _TagEditorState extends State<TagEditor> {
  final _repo = MomentsRepository.instance;
  final _focus = FocusNode();
  List<String> _suggestions = [];
  int _query = 0;

  TagEditorController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _c.text.addListener(_refreshSuggestions);
    _refreshSuggestions();
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    _c.text.removeListener(_refreshSuggestions);
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
    _refreshSuggestions();
  }

  Future<void> _refreshSuggestions() async {
    final id = ++_query;
    final result = await _repo.suggestTags(
      _c.text.text,
      limit: widget.maxSuggestions + 4,
    );
    if (!mounted || id != _query) return;
    setState(
      () => _suggestions = result
          .where((t) => !_c.tags.contains(t))
          .take(widget.maxSuggestions)
          .toList(),
    );
  }

  void _add(String v) {
    _c.add(v);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pending = _c.pending;
    final showCreate =
        pending.isNotEmpty &&
        !_c.tags.contains(pending) &&
        !_suggestions.contains(pending);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_c.tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in _c.tags)
                  InputChip(
                    label: Text(t),
                    onDeleted: () => _c.remove(t),
                    deleteButtonTooltipMessage: 'Hapus tag $t',
                  ),
              ],
            ),
          ),
        TextField(
          controller: _c.text,
          focusNode: _focus,
          autofocus: widget.autofocus,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            TextInputFormatter.withFunction((oldValue, newValue) {
              final text = normalizeTagWhileTyping(newValue.text);
              return TextEditingValue(
                text: text,
                selection: TextSelection.collapsed(offset: text.length),
              );
            }),
          ],
          decoration: const InputDecoration(
            labelText: 'Tambah tag',
            hintText: 'mis. liburan-bali',
          ),
          onSubmitted: (v) =>
              v.isEmpty ? widget.onSubmitEmpty?.call() : _add(v),
        ),
        const SizedBox(height: 4),
        if (showCreate)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: const Icon(Icons.add),
            title: Text('Buat tag "$pending"'),
            onTap: () => _add(pending),
          ),
        for (final s in _suggestions)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(Icons.sell_outlined, color: scheme.onSurfaceVariant),
            title: Text(s),
            onTap: () => _add(s),
          ),
      ],
    );
  }
}
