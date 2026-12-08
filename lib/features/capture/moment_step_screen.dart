import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import 'capture_flow.dart';

/// Step 4: choose an existing moment or create one (mandatory),
/// then save the whole draft batch (Step 5).
class MomentStepScreen extends StatefulWidget {
  const MomentStepScreen({
    super.key,
    required this.itemCount,
    required this.tags,
  });

  final int itemCount;
  final List<String> tags;

  @override
  State<MomentStepScreen> createState() => _MomentStepScreenState();
}

class _MomentStepScreenState extends State<MomentStepScreen> {
  final _repo = MomentsRepository.instance;
  final _controller = TextEditingController();
  List<Moment> _suggestions = [];
  Moment? _selected;
  DateTime _newDate = DateTime.now();
  bool _saving = false;
  int _query = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    _refreshSuggestions();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _name => _controller.text.trim();

  void _onTextChanged() {
    if (_selected != null && _selected!.name != _controller.text) {
      setState(() => _selected = null);
    }
    _refreshSuggestions();
  }

  Future<void> _refreshSuggestions() async {
    final id = ++_query;
    final result = await _repo.suggestMoments(_controller.text);
    if (!mounted || id != _query) return;
    setState(() => _suggestions = result);
  }

  void _select(Moment m) {
    _controller.removeListener(_onTextChanged);
    _controller.text = m.name;
    _controller.addListener(_onTextChanged);
    setState(() => _selected = m);
    FocusScope.of(context).unfocus();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _newDate,
      firstDate: DateTime(1970),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _newDate = picked);
  }

  bool get _canSave => !_saving && (_selected != null || _name.isNotEmpty);

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final name = _selected?.name ?? _name;
      await _repo.commitDraft(
        tags: widget.tags,
        existingMomentId: _selected?.id,
        newMomentName: _selected == null ? _name : null,
        newMomentDate: _selected == null ? _newDate : null,
      );
      if (!mounted) return;
      finishCaptureFlow(
        context,
        message: '${itemCount(widget.itemCount)} saved to "$name"',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save. Please try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final newDateKey = toDateKey(_newDate);
    final exactExisting = _suggestions.any(
      (m) =>
          m.name.toLowerCase() == _name.toLowerCase() &&
          m.dateKey == newDateKey,
    );
    final showCreate = _selected == null && _name.isNotEmpty && !exactExisting;

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                'Moment',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  Text(
                    '${itemCount(widget.itemCount)} ·',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  for (final t in widget.tags)
                    Text(t, style: TextStyle(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _controller,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Moment name',
                  hintText: 'e.g. Birthday dinner',
                ),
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
                      title: Text('Create moment "$_name"'),
                      subtitle: Text(formatMomentDate(newDateKey)),
                      trailing: TextButton(
                        onPressed: _pickDate,
                        child: const Text('Change date'),
                      ),
                    ),
                  if (_suggestions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(
                        _name.isEmpty ? 'Recent moments' : 'Existing moments',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  for (final m in _suggestions)
                    ListTile(
                      title: Text(m.name),
                      subtitle: Text(formatMomentDate(m.dateKey)),
                      trailing: _selected?.id == m.id
                          ? Icon(Icons.check, color: scheme.onSurface)
                          : null,
                      selected: _selected?.id == m.id,
                      onTap: () => _select(m),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: _canSave ? _save : null,
                child: Text(_saving ? 'Saving…' : 'Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
