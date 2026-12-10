import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';

/// "Add to moment" sheet (spec 022, Gallery selection and viewer): pick an
/// unlocked moment, or create a new one (name + date, as in the Moment step).
/// The photos keep their tags; no tag is required.
Future<void> showAddToMomentSheet(BuildContext context, List<int> assetIds) {
  if (assetIds.isEmpty) return Future.value();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AddToMomentSheet(assetIds: assetIds),
  );
}

class _AddToMomentSheet extends StatefulWidget {
  const _AddToMomentSheet({required this.assetIds});

  final List<int> assetIds;

  @override
  State<_AddToMomentSheet> createState() => _AddToMomentSheetState();
}

class _AddToMomentSheetState extends State<_AddToMomentSheet> {
  final _repo = MomentsRepository.instance;
  final _search = TextEditingController();
  final _name = TextEditingController();
  List<Moment> _moments = [];
  bool _creating = false;
  DateTime _date = DateTime.now();
  bool _saving = false;
  int _query = 0;

  @override
  void initState() {
    super.initState();
    _search.addListener(_refresh);
    _name.addListener(() => setState(() {}));
    _refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    super.dispose();
  }

  /// Unlocked moments matching the search, newest first.
  Future<void> _refresh() async {
    final id = ++_query;
    final result = await _repo.suggestMoments(_search.text, limit: 50);
    if (!mounted || id != _query) return;
    setState(() => _moments = [...result.where((m) => !m.locked)]);
  }

  void _startNew() {
    _name.text = _search.text.trim();
    setState(() => _creating = true);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1970),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  /// Adds the photos to the moment [momentId] gives, then closes with a
  /// message ("Added to Bali Trip" / "Already in Bali Trip").
  Future<void> _save(Future<int> Function() momentId, String name) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final id = await momentId();
      final added = await _repo.addAssetsToMoment(id, widget.assetIds);
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppMessage(added == 0 ? 'Already in $name' : 'Added to $name');
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppMessage('Could not add. Please try again.');
    }
  }

  void _addTo(Moment m) => _save(() async => m.id, m.name);

  void _createAndAdd() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    _save(() => _repo.createMoment(name, _date), name);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final title = TextStyle(
      fontFamily: displayFont,
      fontSize: 22,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.3,
      color: scheme.onSurface,
    );
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: SafeArea(
          child: _creating
              ? _buildNew(context, title, muted)
              : _buildList(context, title, muted),
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context, TextStyle title, TextStyle muted) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 2),
          child: Text('Add to moment', style: title),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(itemCount(widget.assetIds.length), style: muted),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search moments',
              prefixIcon: Icon(Icons.search, color: scheme.onSurfaceVariant),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('New moment'),
                subtitle: _search.text.trim().isEmpty
                    ? null
                    : Text('"${_search.text.trim()}"'),
                onTap: _saving ? null : _startNew,
              ),
              if (_moments.isEmpty && _search.text.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text('No moment with this name.', style: muted),
                ),
              for (final m in _moments)
                ListTile(
                  title: Text(
                    m.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(formatMomentDate(m.dateKey)),
                  onTap: _saving ? null : () => _addTo(m),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNew(BuildContext context, TextStyle title, TextStyle muted) {
    final canSave = !_saving && _name.text.trim().isNotEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back',
              onPressed: () => setState(() => _creating = false),
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 4),
            Expanded(child: Text('New moment', style: title)),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            labelText: 'Moment name',
            hintText: 'e.g. Birthday dinner',
          ),
          onSubmitted: (_) => _createAndAdd(),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: const Icon(Icons.event_outlined),
          title: Text(formatMomentDate(toDateKey(_date))),
          trailing: TextButton(
            onPressed: _pickDate,
            child: const Text('Change date'),
          ),
          onTap: _pickDate,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: canSave ? _createAndAdd : null,
          child: Text(_saving ? 'Adding…' : 'Add'),
        ),
      ],
    );
  }
}
