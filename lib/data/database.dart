import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'notes_text.dart';

/// v1: moments, media, tags, media_tags
/// v2: stickers (custom cutout stickers, FR-11.4)
/// v3: voice_notes (FR-11.5)
/// v4: settings (small key-value preferences, e.g. home layout)
/// v5: moments.notes_text (plain text of the diary page, for search FR-06)
/// v6: moments.note_color + PIN lock columns (specs 014, 015)
const momentsSchemaVersion = 6;

Future<void> _createV6(DatabaseExecutor db) async {
  for (final column in [
    'note_color TEXT',
    'pin_hash TEXT',
    'pin_salt TEXT',
    'lock_fails INTEGER NOT NULL DEFAULT 0',
    'lock_first_fail_at INTEGER',
    'lock_level INTEGER NOT NULL DEFAULT 0',
    'lock_until INTEGER',
  ]) {
    await db.execute('ALTER TABLE moments ADD COLUMN $column');
  }
}

Future<void> _createV5(DatabaseExecutor db, {bool backfill = false}) async {
  await db.execute('ALTER TABLE moments ADD COLUMN notes_text TEXT');
  if (!backfill) return;
  final rows = await db.query(
    'moments',
    columns: ['id', 'notes'],
    where: 'notes IS NOT NULL',
  );
  for (final r in rows) {
    await db.update(
      'moments',
      {'notes_text': notesPlainText(r['notes'] as String?)},
      where: 'id = ?',
      whereArgs: [r['id']],
    );
  }
}

Future<void> _createV4(DatabaseExecutor db) => db.execute('''
  CREATE TABLE settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
  )''');

Future<void> _createV3(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE voice_notes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      moment_id INTEGER NOT NULL REFERENCES moments(id) ON DELETE CASCADE,
      path TEXT NOT NULL,
      duration_ms INTEGER NOT NULL,
      waveform TEXT NOT NULL,
      created_at INTEGER NOT NULL
    )''');
  await db.execute('CREATE INDEX idx_voice_moment ON voice_notes(moment_id)');
}

Future<void> _createV2(DatabaseExecutor db) => db.execute('''
  CREATE TABLE stickers (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    path TEXT NOT NULL,
    created_at INTEGER NOT NULL
  )''');

Future<Database> openMomentsDatabase(String directory) {
  return openDatabase(
    p.join(directory, 'moments.db'),
    version: momentsSchemaVersion,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, version) async {
      final batch = db.batch();
      batch.execute('''
        CREATE TABLE moments (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          name_key TEXT NOT NULL,
          moment_date TEXT NOT NULL,
          notes TEXT,
          cover_media_id INTEGER,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          UNIQUE (name_key, moment_date)
        )''');
      batch.execute('''
        CREATE TABLE media (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          moment_id INTEGER REFERENCES moments(id) ON DELETE CASCADE,
          type TEXT NOT NULL,
          path TEXT NOT NULL,
          original_name TEXT,
          captured_at INTEGER NOT NULL,
          created_at INTEGER NOT NULL,
          is_draft INTEGER NOT NULL DEFAULT 0,
          sort_order INTEGER NOT NULL DEFAULT 0
        )''');
      batch.execute('CREATE INDEX idx_media_moment ON media(moment_id)');
      batch.execute('CREATE INDEX idx_media_draft ON media(is_draft)');
      batch.execute('''
        CREATE TABLE tags (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL UNIQUE
        )''');
      batch.execute('''
        CREATE TABLE media_tags (
          media_id INTEGER NOT NULL REFERENCES media(id) ON DELETE CASCADE,
          tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
          PRIMARY KEY (media_id, tag_id)
        )''');
      batch.execute('CREATE INDEX idx_media_tags_tag ON media_tags(tag_id)');
      await batch.commit(noResult: true);
      await _createV2(db);
      await _createV3(db);
      await _createV4(db);
      await _createV5(db);
      await _createV6(db);
    },
    onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 2) await _createV2(db);
      if (oldVersion < 3) await _createV3(db);
      if (oldVersion < 4) await _createV4(db);
      if (oldVersion < 5) await _createV5(db, backfill: true);
      if (oldVersion < 6) await _createV6(db);
    },
  );
}
