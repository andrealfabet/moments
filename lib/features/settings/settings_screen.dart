import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../core/text.dart';
import '../../data/backup/backup_service.dart';
import '../about/credits_screen.dart';
import '../backup/backup_screens.dart';
import '../backup/backup_widgets.dart';

/// Settings (spec 020): backup & restore, backup reminder, about.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _service = BackupService.instance;
  (DateTime, int)? _last;
  bool _reminder = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final last = await _service.lastBackup();
    final reminder = await _service.reminderEnabled();
    if (!mounted) return;
    setState(() {
      _last = last;
      _reminder = reminder;
    });
  }

  Future<void> _setReminder(bool on) async {
    setState(() => _reminder = on);
    await _service.setReminderEnabled(on);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final last = _last;

    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.8,
          color: muted,
        ),
      ),
    );

    Widget card(List<Widget> children) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Material(
        color: scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: scheme.outline),
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const ScreenHeading(title: 'Settings'),
          label('BACKUP'),
          card([
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Last backup',
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    last == null
                        ? 'Never'
                        : '${DateFormat('d MMM yyyy, HH:mm', 'en').format(last.$1)}'
                              ' · ${formatBytes(last.$2)}',
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => openBackup(context).then((_) => _load()),
                    icon: const Icon(Icons.upload, size: 20),
                    label: const Text('Back up now'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => openRestore(context),
                    style: outlinedWide(context),
                    icon: const Icon(Icons.download, size: 20),
                    label: const Text('Restore from backup'),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'One small encrypted file with all moments, tags, diary '
                    'pages and voice notes, plus a link to each photo and '
                    "video. The photos and videos stay in your phone's "
                    "gallery — keep them safe with your gallery's cloud "
                    'backup. Save the file outside moments, e.g. in Download '
                    'or a cloud drive app.',
                    style: TextStyle(fontSize: 13, height: 1.5, color: muted),
                  ),
                ],
              ),
            ),
          ]),
          label('REMINDER'),
          card([
            SwitchListTile(
              value: _reminder,
              onChanged: _setReminder,
              title: const Text('Remind me to back up'),
              subtitle: Text(
                'When the last backup is older than '
                '${BackupService.remindAfter.inDays} days',
              ),
            ),
          ]),
          label('ABOUT'),
          card([
            ListTile(
              title: const Text('Credits'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const CreditsScreen()),
              ),
            ),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: scheme.outline,
            ),
            ListTile(
              title: const Text('Version'),
              trailing: Text(appVersion, style: TextStyle(color: muted)),
            ),
          ]),
        ],
      ),
    );
  }
}
