import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'notes_text.dart';

/// v1: moments, media, tags, media_tags
/// v2: stickers (custom cutout stickers, FR-11.4)
/// v3: voice_notes (FR-11.5)
/// v4: settings (small key-value preferences, e.g. home layout)
/// v5: moments.notes_text (plain text of the diary page, for search FR-06)
/// v6: moments.note_color + PIN lock columns (specs 014, 015)
/// v7: moments.is_unsorted (spec 021; always 0 since v8)
/// v8: assets + asset_tags; media = moment items pointing at an asset
///     (spec 022). Tags belong to the asset; Unsorted is dissolved.
const momentsSchemaVersion = 8;

/// SQL that adds the asset columns to a `media` row (alias `m`) for
/// [MediaItem.fromRow]: join with `assets a ON a.id = m.asset_id`.
const mediaItemColumns =
    'm.id, m.moment_id, m.asset_id, m.is_draft, m.sort_order, '
    'a.type, a.path, a.display_name AS original_name, '
    'a.taken_at AS captured_at, a.store_id, a.missing_since';

const _assetsTable = '''
  CREATE TABLE assets (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    source TEXT NOT NULL,
    store_id INTEGER UNIQUE,
    type TEXT NOT NULL,
    mime TEXT,
    display_name TEXT,
    album TEXT,
    relative_path TEXT,
    taken_at INTEGER NOT NULL,
    date_modified INTEGER,
    size INTEGER,
    path TEXT,
    fingerprint TEXT,
    missing_since INTEGER,
    created_at INTEGER NOT NULL
  )''';

const _assetTagsTable = '''
  CREATE TABLE asset_tags (
    asset_id INTEGER NOT NULL REFERENCES assets(id) ON DELETE CASCADE,
    tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
    PRIMARY KEY (asset_id, tag_id)
  )''';

String _mediaTable(String name) =>
    '''
  CREATE TABLE $name (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    moment_id INTEGER REFERENCES moments(id) ON DELETE CASCADE,
    asset_id INTEGER NOT NULL REFERENCES assets(id) ON DELETE CASCADE,
    is_draft INTEGER NOT NULL DEFAULT 0,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    UNIQUE (moment_id, asset_id)
  )''';

Future<void> _createIndexesV8(DatabaseExecutor db) async {
  for (final sql in const [
    'CREATE INDEX idx_assets_taken ON assets(taken_at)',
    'CREATE INDEX idx_assets_album ON assets(album)',
    'CREATE INDEX idx_assets_missing ON assets(missing_since)',
    'CREATE INDEX idx_asset_tags_tag ON asset_tags(tag_id)',
    'CREATE INDEX idx_media_moment ON media(moment_id)',
    'CREATE INDEX idx_media_draft ON media(is_draft)',
    'CREATE INDEX idx_media_asset ON media(asset_id)',
  ]) {
    await db.execute(sql);
  }
}

/// v7 → v8 (spec 022). Every old media row becomes one app-owned asset with
/// the same id, so diary pages and covers keep pointing at the same item;
/// its tags move to the asset and `media` is rebuilt as moment items. The
/// Unsorted moment is dissolved: its item links go, the assets and their
/// tags stay. Files are not touched here: the move into the phone's gallery
/// is a separate, resumable job (spec 022, phase 3).
Future<void> migrateToV8(DatabaseExecutor db) async {
  await db.execute(_assetsTable);
  await db.execute('''
    INSERT INTO assets (id, source, type, display_name, taken_at, path,
      created_at)
    SELECT id, 'app', type, original_name, captured_at, path, created_at
    FROM media''');
  await db.execute(_assetTagsTable);
  await db.execute(
    'INSERT OR IGNORE INTO asset_tags (asset_id, tag_id) '
    'SELECT media_id, tag_id FROM media_tags',
  );
  await db.execute(_mediaTable('media_v8'));
  await db.execute('''
    INSERT INTO media_v8 (id, moment_id, asset_id, is_draft, sort_order,
      created_at)
    SELECT m.id, m.moment_id, m.id, m.is_draft, m.sort_order, m.created_at
    FROM media m
    WHERE m.is_draft = 1 OR (m.moment_id IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM moments mo
      WHERE mo.id = m.moment_id AND mo.is_unsorted = 1))''');
  await db.execute('DROP TABLE media_tags');
  await db.execute('DROP TABLE media');
  await db.execute('ALTER TABLE media_v8 RENAME TO media');
  await _createIndexesV8(db);
  await db.execute('DELETE FROM moments WHERE is_unsorted = 1');
  await db.execute('''
    UPDATE moments SET cover_media_id = NULL
    WHERE cover_media_id IS NOT NULL
      AND cover_media_id NOT IN (SELECT id FROM media)''');
}

Future<void> _createV7(DatabaseExecutor db) => db.execute(
  'ALTER TABLE moments ADD COLUMN is_unsorted INTEGER NOT NULL DEFAULT 0',
);

/// Moves items kept from moments deleted before v7 (spec 014 "No moment":
/// `moment_id` NULL, not a draft) into an Unsorted moment, so that the v8
/// upgrade dissolves them like every other Unsorted item.
Future<void> _adoptKeptItemsV7(DatabaseExecutor db) async {
  final orphans = await db.query(
    'media',
    columns: ['id'],
    where: 'moment_id IS NULL AND is_draft = 0',
  );
  if (orphans.isEmpty) return;
  final now = DateTime.now().millisecondsSinceEpoch;
  final id = await db.insert('moments', {
    'name': 'Unsorted',
    'name_key': '',
    'moment_date': '0001-01-01',
    'is_unsorted': 1,
    'created_at': now,
    'updated_at': now,
  });
  await db.rawUpdate(
    'UPDATE media SET moment_id = ? WHERE moment_id IS NULL AND is_draft = 0',
    [id],
  );
}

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

/// Creates a fresh v8 database (also used by tests).
Future<void> createMomentsSchema(DatabaseExecutor db) async {
  await db.execute('''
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
  await db.execute('''
    CREATE TABLE tags (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE
    )''');
  await db.execute(_assetsTable);
  await db.execute(_assetTagsTable);
  await db.execute(_mediaTable('media'));
  await _createIndexesV8(db);
  await _createV2(db);
  await _createV3(db);
  await _createV4(db);
  await _createV5(db);
  await _createV6(db);
  await _createV7(db);
}

/// Upgrades an existing database from [oldVersion] to [momentsSchemaVersion].
Future<void> upgradeMomentsSchema(DatabaseExecutor db, int oldVersion) async {
  if (oldVersion < 2) await _createV2(db);
  if (oldVersion < 3) await _createV3(db);
  if (oldVersion < 4) await _createV4(db);
  if (oldVersion < 5) await _createV5(db, backfill: true);
  if (oldVersion < 6) await _createV6(db);
  if (oldVersion < 7) {
    await _createV7(db);
    await _adoptKeptItemsV7(db);
  }
  if (oldVersion < 8) await migrateToV8(db);
}

Future<Database> openMomentsDatabase(String directory) {
  return openDatabase(
    p.join(directory, 'moments.db'),
    version: momentsSchemaVersion,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, version) => createMomentsSchema(db),
    onUpgrade: (db, oldVersion, newVersion) =>
        upgradeMomentsSchema(db, oldVersion),
  );
}
