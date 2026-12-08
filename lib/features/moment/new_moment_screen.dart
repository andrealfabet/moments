import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../widgets/tag_editor.dart';
import '../capture/capture_flow.dart';

/// Alur B (Moment-first, REQUIREMENTS 5.2): name + date + tags first,
/// then the camera / gallery. The moment is created when media is saved,
/// so an abandoned form never leaves an empty moment behind.
class NewMomentScreen extends StatefulWidget {
  const NewMomentScreen({super.key});

  @override
  State<NewMomentScreen> createState() => _NewMomentScreenState();
}

class _NewMomentScreenState extends State<NewMomentScreen> {
  final _repo = MomentsRepository.instance;
  final _name = TextEditingController();
  final _tags = TagEditorController();
  DateTime _date = DateTime.now();
  Moment? _existing;
  int _check = 0;

  @override
  void initState() {
    super.initState();
    _name.addListener(_onChanged);
    _tags.addListener(_onChanged);
  }

  @override
  void dispose() {
    _name.dispose();
    _tags.dispose();
    super.dispose();
  }

  void _onChanged() {
    setState(() {});
    _checkExisting();
  }

  Future<void> _checkExisting() async {
    final id = ++_check;
    final name = _name.text.trim();
    final found = name.isEmpty ? null : await _repo.findMoment(name, _date);
    if (mounted && id == _check) setState(() => _existing = found);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1970),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() => _date = picked);
    _checkExisting();
  }

  bool get _canContinue => _name.text.trim().isNotEmpty && _tags.hasAny;

  void _continue() {
    if (!_canContinue) return;
    openCapture(
      context,
      replace: true,
      target: CaptureTarget.newMoment(
        newName: _name.text.trim(),
        newDate: _date,
        tags: _tags.effectiveTags,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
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
                  Text('Momen baru', style: textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Beri nama dulu, lalu ambil atau pilih fotonya.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _name,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Nama momen',
                      hintText: 'mis. Ulang tahun ibu',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _DateField(date: _date, onTap: _pickDate),
                  if (_existing != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Momen "${momentLabel(_existing!.name, _existing!.dateKey)}" sudah ada. Media baru akan ditambahkan ke sana.',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  const SizedBox(height: 28),
                  Text('Tag', style: textTheme.titleMedium),
                  const SizedBox(height: 12),
                  TagEditor(controller: _tags, onSubmitEmpty: _continue),
                  const SizedBox(height: 24),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: _canContinue ? _continue : null,
                child: const Text('Lanjut ke kamera'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.date, required this.onTap});

  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Tanggal momen',
          suffixIcon: Icon(Icons.calendar_today_outlined, size: 20),
        ),
        child: Text(formatMomentDate(toDateKey(date))),
      ),
    );
  }
}
