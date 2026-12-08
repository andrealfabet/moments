import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// v1: moments, media, tags, media_tags
/// v2: stickers (custom cutout stickers, FR-11.4)
const _schemaVersion = 2;

Future<void> _createV2(DatabaseExecutor db) => db.execute('''
  CREATE TABLE stickers (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    path TEXT NOT NULL,
    created_at INTEGER NOT NULL
  )''');

Future<Database> openMomentsDatabase(String directory) {
  return openDatabase(
    p.join(directory, 'moments.db'),
    version: _schemaVersion,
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
    },
    onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 2) await _createV2(db);
    },
  );
}
