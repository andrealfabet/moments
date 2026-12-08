import 'package:material_ui/material_ui.dart';

import '../../data/repository.dart';
import '../../widgets/tag_editor.dart';
import 'capture_flow.dart';
import 'moment_step_screen.dart';

/// Step 3: tags for the whole draft batch (mandatory, min. 1).
/// With [targetMomentId] (adding to an existing moment) the batch is saved
/// directly; otherwise the moment step follows.
class TagStepScreen extends StatefulWidget {
  const TagStepScreen({
    super.key,
    required this.itemCount,
    this.initialTags = const [],
    this.targetMomentId,
    this.targetLabel,
  });

  final int itemCount;
  final List<String> initialTags;
  final int? targetMomentId;
  final String? targetLabel;

  @override
  State<TagStepScreen> createState() => _TagStepScreenState();
}

class _TagStepScreenState extends State<TagStepScreen> {
  late final _tags = TagEditorController(widget.initialTags);
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _tags.addListener(_changed);
  }

  @override
  void dispose() {
    _tags.removeListener(_changed);
    _tags.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  bool get _isDirectSave => widget.targetMomentId != null;

  Future<void> _continue() async {
    final tags = _tags.effectiveTags;
    if (tags.isEmpty || _saving) return;
    if (!_isDirectSave) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              MomentStepScreen(itemCount: widget.itemCount, tags: tags),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await MomentsRepository.instance.commitDraft(
        tags: tags,
        existingMomentId: widget.targetMomentId,
      );
      if (!mounted) return;
      finishCaptureFlow(
        context,
        message: '${widget.itemCount} item ditambahkan',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal menyimpan. Coba lagi.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = widget.targetLabel == null
        ? 'Untuk ${widget.itemCount} item. Huruf kecil, angka, dan tanda hubung.'
        : 'Untuk ${widget.itemCount} item baru di ${widget.targetLabel}.';
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  Text(
                    'Tag',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 20),
                  TagEditor(
                    controller: _tags,
                    autofocus: widget.initialTags.isEmpty,
                    onSubmitEmpty: _continue,
                    maxSuggestions: 8,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: _tags.hasAny && !_saving ? _continue : null,
                child: Text(
                  _isDirectSave
                      ? (_saving ? 'Menyimpan…' : 'Simpan')
                      : 'Lanjut',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
