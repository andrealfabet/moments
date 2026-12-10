import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/text.dart';
import '../../data/backup/backup_format.dart';
import '../../data/backup/backup_io.dart';
import '../../data/backup/backup_service.dart';
import '../../data/database.dart';
import '../../data/gallery/gallery_channel.dart';
import '../../data/gallery/media_source.dart';
import '../../data/repository.dart';
import 'backup_widgets.dart';

/// Offline backup & restore screens (spec 020, feedback F-27).

final _when = DateFormat('d MMM yyyy, HH:mm', 'en');

/// "Back up": password, then the user picks where the file goes.
Future<void> openBackup(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const BackupScreen()));

/// Lets the user pick a backup file, then opens "Restore".
Future<void> openRestore(BuildContext context) async {
  final PickedDocument? doc;
  try {
    doc = await BackupDocuments.pick();
  } on PlatformException {
    showAppMessage('No file picker found on this phone.');
    return;
  }
  if (doc == null || !context.mounted) return;
  final reader = await _openBackup(doc);
  if (reader == null || !context.mounted) {
    await reader?.close();
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RestoreScreen(document: doc!, reader: reader),
    ),
  );
}

/// Reads the plain header; shows a message and returns null when the file
/// is not a usable backup.
Future<BackupReader?> _openBackup(PickedDocument doc) async {
  ByteSource? source;
  try {
    source = await BackupDocuments.openRead(doc.uri);
    return await BackupReader.open(source);
  } on BackupFormatException catch (e) {
    await source?.close();
    showAppMessage(e.message);
  } on PlatformException {
    await source?.close();
    showAppMessage('The file could not be opened.');
  }
  return null;
}

// ------------------------------------------------------------------ backup

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _service = BackupService.instance;
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  late final Future<BackupPlan> _plan = _service.plan();
  String? _passwordError;
  String? _repeatError;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _chooseWhere() async {
    final password = _password.text;
    setState(() {
      _passwordError = password.length < BackupService.minPasswordLength
          ? 'At least ${BackupService.minPasswordLength} characters.'
          : null;
      _repeatError = _passwordError == null && _repeat.text != password
          ? 'The passwords are not the same.'
          : null;
    });
    if (_passwordError != null || _repeatError != null) return;
    final plan = await _plan;
    final String? uri;
    try {
      uri = await BackupDocuments.create(
        BackupService.suggestedFileName(DateTime.now()),
      );
    } on PlatformException {
      showAppMessage('No file picker found on this phone.');
      return;
    }
    if (uri == null || !mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => BackupProgressScreen(
          title: 'Backing up…',
          subtitle: 'Keep moments open until it is done.',
          run: (onProgress, isCancelled) async {
            ByteSink? sink;
            try {
              sink = await BackupDocuments.openWrite(uri!);
              await _service.writeBackup(
                plan: plan,
                sink: sink,
                password: password,
                onProgress: onProgress,
                isCancelled: isCancelled,
              );
              return 'Backup saved · ${formatBytes(plan.bytes)}';
            } catch (_) {
              try {
                await sink?.close();
              } catch (_) {
                // Already closed.
              }
              await BackupDocuments.delete(uri!);
              rethrow;
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Cancel',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FutureBuilder<BackupPlan>(
              future: _plan,
              builder: (context, snap) {
                final plan = snap.data;
                return ScreenHeading(
                  title: 'Back up',
                  subtitle: plan == null
                      ? ' '
                      : '${momentCount(plan.moments)} · '
                            '${formatCount(plan.items)} ${plan.items == 1 ? 'item' : 'items'} · '
                            'about ${formatBytes(plan.bytes)}',
                );
              },
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  PasswordField(
                    controller: _password,
                    label: 'Backup password',
                    errorText: _passwordError,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  PasswordField(
                    controller: _repeat,
                    label: 'Repeat password',
                    errorText: _repeatError,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _chooseWhere(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'At least ${BackupService.minPasswordLength} characters.',
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                  const SizedBox(height: 16),
                  const InfoNote(
                    icon: Icons.lock_outline,
                    text:
                        'There is no way to recover a forgotten password. '
                        'Without it, this backup cannot be restored — not '
                        'even by moments.',
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                children: [
                  FilledButton(
                    onPressed: _chooseWhere,
                    child: const Text('Choose where to save'),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Android asks where to put the file, e.g. Download.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- progress

typedef BackupTask = Future<String> Function(
  void Function(BackupProgress) onProgress,
  bool Function() isCancelled,
);

/// Shared by backup and restore: progress bar, counts, Cancel.
/// Pops itself when [run] ends and shows its message (or the error).
class BackupProgressScreen extends StatefulWidget {
  const BackupProgressScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.run,
    this.popToFirst = false,
    this.finished,
  });

  final String title;
  final String subtitle;
  final BackupTask run;

  /// After a failed or cancelled restore: back to Home.
  final bool popToFirst;

  /// When set, a successful [run] replaces this screen with the returned
  /// screen instead of popping and showing the message.
  final Widget Function()? finished;

  @override
  State<BackupProgressScreen> createState() => _BackupProgressScreenState();
}

class _BackupProgressScreenState extends State<BackupProgressScreen> {
  BackupProgress? _progress;
  bool _cancelled = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    String message;
    Widget? next;
    try {
      message = await widget.run((p) {
        if (mounted) setState(() => _progress = p);
      }, () => _cancelled);
      next = widget.finished?.call();
    } on BackupCancelled {
      message = 'Cancelled — nothing was changed.';
    } on BackupFormatException catch (e) {
      message = e.message;
    } catch (_) {
      message = 'Something went wrong. Nothing was changed.';
    }
    _done = true;
    if (!mounted) return;
    final nav = Navigator.of(context);
    if (next != null) {
      final screen = next;
      await nav.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => screen),
      );
      return;
    }
    if (widget.popToFirst) {
      nav.popUntil((r) => r.isFirst);
    } else {
      nav.pop();
    }
    showAppMessage(message);
  }

  Future<void> _askCancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stop?'),
        content: const Text('Nothing is saved or changed if you stop now.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continue'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Stop'),
          ),
        ],
      ),
    );
    if (ok == true) setState(() => _cancelled = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final p = _progress;
    final finishing = p != null && p.fraction >= 1;
    return PopScope(
      canPop: _done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !finishing && !_cancelled) _askCancel();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 40),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: softFill(context),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.inventory_2_outlined),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        finishing ? 'Finishing…' : widget.title,
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.subtitle,
                        style: TextStyle(fontSize: 15, color: muted),
                      ),
                      const SizedBox(height: 24),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          minHeight: 8,
                          value: p == null || finishing ? null : p.fraction,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (p != null)
                        DefaultTextStyle.merge(
                          style: const TextStyle(
                            fontSize: 14,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${formatCount(p.items)} of '
                                  '${formatCount(p.totalItems)} items',
                                ),
                              ),
                              Text(
                                '${formatBytes(p.bytes)} of '
                                '${formatBytes(p.totalBytes)}',
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: OutlinedButton(
                  onPressed: finishing || _cancelled ? null : _askCancel,
                  style: outlinedWide(context),
                  child: Text(_cancelled ? 'Stopping…' : 'Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- restore

class RestoreScreen extends StatefulWidget {
  const RestoreScreen({
    super.key,
    required this.document,
    required this.reader,
  });

  final PickedDocument document;
  final BackupReader reader;

  @override
  State<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends State<RestoreScreen> {
  final _password = TextEditingController();
  late PickedDocument _doc = widget.document;
  late BackupReader _reader = widget.reader;
  bool _handedOver = false;
  bool _busy = false;
  String? _error;
  int? _free;

  @override
  void initState() {
    super.initState();
    BackupDocuments.freeBytes().then((v) {
      if (mounted) setState(() => _free = v);
    });
  }

  @override
  void dispose() {
    _password.dispose();
    if (!_handedOver) _reader.close();
    super.dispose();
  }

  BackupHeader get _header => _reader.header;

  bool get _tooNew => _header.schemaVersion > momentsSchemaVersion;

  bool get _enoughSpace =>
      _free == null || _free! >= BackupService.restoreNeedsBytes(_header);

  Future<void> _chooseAnother() async {
    final PickedDocument? doc;
    try {
      doc = await BackupDocuments.pick();
    } on PlatformException {
      return;
    }
    if (doc == null) return;
    final reader = await _openBackup(doc);
    if (reader == null) return;
    if (!mounted) {
      await reader.close();
      return;
    }
    await _reader.close();
    setState(() {
      _doc = doc!;
      _reader = reader;
      _error = null;
      _password.clear();
    });
  }

  Future<void> _restore() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _reader.unlock(_password.text);
    } on WrongPasswordException {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Wrong password.';
        });
      }
      return;
    } on BackupFormatException catch (e) {
      if (mounted) setState(() => _busy = false);
      showAppMessage(e.message);
      return;
    }
    final (moments, items) = await MomentsRepository.instance.dataCounts();
    if (!mounted) return;
    var replace = false;
    if (moments + items > 0) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (_) => _MergeOrReplaceDialog(moments: moments, items: items),
      );
      if (choice == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      replace = choice;
    }
    if (!mounted) return;
    await _askGalleryAccess();
    if (!mounted) return;
    _handedOver = true;
    final reader = _reader;
    ImportResult? result;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => BackupProgressScreen(
          title: 'Restoring…',
          subtitle: 'Keep moments open until it is done.',
          popToFirst: true,
          finished: () => RestoreFinishedScreen(result: result!),
          run: (onProgress, isCancelled) async {
            try {
              final r = result = await BackupService.instance.restore(
                reader: reader,
                replace: replace,
                onProgress: onProgress,
                isCancelled: isCancelled,
              );
              return 'Restored ${momentCount(r.moments)} and '
                  '${itemCount(r.items)}';
            } finally {
              await reader.close();
            }
          },
        ),
      ),
    );
  }

  /// Photos and videos are links into the phone's gallery (spec 022): ask
  /// for access before restoring so they can be found. Whatever the answer,
  /// the restore goes on (without access they show as missing).
  Future<void> _askGalleryAccess() async {
    try {
      if (await galleryChannel.permissionState() == GalleryAccess.none) {
        await galleryChannel.requestPermission();
      }
    } on Exception {
      // No gallery channel or dialog: restore anyway.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final h = _header;
    final needs = BackupService.restoreNeedsBytes(h);
    final canRestore = !_busy && !_tooNew && _enoughSpace;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ScreenHeading(
              title: 'Restore',
              subtitle:
                  'Moments, tags, diary pages, stickers, voice notes, PINs '
                  'and the links to your photos and videos come back.',
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainer,
                      border: Border.all(color: scheme.outline),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: softFill(context),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.insert_drive_file_outlined),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _doc.name ?? 'Backup file',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Made ${_when.format(h.createdAt)}\n'
                                  '${momentCount(h.moments)} · '
                                  '${formatCount(h.items)} ${h.items == 1 ? 'item' : 'items'} · '
                                  '${formatBytes(h.payloadBytes)}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.5,
                                    color: muted,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _busy ? null : _chooseAnother,
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    foregroundColor: scheme.onSurface,
                                  ),
                                  child: const Text('Choose another file'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_tooNew)
                    const InfoNote(
                      icon: Icons.system_update_outlined,
                      text:
                          'This backup was made by a newer version of '
                          'moments. Update the app first.',
                    )
                  else ...[
                    PasswordField(
                      controller: _password,
                      label: 'Backup password',
                      errorText: _error,
                      autofocus: true,
                      onSubmitted: (_) {
                        if (canRestore) _restore();
                      },
                    ),
                    const SizedBox(height: 8),
                    if (_free != null)
                      Row(
                        children: [
                          Icon(
                            _enoughSpace ? Icons.check : Icons.error_outline,
                            size: 18,
                            color: _enoughSpace
                                ? scheme.onSurface
                                : scheme.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _enoughSpace
                                  ? 'Needs ${formatBytes(needs)} · '
                                        '${formatBytes(_free!)} free on this phone'
                                  : 'Not enough space: needs '
                                        '${formatBytes(needs)}, '
                                        '${formatBytes(_free!)} free.',
                              style: TextStyle(
                                fontSize: 13,
                                color: _enoughSpace ? muted : scheme.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: FilledButton(
                onPressed: canRestore ? _restore : null,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : const Text('Restore'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------- restore finished

/// Shown after a successful restore (spec 022): counts and how many of the
/// linked photos and videos were found in this phone's gallery. **Done**
/// goes back to where the restore started (Home or Settings).
class RestoreFinishedScreen extends StatelessWidget {
  const RestoreFinishedScreen({super.key, required this.result});

  final ImportResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final r = result;
    final total = r.galleryItems;
    final found = r.galleryFound.clamp(0, total);
    final missing = total - found;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: softFill(context),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.check,
                            size: 30,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Semantics(
                        header: true,
                        child: Text(
                          'Restore finished',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontSize: 26,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${momentCount(r.moments)} · ${tagCount(r.tags)} · '
                        '${diaryPageCount(r.pages)}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, color: muted),
                      ),
                      if (total > 0) ...[
                        const SizedBox(height: 28),
                        _GalleryFoundCard(
                          found: found,
                          total: total,
                          missing: missing,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GalleryFoundCard extends StatelessWidget {
  const _GalleryFoundCard({
    required this.found,
    required this.total,
    required this.missing,
  });

  final int found;
  final int total;
  final int missing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MergeSemantics(
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Found in your gallery',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    '${formatCount(found)} of ${formatCount(total)}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 8,
                value: found / total,
              ),
            ),
            if (missing > 0) ...[
              const SizedBox(height: 14),
              Text(
                missing == 1
                    ? '1 photo or video is not on this phone. It shows as '
                          'missing in its moments — restore it to your '
                          'gallery from your cloud backup and moments finds '
                          'it on the next start.'
                    : '${formatCount(missing)} photos and videos are not on '
                          'this phone. They show as missing in their moments '
                          '— restore them to your gallery from your cloud '
                          'backup and moments finds them on the next start.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Returns `false` = merge, `true` = replace, `null` = cancel.
class _MergeOrReplaceDialog extends StatefulWidget {
  const _MergeOrReplaceDialog({required this.moments, required this.items});

  final int moments;
  final int items;

  @override
  State<_MergeOrReplaceDialog> createState() => _MergeOrReplaceDialogState();
}

class _MergeOrReplaceDialogState extends State<_MergeOrReplaceDialog> {
  bool _replace = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget option(bool replace, String title, String text) {
      final selected = _replace == replace;
      return Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _replace = replace),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? scheme.onSurface : scheme.outline,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 22,
                  color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: replace ? scheme.error : scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        text,
                        style: const TextStyle(fontSize: 13, height: 1.45),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return AlertDialog(
      title: const Text('This phone already has moments'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${momentCount(widget.moments)} and ${itemCount(widget.items)} '
              'are on this phone now. How should the backup be restored?',
            ),
            const SizedBox(height: 16),
            option(
              false,
              'Merge',
              'Keep both. Moments with the same name and date are joined; '
                  'identical photos are kept once.',
            ),
            const SizedBox(height: 12),
            option(
              true,
              'Replace',
              'Delete everything on this phone first, then restore the '
                  'backup.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _replace),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          child: const Text('Restore'),
        ),
      ],
    );
  }
}
