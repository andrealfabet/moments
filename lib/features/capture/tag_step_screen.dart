import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tag_normalizer.dart';
import '../../data/repository.dart';
import 'moment_step_screen.dart';

/// Step 3: tags for the whole draft batch (mandatory, min. 1).
class TagStepScreen extends StatefulWidget {
  const TagStepScreen({super.key, required this.itemCount});

  final int itemCount;

  @override
  State<TagStepScreen> createState() => _TagStepScreenState();
}

class _TagStepScreenState extends State<TagStepScreen> {
  final _repo = MomentsRepository.instance;
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final List<String> _tags = [];
  List<String> _suggestions = [];
  int _query = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_refreshSuggestions);
    _refreshSuggestions();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  String get _pending => normalizeTag(_controller.text);

  Future<void> _refreshSuggestions() async {
    final id = ++_query;
    final result = await _repo.suggestTags(_controller.text);
    if (!mounted || id != _query) return;
    setState(() =>
        _suggestions = result.where((t) => !_tags.contains(t)).toList());
  }

  void _add(String raw) {
    final tag = normalizeTag(raw);
    if (tag.isEmpty) return;
    setState(() {
      if (!_tags.contains(tag)) _tags.add(tag);
    });
    _controller.clear();
    _focus.requestFocus();
  }

  void _remove(String tag) {
    setState(() => _tags.remove(tag));
    _refreshSuggestions();
  }

  bool get _canContinue => _tags.isNotEmpty || _pending.isNotEmpty;

  void _continue() {
    if (_pending.isNotEmpty) _add(_pending);
    if (_tags.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MomentStepScreen(
          itemCount: widget.itemCount, tags: List.unmodifiable(_tags)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pending = _pending;
    final showCreate = pending.isNotEmpty &&
        !_tags.contains(pending) &&
        !_suggestions.contains(pending);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Tag',
                  style: Theme.of(context).textTheme.headlineMedium),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Untuk ${widget.itemCount} item. Huruf kecil, angka, dan tanda hubung.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 20),
            if (_tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in _tags)
                      InputChip(
                        label: Text(t),
                        onDeleted: () => _remove(t),
                        deleteButtonTooltipMessage: 'Hapus tag $t',
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                autofocus: true,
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
                  hintText: 'mis. liburan-bali',
                  labelText: 'Tambah tag',
                ),
                onSubmitted: (v) => v.isEmpty ? _continue() : _add(v),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  if (showCreate)
                    ListTile(
                      leading: const Icon(Icons.add),
                      title: Text('Buat tag "$pending"'),
                      onTap: () => _add(pending),
                    ),
                  for (final s in _suggestions)
                    ListTile(
                      leading: Icon(Icons.sell_outlined,
                          color: scheme.onSurfaceVariant),
                      title: Text(s),
                      onTap: () => _add(s),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: _canContinue ? _continue : null,
                child: const Text('Lanjut'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
