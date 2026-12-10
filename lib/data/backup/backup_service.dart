import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/app_info.dart';
import '../database.dart';
import '../gallery/gallery_sync.dart';
import '../repository.dart';
import 'backup_format.dart';
import 'backup_io.dart';

/// Progress of a backup or restore, for the progress screen.
class BackupProgress {
  const BackupProgress({
    required this.items,
    required this.totalItems,
    required this.bytes,
    required this.totalBytes,
  });

  final int items;
  final int totalItems;
  final int bytes;
  final int totalBytes;

  double get fraction => totalBytes <= 0 ? 0 : (bytes / totalBytes).clamp(0, 1);
}

class BackupCancelled implements Exception {
  const BackupCancelled();
}

/// What a backup will contain (shown before it starts).
class BackupPlan {
  const BackupPlan({
    required this.moments,
    required this.items,
    required this.files,
    required this.bytes,
  });

  final int moments;
  final int items;
  final List<BackupFileRef> files;

  /// Files + database, before encryption.
  final int bytes;
}

/// The Home reminder (spec 020): shown when the last backup is older than
/// [BackupService.remindAfter], or there never was one and the first moment
/// is that old.
class BackupReminder {
  const BackupReminder({required this.days, required this.never});

  final int days;
  final bool never;

  String get text => never ? 'No backup yet' : 'No backup in $days days';
}

/// Offline backup & restore (spec 020, feedback F-27).
class BackupService {
  BackupService._();

  static final BackupService instance = BackupService._();

  static const lastBackupAtKey = 'backup.last_at';
  static const lastBackupBytesKey = 'backup.last_bytes';
  static const reminderKey = 'backup.reminder';
  static const snoozeUntilKey = 'backup.snooze_until';
  static const remindAfter = Duration(days: 14);
  static const snoozeFor = Duration(days: 7);
  static const minPasswordLength = 8;

  /// Room kept free on the phone on top of the restored data.
  static const restoreSpareBytes = 100 << 20;

  final _repo = MomentsRepository.instance;

  static String suggestedFileName(DateTime now) =>
      'moments-backup-${DateFormat('yyyy-MM-dd').format(now)}.$backupFileExtension';

  Future<BackupPlan> plan() async {
    final files = await _repo.backupFiles();
    final (moments, items) = await _repo.dataCounts();
    final dbFile = File(p.join(await _repo.dataDirectory(), 'moments.db'));
    final dbBytes = await dbFile.exists() ? await dbFile.length() : 0;
    return BackupPlan(
      moments: moments,
      items: items,
      files: files,
      bytes: files.fold<int>(dbBytes, (sum, f) => sum + f.size),
    );
  }

  // ---------------------------------------------------------------- backup

  /// Writes an encrypted backup of everything into [sink].
  Future<void> writeBackup({
    required BackupPlan plan,
    required ByteSink sink,
    required String password,
    required void Function(BackupProgress) onProgress,
    required bool Function() isCancelled,
  }) async {
    final temp = await getTemporaryDirectory();
    final snapshot = File(
      p.join(temp.path, 'backup_${DateTime.now().millisecondsSinceEpoch}.db'),
    );
    try {
      await _repo.snapshotDatabase(snapshot.path);
      final dbBytes = await snapshot.length();
      final total = plan.files.fold<int>(dbBytes, (sum, f) => sum + f.size);
      final header = BackupHeader.create(
        createdAt: DateTime.now(),
        appVersion: appVersion,
        schemaVersion: momentsSchemaVersion,
        moments: plan.moments,
        items: plan.items,
        payloadBytes: total,
      );
      final writer = await BackupWriter.start(sink, header, password);

      var bytes = 0;
      var items = 0;
      var reported = 0;
      void report({bool force = false}) {
        if (!force && bytes - reported < (1 << 20)) return;
        reported = bytes;
        onProgress(
          BackupProgress(
            items: items,
            totalItems: plan.files.length,
            bytes: bytes,
            totalBytes: total,
          ),
        );
      }

      Stream<List<int>> counted(File file) => file.openRead().map((part) {
        if (isCancelled()) throw const BackupCancelled();
        bytes += part.length;
        report();
        return part;
      });

      await writer.addEntry('moments.db', dbBytes, counted(snapshot));
      for (final f in plan.files) {
        if (isCancelled()) throw const BackupCancelled();
        await writer.addEntry(
          '${f.kind}/${f.id}',
          f.size,
          counted(File(f.path)),
        );
        items++;
        report(force: true);
      }
      await writer.finish();
      await _repo.setSetting(
        lastBackupAtKey,
        '${DateTime.now().millisecondsSinceEpoch}',
      );
      await _repo.setSetting(lastBackupBytesKey, '$total');
      await _repo.setSetting(snoozeUntilKey, '0');
    } finally {
      try {
        await snapshot.delete();
      } on FileSystemException {
        // Never written.
      }
    }
  }

  // --------------------------------------------------------------- restore

  /// Space needed on the phone to restore [header].
  static int restoreNeedsBytes(BackupHeader header) =>
      header.payloadBytes + restoreSpareBytes;

  /// Restores an unlocked backup. All of it is decrypted and checked into a
  /// staging folder first; only then is anything on the phone changed.
  Future<ImportResult> restore({
    required BackupReader reader,
    required bool replace,
    required void Function(BackupProgress) onProgress,
    required bool Function() isCancelled,
  }) async {
    final header = reader.header;
    if (header.schemaVersion > momentsSchemaVersion) {
      throw const BackupFormatException(
        'This backup was made by a newer version of moments. Update the app first.',
      );
    }
    final staging = Directory(
      p.join(await _repo.dataDirectory(), 'restore_tmp'),
    );
    if (await staging.exists()) await staging.delete(recursive: true);
    await staging.create(recursive: true);
    try {
      var bytes = 0;
      var items = 0;
      var reported = 0;
      void report({bool force = false}) {
        if (!force && bytes - reported < (1 << 20)) return;
        reported = bytes;
        onProgress(
          BackupProgress(
            items: items,
            totalItems: header.items,
            bytes: bytes,
            totalBytes: header.payloadBytes,
          ),
        );
      }

      await reader.readEntries((name, size) async {
        if (isCancelled()) throw const BackupCancelled();
        final path = safeEntryPath(name);
        if (path == null) return null; // Unknown part: skipped.
        final file = File(p.join(staging.path, path));
        await file.parent.create(recursive: true);
        if (name.startsWith('media/')) items++;
        return _CountingSink(FileByteSink(file), (n) {
          if (isCancelled()) throw const BackupCancelled();
          bytes += n;
          report();
        });
      });
      report(force: true);

      final dbFile = File(p.join(staging.path, 'moments.db'));
      if (!await dbFile.exists()) {
        throw const BackupFormatException('The backup file is damaged.');
      }
      // Restored photos are linked to this phone's gallery: index it first
      // (does nothing without gallery access; then they show as missing and
      // are linked by the first sync after access is granted).
      await GallerySync.instance.sync();
      final source = await openDatabase(
        dbFile.path,
        readOnly: true,
        singleInstance: false,
      );
      try {
        return await _repo.importBackup(
          source: source,
          stagingDir: staging.path,
          replace: replace,
        );
      } finally {
        await source.close();
      }
    } finally {
      try {
        await staging.delete(recursive: true);
      } on FileSystemException {
        // Removed on the next restore.
      }
    }
  }

  /// Entry names a backup may contain; anything else is ignored, so a
  /// crafted file cannot write outside the staging folder.
  static String? safeEntryPath(String name) {
    if (name == 'moments.db') return name;
    final match = RegExp(r'^(media|stickers|voice)/(\d{1,18})$')
        .firstMatch(name);
    return match == null ? null : '${match[1]}/${match[2]}';
  }

  // -------------------------------------------------------------- reminder

  Future<BackupReminder?> reminder({DateTime? now}) async {
    if (await _repo.setting(reminderKey) == 'off') return null;
    final at = now ?? DateTime.now();
    final snooze = int.tryParse(await _repo.setting(snoozeUntilKey) ?? '');
    if (snooze != null && at.millisecondsSinceEpoch < snooze) return null;
    final lastMs = int.tryParse(await _repo.setting(lastBackupAtKey) ?? '');
    final since = lastMs != null
        ? DateTime.fromMillisecondsSinceEpoch(lastMs)
        : await _repo.firstMomentCreatedAt();
    return reminderFor(since: since, never: lastMs == null, now: at);
  }

  /// Pure rule behind [reminder] (tested).
  static BackupReminder? reminderFor({
    required DateTime? since,
    required bool never,
    required DateTime now,
  }) {
    if (since == null) return null;
    final age = now.difference(since);
    if (age < remindAfter) return null;
    return BackupReminder(days: age.inDays, never: never);
  }

  Future<void> snoozeReminder() => _repo.setSetting(
    snoozeUntilKey,
    '${DateTime.now().add(snoozeFor).millisecondsSinceEpoch}',
  );

  Future<bool> reminderEnabled() async =>
      await _repo.setting(reminderKey) != 'off';

  Future<void> setReminderEnabled(bool on) =>
      _repo.setSetting(reminderKey, on ? 'on' : 'off');

  Future<(DateTime, int)?> lastBackup() async {
    final at = int.tryParse(await _repo.setting(lastBackupAtKey) ?? '');
    if (at == null) return null;
    final bytes =
        int.tryParse(await _repo.setting(lastBackupBytesKey) ?? '') ?? 0;
    return (DateTime.fromMillisecondsSinceEpoch(at), bytes);
  }
}

class _CountingSink implements ByteSink {
  _CountingSink(this._inner, this._onBytes);

  final ByteSink _inner;
  final void Function(int) _onBytes;

  @override
  Future<void> add(Uint8List bytes) async {
    _onBytes(bytes.length);
    await _inner.add(bytes);
  }

  @override
  Future<void> close() => _inner.close();
}
