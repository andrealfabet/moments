import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/dates.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import 'moment_detail_screen.dart';

/// Edit name + date of a moment. If the new name + date already belongs to
/// another moment, offer to merge both moments.
class EditMomentScreen extends StatefulWidget {
  const EditMomentScreen({super.key, required this.moment});

  final Moment moment;

  @override
  State<EditMomentScreen> createState() => _EditMomentScreenState();
}

class _EditMomentScreenState extends State<EditMomentScreen> {
  final _repo = MomentsRepository.instance;
  late final _name = TextEditingController(text: widget.moment.name);
  late DateTime _date = fromDateKey(widget.moment.dateKey);
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _changed =>
      _name.text.trim() != widget.moment.name ||
      toDateKey(_date) != widget.moment.dateKey;

  bool get _canSave => !_saving && _name.text.trim().isNotEmpty && _changed;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1970),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _repo.updateMoment(
        widget.moment.id,
        name: _name.text.trim(),
        date: _date,
      );
      if (mounted) Navigator.of(context).pop();
    } on MomentConflict catch (c) {
      if (!mounted) return;
      setState(() => _saving = false);
      await _offerMerge(c.existing);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal menyimpan. Coba lagi.')),
      );
    }
  }

  Future<void> _offerMerge(Moment other) async {
    final label = momentLabel(other.name, other.dateKey);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Momen sudah ada'),
        content: Text(
          '"$label" sudah ada. Gabungkan semua media ke momen tersebut?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Gabungkan'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _repo.mergeMoments(fromId: widget.moment.id, intoId: other.id);
    if (!mounted) return;
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => MomentDetailScreen(momentId: other.id),
      ),
    );
    showAppMessage('Digabungkan ke "$label"');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit momen')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Nama momen'),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Tanggal momen',
                        suffixIcon: Icon(
                          Icons.calendar_today_outlined,
                          size: 20,
                        ),
                      ),
                      child: Text(formatMomentDate(toDateKey(_date))),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                onPressed: _canSave ? _save : null,
                child: Text(_saving ? 'Menyimpan…' : 'Simpan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
