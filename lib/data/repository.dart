import 'dart:convert';
import 'dart:io';

import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../core/dates.dart';
import '../core/lockout.dart';
import '../core/tag_normalizer.dart';
import 'database.dart';
import 'gallery/gallery_channel.dart';
import 'models.dart';
import 'notes_text.dart';

/// Another moment already uses the requested name + date.
class MomentConflict implements Exception {
  const MomentConflict(this.existing);

  final Moment existing;
}

/// Single entry point to local data (SQLite + media files).
/// Screens listen to [revision] and reload when it changes.
class MomentsRepository {
  MomentsRepository._();

  /// A repository on an already open database, for tests.
  @visibleForTesting
  MomentsRepository.withDatabase(Database db) : _db = db;

  static final MomentsRepository instance = MomentsRepository._();

  final ValueNotifier<int> revision = ValueNotifier(0);

  Database? _db;
  Directory? _mediaDir;
  Directory? _stickerDir;
  int _fileCounter = 0;

  Future<Database> get _database async {
    if (_db != null) return _db!;
    final docs = await getApplicationDocumentsDirectory();
    _mediaDir = Directory(p.join(docs.path, 'media'));
    await _mediaDir!.create(recursive: true);
    _stickerDir = Directory(p.join(docs.path, 'stickers'));
    await _stickerDir!.create(recursive: true);
    _db = await openMomentsDatabase(docs.path);
    return _db!;
  }

  void _changed() => revision.value++;

  int get _now => DateTime.now().millisecondsSinceEpoch;

  Future<String> _newMediaPath(String sourcePath) async {
    await _database;
    final ext = p.extension(sourcePath).toLowerCase();
    final name = '${_now}_${_fileCounter++}$ext';
    return p.join(_mediaDir!.path, name);
  }

  // ---------------------------------------------------------------- draft

  /// Adds a captured/picked file to the draft batch.
  /// [move] = true for camera temp files, false for gallery files (copied).
  Future<MediaItem> addDraft(
    String sourcePath, {
    MediaType? type,
    String? originalName,
    bool move = false,
  }) async {
    final db = await _database;
    final target = await _newMediaPath(sourcePath);
    final source = File(sourcePath);
    if (move) {
      try {
        await source.rename(target);
      } on FileSystemException {
        await source.copy(target);
        await source.delete();
      }
    } else {
      await source.copy(target);
    }
    final now = _now;
    final mediaType = type ?? MediaType.fromPath(sourcePath);
    final (assetId, id) = await db.transaction((txn) async {
      final assetId = await txn.insert('assets', {
        'source': 'app',
        'type': mediaType.name,
        'display_name': originalName,
        'taken_at': now,
        'path': target,
        'size': await File(target).length(),
        'created_at': now,
      });
      final id = await txn.insert('media', {
        'asset_id': assetId,
        'is_draft': 1,
        'created_at': now,
      });
      return (assetId, id);
    });
    _changed();
    return MediaItem(
      id: id,
      assetId: assetId,
      type: mediaType,
      path: target,
      capturedAt: now,
      originalName: originalName,
    );
  }

  Future<List<MediaItem>> draftItems() async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT $mediaItemColumns FROM media m '
      'JOIN assets a ON a.id = m.asset_id '
      'WHERE m.is_draft = 1 ORDER BY m.created_at, m.id',
    );
    return rows.map(MediaItem.fromRow).toList();
  }

  Future<void> removeDraftItem(MediaItem item) async {
    final db = await _database;
    final paths = await db.transaction((txn) async {
      await txn.delete(
        'media',
        where: 'id = ? AND is_draft = 1',
        whereArgs: [item.id],
      );
      return _dropUnusedAppAssets(txn, draftAssets: [item.assetId]);
    });
    for (final path in paths) {
      await _deleteFile(path);
    }
    _changed();
  }

  Future<void> discardDraft() async {
    final db = await _database;
    final paths = await db.transaction((txn) async {
      final assets = [
        for (final r in await txn.query(
          'media',
          columns: ['asset_id'],
          where: 'is_draft = 1',
        ))
          r['asset_id'] as int,
      ];
      await txn.delete('media', where: 'is_draft = 1');
      return _dropUnusedAppAssets(txn, draftAssets: assets);
    });
    for (final path in paths) {
      await _deleteFile(path);
    }
    _changed();
  }

  /// Deletes app-owned assets that nothing uses any more and returns their
  /// file paths (the caller deletes the files after the transaction).
  ///
  /// With [draftAssets] these are the untagged captures of a discarded draft
  /// that never reached a moment. Otherwise only legacy `file` items, which
  /// have no gallery copy (spec 022). App-owned photos and videos outside a
  /// moment are kept: they move into the phone's gallery (spec 022, phase 3).
  Future<List<String>> _dropUnusedAppAssets(
    DatabaseExecutor txn, {
    List<int>? draftAssets,
  }) async {
    if (draftAssets != null && draftAssets.isEmpty) return const [];
    final where =
        "a.source = 'app' AND NOT EXISTS "
        '(SELECT 1 FROM media m WHERE m.asset_id = a.id) AND '
        '${draftAssets != null ? 'a.id IN (${draftAssets.join(',')}) AND NOT EXISTS (SELECT 1 FROM asset_tags at WHERE at.asset_id = a.id)' : "a.type = 'file'"}';
    final rows = await txn.rawQuery(
      'SELECT a.id, a.path FROM assets a WHERE $where',
    );
    if (rows.isEmpty) return const [];
    await txn.rawDelete(
      'DELETE FROM assets WHERE id IN (${rows.map((r) => r['id']).join(',')})',
    );
    await _deleteUnusedTags(txn);
    return [
      for (final r in rows)
        if (r['path'] != null) r['path'] as String,
    ];
  }

  Future<void> _deleteUnusedTags(DatabaseExecutor txn) => txn.rawDelete(
    'DELETE FROM tags WHERE id NOT IN (SELECT tag_id FROM asset_tags)',
  );

  /// Moves the cover of [momentId] to its first photo (or first item) when
  /// the cover is unset or no longer one of its items.
  Future<void> _fixCover(DatabaseExecutor txn, int momentId) => txn.rawUpdate(
    '''
    UPDATE moments SET cover_media_id =
      (SELECT m.id FROM media m JOIN assets a ON a.id = m.asset_id
       WHERE m.moment_id = moments.id
       ORDER BY (a.type = 'photo' AND a.missing_since IS NULL) DESC,
         m.sort_order, m.id LIMIT 1)
    WHERE id = ? AND (cover_media_id IS NULL OR cover_media_id NOT IN
      (SELECT id FROM media WHERE moment_id = moments.id))''',
    [momentId],
  );

  /// Saves the whole draft batch into a moment with the given tags.
  /// Uses [existingMomentId], or finds/creates a moment by name + date.
  /// Returns the moment id.
  Future<int> commitDraft({
    required List<String> tags,
    int? existingMomentId,
    String? newMomentName,
    DateTime? newMomentDate,
  }) async {
    final cleanTags = tags.map(normalizeTag).where((t) => t.isNotEmpty).toSet();
    if (cleanTags.isEmpty) {
      throw ArgumentError('At least one tag is required');
    }
    final db = await _database;
    final momentId = await db.transaction((txn) async {
      final now = _now;
      int momentId;
      if (existingMomentId != null) {
        momentId = existingMomentId;
      } else {
        final name = (newMomentName ?? '').trim();
        if (name.isEmpty) throw ArgumentError('Moment name is required');
        final dateKey = toDateKey(newMomentDate ?? DateTime.now());
        final nameKey = name.toLowerCase();
        final found = await txn.query(
          'moments',
          columns: ['id'],
          where: 'name_key = ? AND moment_date = ?',
          whereArgs: [nameKey, dateKey],
        );
        momentId = found.isNotEmpty
            ? found.first['id'] as int
            : await txn.insert('moments', {
                'name': name,
                'name_key': nameKey,
                'moment_date': dateKey,
                'created_at': now,
                'updated_at': now,
              });
      }

      final tagIds = <int>[];
      for (final tag in cleanTags) {
        await txn.insert('tags', {
          'name': tag,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        final row = await txn.query(
          'tags',
          columns: ['id'],
          where: 'name = ?',
          whereArgs: [tag],
        );
        tagIds.add(row.first['id'] as int);
      }

      final maxSort =
          Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT MAX(sort_order) FROM media WHERE moment_id = ?',
              [momentId],
            ),
          ) ??
          -1;
      final drafts = await txn.query(
        'media',
        columns: ['id', 'asset_id'],
        where: 'is_draft = 1',
        orderBy: 'created_at, id',
      );
      var sort = maxSort + 1;
      for (final row in drafts) {
        final mediaId = row['id'] as int;
        final assetId = row['asset_id'] as int;
        final already = await txn.query(
          'media',
          columns: ['id'],
          where: 'moment_id = ? AND asset_id = ?',
          whereArgs: [momentId, assetId],
        );
        if (already.isNotEmpty) {
          // The photo is already in this moment: keep one link.
          await txn.delete('media', where: 'id = ?', whereArgs: [mediaId]);
        } else {
          await txn.update(
            'media',
            {'moment_id': momentId, 'is_draft': 0, 'sort_order': sort++},
            where: 'id = ?',
            whereArgs: [mediaId],
          );
        }
        for (final tagId in tagIds) {
          await txn.insert('asset_tags', {
            'asset_id': assetId,
            'tag_id': tagId,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }

      await txn.update(
        'moments',
        {'updated_at': now},
        where: 'id = ?',
        whereArgs: [momentId],
      );
      await _fixCover(txn, momentId);
      return momentId;
    });
    _changed();
    return momentId;
  }

  // ----------------------------------------------------------- suggestions

  /// Tags matching [query]: prefix matches first, then contains; most used first.
  /// Empty query returns the most recently used tags.
  Future<List<String>> suggestTags(String query, {int limit = 8}) async {
    final db = await _database;
    final q = normalizeTag(query);
    if (q.isEmpty) {
      final rows = await db.rawQuery(
        '''
        SELECT t.name FROM tags t
        JOIN asset_tags at ON at.tag_id = t.id
        GROUP BY t.id ORDER BY MAX(at.rowid) DESC LIMIT ?''',
        [limit],
      );
      return rows.map((r) => r['name'] as String).toList();
    }
    final rows = await db.rawQuery(
      '''
      SELECT t.name, COUNT(at.asset_id) AS uses,
        CASE WHEN t.name LIKE ? THEN 0 ELSE 1 END AS rank
      FROM tags t LEFT JOIN asset_tags at ON at.tag_id = t.id
      WHERE t.name LIKE ?
      GROUP BY t.id ORDER BY rank, uses DESC, t.name LIMIT ?''',
      ['$q%', '%$q%', limit],
    );
    return rows.map((r) => r['name'] as String).toList();
  }

  /// Moments whose name contains [query]; empty query returns the latest ones.
  Future<List<Moment>> suggestMoments(String query, {int limit = 8}) async {
    final db = await _database;
    final q = query.trim().toLowerCase();
    final rows = await db.query(
      'moments',
      where: q.isEmpty ? null : 'name_key LIKE ?',
      whereArgs: q.isEmpty ? null : ['%$q%'],
      orderBy: 'moment_date DESC, updated_at DESC',
      limit: limit,
    );
    return rows.map(Moment.fromRow).toList();
  }

  // ---------------------------------------------------------------- reads

  /// Moments for the Home list. With [search], only moments whose name or
  /// diary-page text contains it (case-insensitive, FR-06).
  Future<List<MomentSummary>> momentSummaries({String? search}) async {
    final db = await _database;
    final q = (search ?? '').trim().toLowerCase();
    final where = q.isEmpty
        ? ''
        : r"WHERE mo.name_key LIKE ? ESCAPE '\' "
              r"OR (mo.pin_hash IS NULL AND lower(mo.notes_text) LIKE ? ESCAPE '\')";
    final like = '%${escapeLike(q)}%';
    final rows = await db.rawQuery(
      '''
      SELECT mo.*,
        (SELECT COUNT(*) FROM media WHERE moment_id = mo.id) AS media_count,
        ca.path AS cover_path, ca.type AS cover_type,
        ca.store_id AS cover_store_id
      FROM moments mo
      LEFT JOIN media c ON c.id = mo.cover_media_id
      LEFT JOIN assets ca ON ca.id = c.asset_id
      $where
      ORDER BY mo.moment_date DESC, mo.updated_at DESC''',
      q.isEmpty ? null : [like, like],
    );
    return [
      for (final r in rows)
        MomentSummary(
          moment: Moment.fromRow(r),
          mediaCount: r['media_count'] as int,
          coverPath: r['cover_path'] as String?,
          coverType: r['cover_type'] == null
              ? null
              : MediaType.fromName(r['cover_type'] as String),
          coverStoreId: r['cover_store_id'] as int?,
        ),
    ];
  }

  /// Tags with their number of photos (tags belong to the photo, spec 022);
  /// with [search], only tags containing it.
  Future<List<TagSummary>> tagSummaries({String? search}) async {
    final db = await _database;
    final q = normalizeTag(search ?? '');
    const cover = '''
      FROM asset_tags at2 JOIN assets a2 ON a2.id = at2.asset_id
      WHERE at2.tag_id = t.id
      ORDER BY (a2.type = 'photo') DESC, a2.taken_at DESC LIMIT 1''';
    final rows = await db.rawQuery(
      '''
      SELECT t.name, COUNT(at.asset_id) AS media_count,
        (SELECT a2.path $cover) AS cover_path,
        (SELECT a2.type $cover) AS cover_type,
        (SELECT a2.store_id $cover) AS cover_store_id
      FROM tags t
      JOIN asset_tags at ON at.tag_id = t.id
      ${q.isEmpty ? '' : r"WHERE t.name LIKE ? ESCAPE '\'"}
      GROUP BY t.id
      ORDER BY MAX(at.rowid) DESC''',
      q.isEmpty ? null : ['%${escapeLike(q)}%'],
    );
    return rows
        .map(
          (r) => TagSummary(
            name: r['name'] as String,
            mediaCount: r['media_count'] as int,
            coverPath: r['cover_path'] as String?,
            coverType: r['cover_type'] == null
                ? null
                : MediaType.fromName(r['cover_type'] as String),
            coverStoreId: r['cover_store_id'] as int?,
          ),
        )
        .toList();
  }

  Future<Moment?> moment(int id) async {
    final db = await _database;
    final rows = await db.query('moments', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Moment.fromRow(rows.first);
  }

  Future<List<MediaItem>> mediaOfMoment(int momentId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT $mediaItemColumns FROM media m '
      'JOIN assets a ON a.id = m.asset_id '
      'WHERE m.moment_id = ? ORDER BY m.sort_order, m.id',
      [momentId],
    );
    return rows.map(MediaItem.fromRow).toList();
  }

  Future<List<String>> tagsOfMoment(int momentId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT t.name, COUNT(*) AS uses FROM tags t
      JOIN asset_tags at ON at.tag_id = t.id
      JOIN media m ON m.asset_id = at.asset_id
      WHERE m.moment_id = ?
      GROUP BY t.id ORDER BY uses DESC, t.name''',
      [momentId],
    );
    return rows.map((r) => r['name'] as String).toList();
  }

  /// All photos with [tag], grouped by their moment (newest moment first).
  /// Locked moments are not shown: photos that are in no other moment, and
  /// photos in no moment at all, form the last group, "Gallery", with
  /// `moment == null` (spec 022). Their [MediaItem.id] is the negative asset
  /// id, since they are not a moment item.
  Future<List<MomentGroup>> mediaByTag(String tag) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT $mediaItemColumns, mo.id AS mo_id, mo.name AS mo_name,
        mo.moment_date AS mo_date, mo.created_at AS mo_created,
        mo.cover_media_id AS mo_cover
      FROM media m
      JOIN assets a ON a.id = m.asset_id
      JOIN asset_tags at ON at.asset_id = a.id
      JOIN tags t ON t.id = at.tag_id
      JOIN moments mo ON mo.id = m.moment_id
      WHERE t.name = ? AND m.is_draft = 0 AND mo.pin_hash IS NULL
      ORDER BY mo.moment_date DESC, mo.id, m.sort_order, m.id''',
      [tag],
    );
    final groups = <int, MomentGroup>{};
    for (final r in rows) {
      final momentId = r['mo_id'] as int;
      final group = groups.putIfAbsent(
        momentId,
        () => MomentGroup(
          moment: Moment(
            id: momentId,
            name: r['mo_name'] as String,
            dateKey: r['mo_date'] as String,
            createdAt: r['mo_created'] as int,
            coverMediaId: r['mo_cover'] as int?,
          ),
          items: [],
        ),
      );
      group.items.add(MediaItem.fromRow(r));
    }
    final loose = await db.rawQuery(
      '''
      SELECT -a.id AS id, NULL AS moment_id, a.id AS asset_id, 0 AS is_draft,
        0 AS sort_order, a.type, a.path, a.display_name AS original_name,
        a.taken_at AS captured_at, a.store_id, a.missing_since
      FROM assets a
      JOIN asset_tags at ON at.asset_id = a.id
      JOIN tags t ON t.id = at.tag_id
      WHERE t.name = ? AND NOT EXISTS (
        SELECT 1 FROM media m JOIN moments mo ON mo.id = m.moment_id
        WHERE m.asset_id = a.id AND m.is_draft = 0 AND mo.pin_hash IS NULL)
      ORDER BY a.taken_at DESC, a.id DESC''',
      [tag],
    );
    return [
      ...groups.values,
      if (loose.isNotEmpty)
        MomentGroup(moment: null, items: loose.map(MediaItem.fromRow).toList()),
    ];
  }

  /// Tags of every media item in a moment (for the tag filter, spec 016).
  Future<Map<int, Set<String>>> tagsByMediaOfMoment(int momentId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT m.id AS media_id, t.name FROM media m
      JOIN asset_tags at ON at.asset_id = m.asset_id
      JOIN tags t ON t.id = at.tag_id
      WHERE m.moment_id = ?''',
      [momentId],
    );
    final map = <int, Set<String>>{};
    for (final r in rows) {
      map.putIfAbsent(r['media_id'] as int, () => {}).add(r['name'] as String);
    }
    return map;
  }

  // --------------------------------------------------------- notes & locks

  /// Sticky-note color of a moment (`null` = automatic, spec 014).
  Future<void> setNoteColor(int momentId, String? colorKey) async {
    final db = await _database;
    await db.update(
      'moments',
      {'note_color': colorKey},
      where: 'id = ?',
      whereArgs: [momentId],
    );
    _changed();
  }

  static String _hashPin(String pin, String salt) {
    var digest = utf8.encode('$salt:$pin');
    for (var i = 0; i < 20000; i++) {
      digest = Uint8List.fromList(sha256.convert(digest).bytes);
    }
    return base64Encode(digest);
  }

  /// Locks a moment with a 6-digit PIN (spec 015). Only a salted hash is
  /// stored.
  Future<void> setPin(int momentId, String pin) async {
    final rnd = math.Random.secure();
    final salt = base64Encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
    final db = await _database;
    await db.update(
      'moments',
      {
        'pin_hash': _hashPin(pin, salt),
        'pin_salt': salt,
        'lock_fails': 0,
        'lock_first_fail_at': null,
        'lock_level': 0,
        'lock_until': null,
      },
      where: 'id = ?',
      whereArgs: [momentId],
    );
    _changed();
  }

  /// Removes the lock (caller must have verified the PIN first).
  Future<void> clearPin(int momentId) async {
    final db = await _database;
    await db.update(
      'moments',
      {
        'pin_hash': null,
        'pin_salt': null,
        'lock_fails': 0,
        'lock_first_fail_at': null,
        'lock_level': 0,
        'lock_until': null,
      },
      where: 'id = ?',
      whereArgs: [momentId],
    );
    _changed();
  }

  Future<LockoutState> lockoutState(int momentId) async {
    final db = await _database;
    final rows = await db.query(
      'moments',
      columns: ['lock_fails', 'lock_first_fail_at', 'lock_level', 'lock_until'],
      where: 'id = ?',
      whereArgs: [momentId],
    );
    if (rows.isEmpty) return LockoutState.initial;
    final r = rows.first;
    DateTime? t(Object? v) =>
        v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
    return LockoutState(
      fails: r['lock_fails'] as int? ?? 0,
      firstFailAt: t(r['lock_first_fail_at']),
      level: r['lock_level'] as int? ?? 0,
      lockedUntil: t(r['lock_until']),
    );
  }

  /// Checks a PIN and applies the lockout rules (core/lockout.dart).
  /// On [PinOutcome.delete] the moment is deleted; its photos stay
  /// (spec 022).
  Future<PinAttemptResult> tryPin(int momentId, String pin) async {
    final db = await _database;
    final rows = await db.query(
      'moments',
      columns: ['pin_hash', 'pin_salt'],
      where: 'id = ?',
      whereArgs: [momentId],
    );
    if (rows.isEmpty || rows.first['pin_hash'] == null) {
      return const PinAttemptResult(PinOutcome.unlocked, LockoutState.initial);
    }
    final state = await lockoutState(momentId);
    final now = DateTime.now();
    final correct =
        !state.isLocked(now) &&
        _hashPin(pin, rows.first['pin_salt'] as String) ==
            rows.first['pin_hash'];
    final result = applyPinAttempt(state, correct: correct, now: now);
    if (result.outcome == PinOutcome.delete) {
      await deleteMoment(momentId);
      return result;
    }
    final s2 = result.state;
    await db.update(
      'moments',
      {
        'lock_fails': s2.fails,
        'lock_first_fail_at': s2.firstFailAt?.millisecondsSinceEpoch,
        'lock_level': s2.level,
        'lock_until': s2.lockedUntil?.millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [momentId],
    );
    return result;
  }

  /// Removes items from their moment (spec 022): only the links go; the
  /// photos stay in the phone's gallery and keep their tags. Legacy `file`
  /// items that no moment uses any more are deleted with their app file.
  Future<void> removeFromMoment(List<MediaItem> items) async {
    final ids = [
      for (final i in items)
        if (i.id > 0) i.id,
    ];
    if (ids.isEmpty) return;
    final db = await _database;
    final paths = await db.transaction((txn) async {
      final moments = [
        for (final r in await txn.rawQuery(
          'SELECT DISTINCT moment_id FROM media WHERE id IN (${ids.join(',')}) '
          'AND moment_id IS NOT NULL',
        ))
          r['moment_id'] as int,
      ];
      await txn.rawDelete('DELETE FROM media WHERE id IN (${ids.join(',')})');
      for (final m in moments) {
        await _fixCover(txn, m);
        await txn.update(
          'moments',
          {'updated_at': _now},
          where: 'id = ?',
          whereArgs: [m],
        );
      }
      return _dropUnusedAppAssets(txn);
    });
    for (final path in paths) {
      await _deleteFile(path);
    }
    _changed();
  }

  /// Existing moment with the same name + date, if any (case-insensitive).
  Future<Moment?> findMoment(String name, DateTime date) async {
    final db = await _database;
    final rows = await db.query(
      'moments',
      where: 'name_key = ? AND moment_date = ?',
      whereArgs: [name.trim().toLowerCase(), toDateKey(date)],
    );
    return rows.isEmpty ? null : Moment.fromRow(rows.first);
  }

  /// Tags of the most recently added media in a moment (default tags when
  /// adding a new batch to it — REQUIREMENTS 5.4).
  Future<List<String>> lastTagsOfMoment(int momentId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT t.name FROM tags t
      JOIN asset_tags at ON at.tag_id = t.id
      WHERE at.asset_id = (SELECT asset_id FROM media WHERE moment_id = ?
                           ORDER BY created_at DESC, id DESC LIMIT 1)
      ORDER BY t.name''',
      [momentId],
    );
    return rows.map((r) => r['name'] as String).toList();
  }

  /// Tags of the photo behind a moment item (or, for a negative id, of the
  /// asset `-mediaId`, see [mediaByTag]).
  Future<List<String>> tagsOfMedia(int mediaId) async {
    final db = await _database;
    final assetId = await _assetOf(db, mediaId);
    final rows = await db.rawQuery(
      '''
      SELECT t.name FROM tags t JOIN asset_tags at ON at.tag_id = t.id
      WHERE at.asset_id = ? ORDER BY t.name''',
      [assetId],
    );
    return rows.map((r) => r['name'] as String).toList();
  }

  Future<int?> _assetOf(DatabaseExecutor db, int mediaId) async {
    if (mediaId < 0) return -mediaId;
    final rows = await db.query(
      'media',
      columns: ['asset_id'],
      where: 'id = ?',
      whereArgs: [mediaId],
    );
    return rows.isEmpty ? null : rows.first['asset_id'] as int;
  }

  // ---------------------------------------------------------------- edits

  /// Renames / re-dates a moment.
  /// Throws [MomentConflict] when another moment already has name + date.
  Future<void> updateMoment(
    int momentId, {
    required String name,
    required DateTime date,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Moment name is required');
    final other = await findMoment(clean, date);
    if (other != null && other.id != momentId) throw MomentConflict(other);
    final db = await _database;
    await db.update(
      'moments',
      {
        'name': clean,
        'name_key': clean.toLowerCase(),
        'moment_date': toDateKey(date),
        'updated_at': _now,
      },
      where: 'id = ?',
      whereArgs: [momentId],
    );
    _changed();
  }

  /// Moves all media of [fromId] into [intoId] and deletes [fromId].
  Future<void> mergeMoments({required int fromId, required int intoId}) async {
    if (fromId == intoId) return;
    final db = await _database;
    await db.transaction((txn) async {
      // A photo in both moments keeps the link of [intoId]; diary page
      // elements of [fromId] that point at the dropped link are redirected.
      final dupes = <int, int>{
        for (final r in await txn.rawQuery(
          '''
          SELECT f.id AS from_id, i.id AS into_id FROM media f
          JOIN media i ON i.asset_id = f.asset_id AND i.moment_id = ?
          WHERE f.moment_id = ?''',
          [intoId, fromId],
        ))
          r['from_id'] as int: r['into_id'] as int,
      };
      if (dupes.isNotEmpty) {
        await txn.rawDelete(
          'DELETE FROM media WHERE id IN (${dupes.keys.join(',')})',
        );
        final from = await txn.query(
          'moments',
          columns: ['notes'],
          where: 'id = ?',
          whereArgs: [fromId],
        );
        final notes = remapMediaIdsJson(from.first['notes'] as String?, dupes);
        await txn.update(
          'moments',
          {'notes': notes},
          where: 'id = ?',
          whereArgs: [fromId],
        );
      }
      final maxSort =
          Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT MAX(sort_order) FROM media WHERE moment_id = ?',
              [intoId],
            ),
          ) ??
          -1;
      await txn.rawUpdate(
        'UPDATE media SET moment_id = ?, sort_order = sort_order + ? WHERE moment_id = ?',
        [intoId, maxSort + 1, fromId],
      );
      await txn.rawUpdate(
        'UPDATE voice_notes SET moment_id = ? WHERE moment_id = ?',
        [intoId, fromId],
      );
      final notes = await txn.query(
        'moments',
        columns: ['id', 'notes'],
        where: 'id IN (?, ?)',
        whereArgs: [intoId, fromId],
      );
      String? notesOf(int id) =>
          notes.firstWhere(
                (r) => r['id'] == id,
                orElse: () => const {},
              )['notes']
              as String?;
      await txn.update(
        'moments',
        {
          'notes': mergeNotesJson(notesOf(intoId), notesOf(fromId)),
          'notes_text': notesPlainText(
            mergeNotesJson(notesOf(intoId), notesOf(fromId)),
          ),
        },
        where: 'id = ?',
        whereArgs: [intoId],
      );
      await txn.delete('moments', where: 'id = ?', whereArgs: [fromId]);
      await txn.update(
        'moments',
        {'updated_at': _now},
        where: 'id = ?',
        whereArgs: [intoId],
      );
      await _fixCover(txn, intoId);
    });
    _changed();
  }

  Future<void> setCover(int momentId, int mediaId) async {
    final db = await _database;
    await db.update(
      'moments',
      {'cover_media_id': mediaId, 'updated_at': _now},
      where: 'id = ?',
      whereArgs: [momentId],
    );
    _changed();
  }

  /// Replaces the tags of the photo behind a moment item (min. 1 tag). The
  /// tags belong to the photo, so every moment it is in shows them.
  Future<void> setMediaTags(int mediaId, List<String> tags) async {
    final clean = tags.map(normalizeTag).where((t) => t.isNotEmpty).toSet();
    if (clean.isEmpty) throw ArgumentError('At least one tag is required');
    final db = await _database;
    await db.transaction((txn) async {
      final assetId = await _assetOf(txn, mediaId);
      if (assetId == null) return;
      await txn.delete(
        'asset_tags',
        where: 'asset_id = ?',
        whereArgs: [assetId],
      );
      for (final tag in clean) {
        await txn.insert('tags', {
          'name': tag,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        final row = await txn.query(
          'tags',
          columns: ['id'],
          where: 'name = ?',
          whereArgs: [tag],
        );
        await txn.insert('asset_tags', {
          'asset_id': assetId,
          'tag_id': row.first['id'],
        });
      }
      await _deleteUnusedTags(txn);
    });
    _changed();
  }

  /// Saves the diary page JSON of a moment (`null` = empty page).
  Future<void> saveNotes(int momentId, String? json) async {
    final db = await _database;
    await db.update(
      'moments',
      {'notes': json, 'notes_text': notesPlainText(json), 'updated_at': _now},
      where: 'id = ?',
      whereArgs: [momentId],
    );
    _changed();
  }

  // ------------------------------------------------------------- settings

  Future<String?> setting(String key) async {
    final db = await _database;
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await _database;
    await db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ------------------------------------------------------------- stickers

  Future<List<CustomSticker>> customStickers() async {
    final db = await _database;
    final rows = await db.query('stickers', orderBy: 'created_at DESC');
    return rows.map(CustomSticker.fromRow).toList();
  }

  /// Saves a PNG sticker (with transparency) and returns it.
  Future<CustomSticker> addSticker(Uint8List png) async {
    final db = await _database;
    final path = p.join(_stickerDir!.path, '${_now}_${_fileCounter++}.png');
    await File(path).writeAsBytes(png, flush: true);
    final id = await db.insert('stickers', {'path': path, 'created_at': _now});
    return CustomSticker(id: id, path: path);
  }

  Future<void> deleteSticker(CustomSticker sticker) async {
    final db = await _database;
    await db.delete('stickers', where: 'id = ?', whereArgs: [sticker.id]);
    await _deleteFile(sticker.path);
  }

  // ---------------------------------------------------------- voice notes

  /// Moves a recorded audio file into app storage and registers it.
  Future<VoiceNote> addVoiceNote(
    int momentId,
    String tempPath, {
    required Duration duration,
    required List<double> waveform,
  }) async {
    final db = await _database;
    final target = await _newMediaPath(tempPath);
    final source = File(tempPath);
    try {
      await source.rename(target);
    } on FileSystemException {
      await source.copy(target);
      await source.delete();
    }
    final bars = [for (final v in waveform) (v * 100).roundToDouble() / 100];
    final id = await db.insert('voice_notes', {
      'moment_id': momentId,
      'path': target,
      'duration_ms': duration.inMilliseconds,
      'waveform': jsonEncode(bars),
      'created_at': _now,
    });
    return VoiceNote(
      id: id,
      momentId: momentId,
      path: target,
      duration: duration,
      waveform: bars,
    );
  }

  Future<List<VoiceNote>> voiceNotesOfMoment(int momentId) async {
    final db = await _database;
    final rows = await db.query(
      'voice_notes',
      where: 'moment_id = ?',
      whereArgs: [momentId],
    );
    return rows.map(VoiceNote.fromRow).toList();
  }

  /// Deletes voice notes of a moment that the diary page no longer uses.
  /// Called when the editor closes (after undo history is gone).
  Future<void> deleteUnusedVoiceNotes(int momentId, Set<int> usedIds) async {
    final db = await _database;
    for (final v in await voiceNotesOfMoment(momentId)) {
      if (usedIds.contains(v.id)) continue;
      await db.delete('voice_notes', where: 'id = ?', whereArgs: [v.id]);
      await _deleteFile(v.path);
    }
  }

  // -------------------------------------------------------------- deletes

  /// Deletes a moment with its diary page and voice notes (spec 022). Its
  /// photos stay in the phone's gallery with their tags; only the links go.
  /// Used by the delete dialog and the automatic deletion after too many
  /// wrong PINs (spec 015). Returns how many items the moment had.
  Future<int> deleteMoment(int momentId) async {
    final voices = await voiceNotesOfMoment(momentId);
    final db = await _database;
    final (count, paths) = await db.transaction((txn) async {
      final count =
          Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COUNT(*) FROM media WHERE moment_id = ?',
              [momentId],
            ),
          ) ??
          0;
      await txn.delete('moments', where: 'id = ?', whereArgs: [momentId]);
      return (count, await _dropUnusedAppAssets(txn));
    });
    for (final path in [...paths, for (final v in voices) v.path]) {
      await _deleteFile(path);
    }
    _changed();
    return count;
  }

  Future<void> _deleteFile(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone; nothing to do.
    }
  }

  // -------------------------------------------------------------- gallery

  /// Adds or updates gallery photos/videos in the local index by their
  /// MediaStore id (spec 022). An item that was missing and is back (e.g.
  /// restored from the gallery's trash) is no longer missing; its tags are
  /// not restored.
  Future<void> upsertGalleryAssets(List<GalleryRow> rows) async {
    if (rows.isEmpty) return;
    final db = await _database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      final now = _now;
      for (final r in rows) {
        // UPDATE + INSERT OR IGNORE: Android 8–10 ship SQLite older than
        // 3.24, which has no ON CONFLICT … DO UPDATE.
        batch.rawUpdate(
          '''
          UPDATE assets SET type = ?, mime = ?, display_name = ?, album = ?,
            relative_path = ?, taken_at = ?, date_modified = ?, size = ?,
            missing_since = NULL
          WHERE store_id = ?''',
          [
            r.type.name,
            r.mime,
            r.name,
            r.album,
            r.relativePath,
            r.takenAt,
            r.modified,
            r.size,
            r.id,
          ],
        );
        batch.rawInsert(
          '''
          INSERT OR IGNORE INTO assets (source, store_id, type, mime,
            display_name, album, relative_path, taken_at, date_modified, size,
            created_at)
          VALUES ('gallery', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
          [
            r.id,
            r.type.name,
            r.mime,
            r.name,
            r.album,
            r.relativePath,
            r.takenAt,
            r.modified,
            r.size,
            now,
          ],
        );
      }
      await batch.commit(noResult: true);
      await _relinkRestored(txn);
    });
    // New or changed photos: open Gallery views reload.
    _changed();
  }

  /// Handles photos/videos deleted from the phone's gallery (spec 022): every
  /// gallery asset whose MediaStore id is not in [presentStoreIds] loses its
  /// tags; in a moment it stays as a missing item, otherwise it is removed
  /// from the index. Tags no other item uses are deleted.
  Future<GalleryDeletion> applyGalleryDeletions(
    Set<int> presentStoreIds,
  ) async {
    final db = await _database;
    final result = await db.transaction((txn) async {
      final gone = [
        for (final r in await txn.rawQuery(
          "SELECT id, store_id FROM assets WHERE source = 'gallery' "
          'AND store_id IS NOT NULL AND missing_since IS NULL',
        ))
          if (!presentStoreIds.contains(r['store_id'] as int)) r['id'] as int,
      ];
      if (gone.isEmpty) return const GalleryDeletion(count: 0);
      final tagsBefore = {
        for (final r in await txn.query('tags', columns: ['name']))
          r['name'] as String,
      };
      final now = _now;
      final moments = <int>{};
      for (var i = 0; i < gone.length; i += 500) {
        final ids = gone.skip(i).take(500).join(',');
        await txn.rawDelete('DELETE FROM asset_tags WHERE asset_id IN ($ids)');
        await txn.rawDelete(
          'DELETE FROM media WHERE is_draft = 1 AND asset_id IN ($ids)',
        );
        for (final r in await txn.rawQuery(
          'SELECT DISTINCT moment_id FROM media WHERE asset_id IN ($ids) '
          'AND moment_id IS NOT NULL',
        )) {
          moments.add(r['moment_id'] as int);
        }
        await txn.rawUpdate(
          'UPDATE assets SET missing_since = ? WHERE id IN ($ids) '
          'AND EXISTS (SELECT 1 FROM media m WHERE m.asset_id = assets.id)',
          [now],
        );
        await txn.rawDelete(
          'DELETE FROM assets WHERE id IN ($ids) AND missing_since IS NULL',
        );
      }
      await _deleteUnusedTags(txn);
      for (final m in moments) {
        await txn.rawUpdate(
          '''
          UPDATE moments SET cover_media_id = NULL WHERE id = ? AND
            cover_media_id IN (SELECT m.id FROM media m
              JOIN assets a ON a.id = m.asset_id
              WHERE a.missing_since IS NOT NULL)''',
          [m],
        );
        await _fixCover(txn, m);
      }
      final tagsAfter = {
        for (final r in await txn.query('tags', columns: ['name']))
          r['name'] as String,
      };
      return GalleryDeletion(
        count: gone.length,
        removedTags: tagsBefore.difference(tagsAfter).toList()..sort(),
      );
    });
    if (!result.isEmpty) _changed();
    return result;
  }

  static const _tagCount =
      '(SELECT COUNT(*) FROM asset_tags t WHERE t.asset_id = a.id) AS tag_count';

  /// Albums of the phone's gallery, biggest first, each with its 4 latest
  /// items as covers (spec 022).
  Future<List<GalleryAlbum>> galleryAlbums() async {
    final db = await _database;
    final rows = await db.rawQuery("""
      SELECT a.album AS name, COUNT(*) AS count
      FROM assets a
      WHERE a.source = 'gallery' AND a.missing_since IS NULL
        AND a.album IS NOT NULL
      GROUP BY a.album ORDER BY count DESC, a.album""");
    return [
      for (final r in rows)
        GalleryAlbum(
          name: r['name'] as String,
          count: r['count'] as int,
          covers: await galleryAssets(album: r['name'] as String, limit: 4),
        ),
    ];
  }

  /// Photos and videos of the phone's gallery (not missing) with their tag
  /// count; filtered by [album], [tag] or [untaggedOnly].
  Future<List<Asset>> galleryAssets({
    String? album,
    String? tag,
    bool untaggedOnly = false,
    GalleryOrder order = GalleryOrder.newest,
    int offset = 0,
    int limit = 200,
  }) async {
    final db = await _database;
    final where = ["a.source = 'gallery'", 'a.missing_since IS NULL'];
    final args = <Object?>[];
    if (album != null) {
      where.add('a.album = ?');
      args.add(album);
    }
    if (tag != null) {
      where.add(
        'EXISTS (SELECT 1 FROM asset_tags t JOIN tags g ON g.id = t.tag_id '
        'WHERE t.asset_id = a.id AND g.name = ?)',
      );
      args.add(tag);
    }
    if (untaggedOnly) {
      where.add(
        'NOT EXISTS (SELECT 1 FROM asset_tags t WHERE t.asset_id = a.id)',
      );
    }
    final dir = order == GalleryOrder.newest ? 'DESC' : 'ASC';
    final rows = await db.rawQuery(
      'SELECT a.*, $_tagCount FROM assets a WHERE ${where.join(' AND ')} '
      'ORDER BY a.taken_at $dir, a.id $dir LIMIT ? OFFSET ?',
      [...args, limit, offset],
    );
    return rows.map(Asset.fromRow).toList();
  }

  Future<GalleryCounts> galleryCounts() async {
    final db = await _database;
    final r = (await db.rawQuery("""
      SELECT COUNT(*) AS total,
        SUM(EXISTS (SELECT 1 FROM asset_tags t WHERE t.asset_id = a.id))
          AS tagged
      FROM assets a
      WHERE a.source = 'gallery' AND a.missing_since IS NULL""")).first;
    final total = r['total'] as int? ?? 0;
    final tagged = r['tagged'] as int? ?? 0;
    return GalleryCounts(
      total: total,
      tagged: tagged,
      untagged: total - tagged,
    );
  }

  /// Every tag as an album: its number of photos and the 4 latest as
  /// covers, most items first (spec 022).
  Future<List<TagAlbum>> tagAlbums() async {
    final db = await _database;
    final rows = await db.rawQuery("""
      SELECT g.id, g.name, COUNT(*) AS count FROM tags g
      JOIN asset_tags t ON t.tag_id = g.id
      JOIN assets a ON a.id = t.asset_id AND a.missing_since IS NULL
      GROUP BY g.id ORDER BY count DESC, g.name""");
    final albums = <TagAlbum>[];
    for (final r in rows) {
      final covers = await db.rawQuery(
        """
        SELECT a.*, $_tagCount FROM assets a
        JOIN asset_tags t ON t.asset_id = a.id
        WHERE t.tag_id = ? AND a.missing_since IS NULL
        ORDER BY a.taken_at DESC, a.id DESC LIMIT 4""",
        [r['id']],
      );
      albums.add(
        TagAlbum(
          name: r['name'] as String,
          count: r['count'] as int,
          covers: covers.map(Asset.fromRow).toList(),
        ),
      );
    }
    return albums;
  }

  /// Names of the unlocked moments on each of these days (`yyyy-MM-dd`), for
  /// the Gallery day headers.
  Future<Map<String, List<String>>> momentNamesOnDays(
    Set<String> dateKeys,
  ) async {
    if (dateKeys.isEmpty) return const {};
    final db = await _database;
    final rows = await db.query(
      'moments',
      columns: ['name', 'moment_date'],
      where:
          'pin_hash IS NULL AND moment_date IN '
          '(${List.filled(dateKeys.length, '?').join(',')})',
      whereArgs: dateKeys.toList(),
      orderBy: 'created_at',
    );
    final map = <String, List<String>>{};
    for (final r in rows) {
      map
          .putIfAbsent(r['moment_date'] as String, () => [])
          .add(r['name'] as String);
    }
    return map;
  }

  /// For the "Tag many" sheet: each tag on these assets with how many of
  /// them have it.
  Future<Map<String, int>> tagCountsOf(List<int> assetIds) async {
    if (assetIds.isEmpty) return const {};
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT g.name, COUNT(*) AS n FROM asset_tags t '
      'JOIN tags g ON g.id = t.tag_id '
      'WHERE t.asset_id IN (${assetIds.join(',')}) '
      'GROUP BY g.id ORDER BY n DESC, g.name',
    );
    return {for (final r in rows) r['name'] as String: r['n'] as int};
  }

  Future<int> _tagId(DatabaseExecutor txn, String tag) async {
    await txn.insert('tags', {
      'name': tag,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    return (await txn.query(
          'tags',
          columns: ['id'],
          where: 'name = ?',
          whereArgs: [tag],
        )).first['id']
        as int;
  }

  /// Puts [tag] on every asset (spec 022: tags belong to the photo).
  Future<void> addTagToAssets(String tag, List<int> assetIds) async {
    final clean = normalizeTag(tag);
    if (clean.isEmpty || assetIds.isEmpty) return;
    final db = await _database;
    await db.transaction((txn) async {
      final tagId = await _tagId(txn, clean);
      for (final id in assetIds) {
        await txn.insert('asset_tags', {
          'asset_id': id,
          'tag_id': tagId,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
    _changed();
  }

  /// Takes [tag] off every asset; the tag goes when nothing uses it.
  Future<void> removeTagFromAssets(String tag, List<int> assetIds) async {
    tag = normalizeTag(tag);
    if (tag.isEmpty || assetIds.isEmpty) return;
    final db = await _database;
    await db.transaction((txn) async {
      await txn.rawDelete(
        'DELETE FROM asset_tags WHERE asset_id IN (${assetIds.join(',')}) '
        'AND tag_id IN (SELECT id FROM tags WHERE name = ?)',
        [tag],
      );
      await _deleteUnusedTags(txn);
    });
    _changed();
  }

  Future<List<String>> tagsOfAsset(int assetId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT g.name FROM tags g JOIN asset_tags t ON t.tag_id = g.id '
      'WHERE t.asset_id = ? ORDER BY g.name',
      [assetId],
    );
    return rows.map((r) => r['name'] as String).toList();
  }

  /// Replaces the tags of a photo; an empty list is allowed (spec 022).
  Future<void> setAssetTags(int assetId, List<String> tags) async {
    final clean = tags.map(normalizeTag).where((t) => t.isNotEmpty).toSet();
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete(
        'asset_tags',
        where: 'asset_id = ?',
        whereArgs: [assetId],
      );
      for (final tag in clean) {
        await txn.insert('asset_tags', {
          'asset_id': assetId,
          'tag_id': await _tagId(txn, tag),
        });
      }
      await _deleteUnusedTags(txn);
    });
    _changed();
  }

  Future<List<String>> recentTags({int limit = 8}) =>
      suggestTags('', limit: limit);

  Future<Asset?> asset(int id) async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT a.*, $_tagCount FROM assets a WHERE a.id = ?',
      [id],
    );
    return rows.isEmpty ? null : Asset.fromRow(rows.first);
  }

  /// The moments a photo is in; locked ones are only counted.
  Future<AssetMoments> momentsOfAsset(int assetId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT mo.* FROM moments mo JOIN media m ON m.moment_id = mo.id '
      'WHERE m.asset_id = ? AND m.is_draft = 0 '
      'ORDER BY mo.moment_date DESC, mo.id DESC',
      [assetId],
    );
    final moments = rows.map(Moment.fromRow).toList();
    return AssetMoments(
      moments: [
        for (final m in moments)
          if (!m.locked) m,
      ],
      lockedCount: moments.where((m) => m.locked).length,
    );
  }

  /// Adds photos to a moment (those already in it are skipped); they keep
  /// their tags. Returns how many were added.
  Future<int> addAssetsToMoment(int momentId, List<int> assetIds) async {
    final db = await _database;
    final added = await db.transaction((txn) async {
      final have = {
        for (final r in await txn.query(
          'media',
          columns: ['asset_id'],
          where: 'moment_id = ?',
          whereArgs: [momentId],
        ))
          r['asset_id'] as int,
      };
      var sort =
          (Sqflite.firstIntValue(
                await txn.rawQuery(
                  'SELECT MAX(sort_order) FROM media WHERE moment_id = ?',
                  [momentId],
                ),
              ) ??
              -1) +
          1;
      final now = _now;
      var added = 0;
      for (final id in assetIds) {
        if (!have.add(id)) continue;
        await txn.insert('media', {
          'moment_id': momentId,
          'asset_id': id,
          'sort_order': sort++,
          'created_at': now,
        });
        added++;
      }
      if (added > 0) {
        await txn.update(
          'moments',
          {'updated_at': now},
          where: 'id = ?',
          whereArgs: [momentId],
        );
        await _fixCover(txn, momentId);
      }
      return added;
    });
    if (added > 0) _changed();
    return added;
  }

  /// The moment with this name + date; created when there is none.
  Future<int> createMoment(String name, DateTime date) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Moment name is required');
    final found = await findMoment(clean, date);
    if (found != null) return found.id;
    final db = await _database;
    final now = _now;
    final id = await db.insert('moments', {
      'name': clean,
      'name_key': clean.toLowerCase(),
      'moment_date': toDateKey(date),
      'created_at': now,
      'updated_at': now,
    });
    _changed();
    return id;
  }

  /// Adds the given assets to the capture draft (those already in it are
  /// skipped) and returns the new draft items.
  Future<List<MediaItem>> addDraftAssets(List<int> assetIds) async {
    if (assetIds.isEmpty) return const [];
    final db = await _database;
    final ids = await db.transaction((txn) async {
      final inDraft = {
        for (final r in await txn.query(
          'media',
          columns: ['asset_id'],
          where: 'is_draft = 1',
        ))
          r['asset_id'] as int,
      };
      final now = _now;
      return [
        for (final assetId in assetIds)
          if (inDraft.add(assetId))
            await txn.insert('media', {
              'asset_id': assetId,
              'is_draft': 1,
              'created_at': now,
            }),
      ];
    });
    if (ids.isEmpty) return const [];
    _changed();
    final rows = await db.rawQuery(
      'SELECT $mediaItemColumns FROM media m '
      'JOIN assets a ON a.id = m.asset_id '
      'WHERE m.id IN (${ids.join(',')}) ORDER BY m.created_at, m.id',
    );
    return rows.map(MediaItem.fromRow).toList();
  }

  Future<int?> assetIdOfStoreId(int storeId) async {
    final db = await _database;
    final rows = await db.query(
      'assets',
      columns: ['id'],
      where: 'store_id = ?',
      whereArgs: [storeId],
    );
    return rows.isEmpty ? null : rows.first['id'] as int;
  }

  /// App-owned photos and videos that still have to move into the phone's
  /// gallery (spec 022, one-time move), oldest first.
  Future<List<Asset>> appAssetsToMove() async {
    final db = await _database;
    final rows = await db.query(
      'assets',
      where:
          "source = 'app' AND type IN ('photo', 'video') AND path IS NOT NULL "
          'AND missing_since IS NULL',
      orderBy: 'taken_at, id',
    );
    return rows.map(Asset.fromRow).toList();
  }

  /// Marks an asset whose file is gone as missing (it shows as a Missing
  /// tile in its moments and loses its tags, like a photo deleted from the
  /// gallery). An asset in no moment is removed.
  Future<void> markAssetMissing(int assetId) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete(
        'asset_tags',
        where: 'asset_id = ?',
        whereArgs: [assetId],
      );
      await txn.delete(
        'media',
        where: 'asset_id = ? AND is_draft = 1',
        whereArgs: [assetId],
      );
      final used = await txn.query(
        'media',
        columns: ['moment_id'],
        where: 'asset_id = ?',
        whereArgs: [assetId],
      );
      if (used.isEmpty) {
        await txn.delete('assets', where: 'id = ?', whereArgs: [assetId]);
      } else {
        await txn.update(
          'assets',
          {'missing_since': _now},
          where: 'id = ?',
          whereArgs: [assetId],
        );
        for (final r in used) {
          final m = r['moment_id'] as int?;
          if (m == null) continue;
          await txn.rawUpdate(
            'UPDATE moments SET cover_media_id = NULL WHERE id = ? AND '
            'cover_media_id IN (SELECT id FROM media WHERE asset_id = ?)',
            [m, assetId],
          );
          await _fixCover(txn, m);
        }
      }
      await _deleteUnusedTags(txn);
    });
    _changed();
  }

  /// A gallery item with this file name and size: first an unused one in
  /// [folder] (e.g. `Pictures/moments`) — the copy an interrupted one-time
  /// move already saved — else any one, e.g. the gallery copy of a photo an
  /// old backup brought back (spec 022). Linking to it avoids a second copy.
  Future<GalleryRow?> galleryRowLike({
    required String name,
    required int size,
    required String folder,
  }) async {
    final db = await _database;
    var rows = await db.rawQuery(
      '''
      SELECT a.* FROM assets a
      WHERE a.source = 'gallery' AND a.display_name = ? AND a.size = ?
        AND a.relative_path LIKE ? AND a.missing_since IS NULL
        AND a.store_id IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM media m WHERE m.asset_id = a.id)
        AND NOT EXISTS (SELECT 1 FROM asset_tags t WHERE t.asset_id = a.id)
      LIMIT 1''',
      [name, size, '$folder%'],
    );
    if (rows.isEmpty) {
      rows = await db.rawQuery(
        '''
        SELECT a.* FROM assets a
        WHERE a.source = 'gallery' AND a.display_name = ? AND a.size = ?
          AND a.missing_since IS NULL AND a.store_id IS NOT NULL
        LIMIT 1''',
        [name, size],
      );
    }
    if (rows.isEmpty) return null;
    final r = rows.first;
    return GalleryRow(
      id: r['store_id'] as int,
      type: MediaType.fromName(r['type'] as String),
      takenAt: r['taken_at'] as int,
      modified: r['date_modified'] as int? ?? 0,
      size: r['size'] as int? ?? 0,
      mime: r['mime'] as String?,
      name: r['display_name'] as String?,
      album: r['album'] as String?,
      relativePath: r['relative_path'] as String?,
    );
  }

  /// Turns an app-owned asset into the gallery item [row] it was moved to,
  /// keeping its id, tags and moment items. If the sync already indexed the
  /// same gallery item as a separate asset, that copy's tags and items are
  /// moved over and it is removed.
  Future<void> convertAppAssetToGallery(int assetId, GalleryRow row) async {
    final db = await _database;
    await db.transaction((txn) async {
      final other = await txn.query(
        'assets',
        columns: ['id'],
        where: 'store_id = ? AND id != ?',
        whereArgs: [row.id, assetId],
      );
      for (final o in other) {
        final otherId = o['id'] as int;
        await txn.rawInsert(
          'INSERT OR IGNORE INTO asset_tags (asset_id, tag_id) '
          'SELECT ?, tag_id FROM asset_tags WHERE asset_id = ?',
          [assetId, otherId],
        );
        await txn.rawUpdate(
          'UPDATE OR IGNORE media SET asset_id = ? WHERE asset_id = ?',
          [assetId, otherId],
        );
        await txn.delete('assets', where: 'id = ?', whereArgs: [otherId]);
      }
      await txn.update(
        'assets',
        {
          'source': 'gallery',
          'store_id': row.id,
          'mime': row.mime,
          'display_name': row.name,
          'album': row.album,
          'relative_path': row.relativePath,
          'date_modified': row.modified,
          'size': row.size,
          'path': null,
          'missing_since': null,
        },
        where: 'id = ?',
        whereArgs: [assetId],
      );
      // A merged duplicate's item may have been the cover.
      for (final r in await txn.rawQuery(
        'SELECT DISTINCT moment_id FROM media WHERE asset_id = ? '
        'AND moment_id IS NOT NULL',
        [assetId],
      )) {
        await _fixCover(txn, r['moment_id'] as int);
      }
    });
    _changed();
  }

  // --------------------------------------------------------------- search

  static const _monthNames = [
    'january',
    'february',
    'march',
    'april',
    'may',
    'june',
    'july',
    'august',
    'september',
    'october',
    'november',
    'december',
  ];
  static const recentSearchesKey = 'gallery.recent_searches';
  static const _localTime = "a.taken_at / 1000, 'unixepoch', 'localtime'";

  /// SQL condition + arguments for one search token on asset `a`.
  (String, List<Object?>) _tokenWhere(SearchToken t) => switch (t.kind) {
    SearchKind.tag => (
      'EXISTS (SELECT 1 FROM asset_tags st JOIN tags sg ON sg.id = st.tag_id '
          'WHERE st.asset_id = a.id AND sg.name = ?)',
      [t.value],
    ),
    SearchKind.moment => (
      'EXISTS (SELECT 1 FROM media sm JOIN moments smo ON smo.id = sm.moment_id '
          'WHERE sm.asset_id = a.id AND sm.is_draft = 0 AND smo.id = ? '
          'AND smo.pin_hash IS NULL)',
      [int.tryParse(t.value) ?? -1],
    ),
    SearchKind.album => ('a.album = ?', [t.value]),
    SearchKind.year => ("strftime('%Y', $_localTime) = ?", [t.value]),
    SearchKind.month => (
      "CAST(strftime('%m', $_localTime) AS INTEGER) = ?",
      [int.tryParse(t.value) ?? 0],
    ),
    SearchKind.untagged => (
      'NOT EXISTS (SELECT 1 FROM asset_tags st WHERE st.asset_id = a.id)',
      const [],
    ),
    SearchKind.video => ("a.type = 'video'", const []),
  };

  (String, List<Object?>) _searchWhere(List<SearchToken> tokens) {
    final parts = ["a.source = 'gallery'", 'a.missing_since IS NULL'];
    final args = <Object?>[];
    for (final t in tokens) {
      final (sql, a) = _tokenWhere(t);
      parts.add(sql);
      args.addAll(a);
    }
    return (parts.join(' AND '), args);
  }

  /// Gallery items matching every token (spec 022: each word narrows).
  Future<List<Asset>> searchAssets(
    List<SearchToken> tokens, {
    GalleryOrder order = GalleryOrder.newest,
    int offset = 0,
    int limit = 200,
  }) async {
    final db = await _database;
    final (where, args) = _searchWhere(tokens);
    final dir = order == GalleryOrder.newest ? 'DESC' : 'ASC';
    final rows = await db.rawQuery(
      'SELECT a.*, $_tagCount FROM assets a WHERE $where '
      'ORDER BY a.taken_at $dir, a.id $dir LIMIT ? OFFSET ?',
      [...args, limit, offset],
    );
    return rows.map(Asset.fromRow).toList();
  }

  Future<int> searchCount(List<SearchToken> tokens) async {
    final db = await _database;
    final (where, args) = _searchWhere(tokens);
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM assets a WHERE $where', args),
        ) ??
        0;
  }

  /// Tokens the word being typed could be, with the number of items the
  /// search would show with it (zero-count ones are left out). Up to [perKind]
  /// per kind, in this order: dates (years, months), moments, tags, albums.
  Future<List<SearchSuggestion>> searchSuggestions(
    String word, {
    List<SearchToken> current = const [],
    int perKind = 3,
  }) async {
    final w = word.trim().toLowerCase();
    if (w.isEmpty) return const [];
    final db = await _database;
    final candidates = <SearchToken>[];

    // Years: digits typed so far.
    if (RegExp(r'^\d{1,4}$').hasMatch(w)) {
      final years = await db.rawQuery(
        "SELECT DISTINCT strftime('%Y', $_localTime) AS y FROM assets a "
        "WHERE a.source = 'gallery' AND a.missing_since IS NULL "
        'AND y LIKE ? ORDER BY y DESC',
        ['$w%'],
      );
      for (final r in years) {
        final y = r['y'] as String?;
        if (y != null) candidates.add(SearchToken(SearchKind.year, y, y));
      }
    }
    // Months: at least 3 letters of an English month name.
    if (w.length >= 3 && RegExp(r'^[a-z]+$').hasMatch(w)) {
      for (var i = 0; i < 12; i++) {
        final name = _monthNames[i];
        if (name.startsWith(w)) {
          candidates.add(
            SearchToken(
              SearchKind.month,
              '${i + 1}',
              '${name[0].toUpperCase()}${name.substring(1)}',
            ),
          );
        }
      }
    }
    final like = '${escapeLike(w)}%';
    final wordLike = '% ${escapeLike(w)}%';
    // Moments: a word of the name starts with it; locked moments never show.
    for (final r in await db.rawQuery(
      r"SELECT id, name FROM moments mo WHERE pin_hash IS NULL AND "
      r"(name_key LIKE ? ESCAPE '\' OR name_key LIKE ? ESCAPE '\') "
      'AND EXISTS (SELECT 1 FROM media m JOIN assets a ON a.id = m.asset_id '
      "WHERE m.moment_id = mo.id AND m.is_draft = 0 AND a.source = 'gallery' "
      'AND a.missing_since IS NULL) '
      'ORDER BY moment_date DESC LIMIT 20',
      [like, wordLike],
    )) {
      candidates.add(
        SearchToken(SearchKind.moment, '${r['id']}', r['name'] as String),
      );
    }
    // Tags (normalized like every tag).
    final tagWord = normalizeTag(w);
    if (tagWord.isNotEmpty) {
      for (final r in await db.rawQuery(
        r"SELECT name FROM tags g WHERE name LIKE ? ESCAPE '\' "
        'AND EXISTS (SELECT 1 FROM asset_tags t JOIN assets a '
        "ON a.id = t.asset_id WHERE t.tag_id = g.id AND a.source = 'gallery' "
        'AND a.missing_since IS NULL) '
        'ORDER BY name LIMIT 20',
        ['${escapeLike(tagWord)}%'],
      )) {
        final name = r['name'] as String;
        candidates.add(SearchToken(SearchKind.tag, name, name));
      }
    }
    // Albums.
    for (final r in await db.rawQuery(
      r"SELECT DISTINCT album FROM assets WHERE source = 'gallery' "
      r"AND missing_since IS NULL "
      r"AND album IS NOT NULL AND (lower(album) LIKE ? ESCAPE '\' "
      r"OR lower(album) LIKE ? ESCAPE '\') LIMIT 20",
      [like, wordLike],
    )) {
      final album = r['album'] as String;
      candidates.add(SearchToken(SearchKind.album, album, album));
    }

    final result = <SearchSuggestion>[];
    final perKindCount = <SearchKind, List<SearchSuggestion>>{};
    for (final c in candidates) {
      if (current.contains(c)) continue;
      final n = await searchCount([...current, c]);
      if (n == 0) continue;
      perKindCount.putIfAbsent(c.kind, () => []).add(SearchSuggestion(c, n));
    }
    for (final kind in const [
      SearchKind.year,
      SearchKind.month,
      SearchKind.moment,
      SearchKind.tag,
      SearchKind.album,
    ]) {
      final list = perKindCount[kind] ?? const [];
      final sorted = [...list]..sort(_byCountThenLabel);
      result.addAll(sorted.take(perKind));
    }
    return result;
  }

  /// "Narrow down": tags and moments that appear most often in the current
  /// result, not yet in the search, each with its count. Ones that would not
  /// narrow (every item has them) are left out.
  Future<List<SearchSuggestion>> narrowDown(
    List<SearchToken> tokens, {
    int limit = 6,
  }) async {
    if (tokens.isEmpty) return const [];
    final db = await _database;
    final (where, args) = _searchWhere(tokens);
    final total = await searchCount(tokens);
    final tags = await db.rawQuery(
      'SELECT g.name, COUNT(*) AS n FROM assets a '
      'JOIN asset_tags t ON t.asset_id = a.id JOIN tags g ON g.id = t.tag_id '
      'WHERE $where GROUP BY g.id ORDER BY n DESC, g.name LIMIT 20',
      args,
    );
    final moments = await db.rawQuery(
      'SELECT mo.id, mo.name, COUNT(DISTINCT a.id) AS n FROM assets a '
      'JOIN media m ON m.asset_id = a.id AND m.is_draft = 0 '
      'JOIN moments mo ON mo.id = m.moment_id AND mo.pin_hash IS NULL '
      'WHERE $where GROUP BY mo.id ORDER BY n DESC, mo.name LIMIT 20',
      args,
    );
    final all =
        [
            for (final r in tags)
              SearchSuggestion(
                SearchToken(
                  SearchKind.tag,
                  r['name'] as String,
                  r['name'] as String,
                ),
                r['n'] as int,
              ),
            for (final r in moments)
              SearchSuggestion(
                SearchToken(
                  SearchKind.moment,
                  '${r['id']}',
                  r['name'] as String,
                ),
                r['n'] as int,
              ),
          ].where((s) => !tokens.contains(s.token) && s.count < total).toList()
          ..sort(_byCountThenLabel);
    return all.take(limit).toList();
  }

  static int _byCountThenLabel(SearchSuggestion a, SearchSuggestion b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0 ? byCount : a.token.label.compareTo(b.token.label);
  }

  /// The last searches (newest first, at most 8).
  Future<List<List<SearchToken>>> recentSearches() async {
    final raw = await setting(recentSearchesKey);
    if (raw == null) return const [];
    try {
      return [
        for (final s in jsonDecode(raw) as List)
          [for (final t in s as List) ?SearchToken.fromJson(t)],
      ].where((s) => s.isNotEmpty).toList();
    } on Object {
      return const [];
    }
  }

  Future<void> saveRecentSearch(List<SearchToken> tokens) async {
    if (tokens.isEmpty) return;
    final list = await recentSearches();
    // Tokens combine with AND, so their order does not matter.
    bool same(List<SearchToken> a) =>
        a.length == tokens.length && a.toSet().containsAll(tokens);
    final next = [tokens, ...list.where((s) => !same(s))].take(8).toList();
    await setSetting(
      recentSearchesKey,
      jsonEncode([
        for (final s in next) [for (final t in s) t.toJson()],
      ]),
    );
  }

  /// Items of a moment whose photo was deleted from the gallery.
  Future<int> missingCount(int momentId) async {
    final db = await _database;
    return Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM media m JOIN assets a ON a.id = m.asset_id '
            'WHERE m.moment_id = ? AND a.missing_since IS NOT NULL',
            [momentId],
          ),
        ) ??
        0;
  }

  // --------------------------------------------------------------- backup

  /// Where the app keeps its data (database + media + stickers).
  Future<String> dataDirectory() async {
    await _database;
    return p.dirname(_mediaDir!.path);
  }

  /// Copies the database file for a backup. Callers keep the app from
  /// writing meanwhile (the backup screen blocks the UI).
  Future<void> snapshotDatabase(String targetPath) async {
    final db = await _database;
    try {
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    } on DatabaseException {
      // Not in WAL mode: the file is already complete.
    }
    await File(db.path).copy(targetPath);
  }

  /// Every file the database refers to (spec 020), existing files only.
  /// `media/<id>` entries are app-owned assets (id = asset id, spec 022).
  Future<List<BackupFileRef>> backupFiles() async {
    final db = await _database;
    final refs = <BackupFileRef>[];
    for (final (table, kind, where) in const [
      ('assets', 'media', "source = 'app' AND path IS NOT NULL"),
      ('stickers', 'stickers', null),
      ('voice_notes', 'voice', null),
    ]) {
      final rows = await db.query(table, columns: ['id', 'path'], where: where);
      for (final r in rows) {
        final file = File(r['path'] as String);
        if (!await file.exists()) continue;
        refs.add(
          BackupFileRef(
            kind: kind,
            id: r['id'] as int,
            path: file.path,
            size: await file.length(),
          ),
        );
      }
    }
    return refs;
  }

  /// Number of moments and media items (drafts included).
  Future<(int, int)> dataCounts() async {
    final db = await _database;
    final moments =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM moments'),
        ) ??
        0;
    final items =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM media'),
        ) ??
        0;
    return (moments, items);
  }

  /// When the first moment still on the phone was created (backup reminder).
  Future<DateTime?> firstMomentCreatedAt() async {
    final db = await _database;
    final ms = Sqflite.firstIntValue(
      await db.rawQuery('SELECT MIN(created_at) FROM moments'),
    );
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Brings in the data of a backup (spec 020). [source] is the backup's
  /// database, [stagingDir] holds its files as `media/<id>`, `stickers/<id>`
  /// and `voice/<id>`.
  ///
  /// [source] may be a v8 database (assets + moment items, spec 022) or an
  /// older one (one media row per file); an older one is read as if every
  /// media row were an app-owned asset with the same id. Its Unsorted moment
  /// is dissolved like in the v8 upgrade.
  ///
  /// Merge (default): moments with the same name + date are joined, files with
  /// identical content are kept once, everything else is added. [replace]
  /// first removes all data on the phone. The database changes run in one
  /// transaction; files are moved (and old files deleted) only after it
  /// committed.
  Future<ImportResult> importBackup({
    required Database source,
    required String stagingDir,
    required bool replace,
    void Function(int done, int total)? onProgress,
  }) async {
    final db = await _database;

    Future<List<Map<String, Object?>>> rows(
      String table, {
      String? orderBy,
    }) async {
      try {
        return await source.query(table, orderBy: orderBy);
      } on DatabaseException {
        return const []; // Older backup without this table.
      }
    }

    final v8 = (await source.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'assets'",
    )).isNotEmpty;
    final srcMoments = [
      for (final m in await rows('moments', orderBy: 'id'))
        if ((m['is_unsorted'] ?? 0) == 0) m,
    ];
    final List<Map<String, Object?>> srcAssets;
    final List<Map<String, Object?>> srcItems;
    final List<Map<String, Object?>> srcAssetTags;
    if (v8) {
      srcAssets = await rows('assets', orderBy: 'id');
      srcItems = await rows('media', orderBy: 'moment_id, sort_order, id');
      srcAssetTags = await rows('asset_tags');
    } else {
      final old = await rows('media', orderBy: 'moment_id, sort_order, id');
      srcAssets = [
        for (final m in old)
          {
            'id': m['id'],
            'source': 'app',
            'type': m['type'],
            'display_name': m['original_name'],
            'taken_at': m['captured_at'],
            'path': m['path'],
            'created_at': m['created_at'],
          },
      ];
      srcItems = [
        for (final m in old)
          if (m['moment_id'] != null || (m['is_draft'] ?? 0) == 1)
            {...m, 'asset_id': m['id']},
      ];
      srcAssetTags = [
        for (final mt in await rows('media_tags'))
          {'asset_id': mt['media_id'], 'tag_id': mt['tag_id']},
      ];
    }
    final srcTags = await rows('tags');
    final srcStickers = await rows('stickers', orderBy: 'id');
    final srcVoice = await rows('voice_notes', orderBy: 'id');
    final srcSettings = await rows('settings');

    final total = srcAssets.length + srcStickers.length + srcVoice.length;
    var done = 0;
    void step() => onProgress?.call(++done, total);

    String staged(String kind, Object? id) => p.join(stagingDir, kind, '$id');
    String ext(Object? path) =>
        p.extension((path as String?) ?? '').toLowerCase();
    String newMediaPath(Object? oldPath) =>
        p.join(_mediaDir!.path, '${_now}_${_fileCounter++}${ext(oldPath)}');
    String newStickerPath(Object? oldPath) => p.join(
      _stickerDir!.path,
      '${_now}_${_fileCounter++}${ext(oldPath).isEmpty ? '.png' : ext(oldPath)}',
    );

    final moves = <(String, String)>[];
    final oldFiles = <String>[];
    var addedMoments = 0;
    var addedItems = 0;
    var galleryItems = 0;
    var galleryFound = 0;

    await db.transaction((txn) async {
      final index = _ContentIndex();
      if (replace) {
        for (final (table, where) in const [
          ('assets', "source = 'app' AND path IS NOT NULL"),
          ('stickers', null),
          ('voice_notes', null),
        ]) {
          for (final r in await txn.query(
            table,
            columns: ['path'],
            where: where,
          )) {
            oldFiles.add(r['path'] as String);
          }
        }
        for (final table in const [
          'asset_tags',
          'voice_notes',
          'media',
          'tags',
          'stickers',
          'moments',
        ]) {
          await txn.delete(table);
        }
        // The gallery index is not moments' data: it stays, so restored
        // photos can be linked to it. App files and missing items go.
        await txn.delete(
          'assets',
          where:
              "source = 'app' OR store_id IS NULL OR missing_since IS NOT NULL",
        );
      } else {
        for (final (table, kind, where) in const [
          ('assets', 'media', "source = 'app' AND path IS NOT NULL"),
          ('stickers', 'stickers', null),
          ('voice_notes', 'voice', null),
        ]) {
          for (final r in await txn.query(
            table,
            columns: ['id', 'path'],
            where: where,
          )) {
            await index.add(kind, r['id'] as int, r['path'] as String);
          }
        }
      }

      // Stickers.
      final stickerMap = <int, int>{};
      for (final s in srcStickers) {
        final id = s['id'] as int;
        final from = staged('stickers', id);
        if (await File(from).exists()) {
          final same = await index.find('stickers', from);
          if (same != null) {
            stickerMap[id] = same;
          } else {
            final to = newStickerPath(s['path']);
            moves.add((from, to));
            stickerMap[id] = await txn.insert('stickers', {
              'path': to,
              'created_at': s['created_at'] ?? _now,
            });
          }
        }
        step();
      }

      // Tags (by name).
      final tagMap = <int, int>{};
      for (final t in srcTags) {
        final name = t['name'] as String;
        final found = await txn.query(
          'tags',
          columns: ['id'],
          where: 'name = ?',
          whereArgs: [name],
        );
        tagMap[t['id'] as int] = found.isNotEmpty
            ? found.first['id'] as int
            : await txn.insert('tags', {'name': name});
      }

      // Moments (identity = name + date).
      final momentMap = <int, int>{};
      final joined = <int>{};
      for (final m in srcMoments) {
        final found = await txn.query(
          'moments',
          where: 'name_key = ? AND moment_date = ?',
          whereArgs: [m['name_key'], m['moment_date']],
        );
        if (found.isNotEmpty) {
          final local = found.first;
          final id = local['id'] as int;
          momentMap[m['id'] as int] = id;
          joined.add(id);
          await txn.update(
            'moments',
            {
              if (local['note_color'] == null) 'note_color': m['note_color'],
              // A lock on either side stays: the phone's PIN wins.
              if (local['pin_hash'] == null && m['pin_hash'] != null) ...{
                'pin_hash': m['pin_hash'],
                'pin_salt': m['pin_salt'],
                'lock_fails': m['lock_fails'] ?? 0,
                'lock_first_fail_at': m['lock_first_fail_at'],
                'lock_level': m['lock_level'] ?? 0,
                'lock_until': m['lock_until'],
              },
              'updated_at': _now,
            },
            where: 'id = ?',
            whereArgs: [id],
          );
        } else {
          momentMap[m['id'] as int] = await txn.insert('moments', {
            'name': m['name'],
            'name_key': m['name_key'],
            'moment_date': m['moment_date'],
            'note_color': m['note_color'],
            'pin_hash': m['pin_hash'],
            'pin_salt': m['pin_salt'],
            'lock_fails': m['lock_fails'] ?? 0,
            'lock_first_fail_at': m['lock_first_fail_at'],
            'lock_level': m['lock_level'] ?? 0,
            'lock_until': m['lock_until'],
            'created_at': m['created_at'] ?? _now,
            'updated_at': m['updated_at'] ?? _now,
          });
          addedMoments++;
        }
      }

      // Assets. Gallery items are linked to the same photo in this phone's
      // gallery (spec 022): the same MediaStore id with the same name and
      // size, else the same name + size + date taken, else name + size. Not
      // found → kept as missing with their tags; the next sync links them
      // when the photo shows up (e.g. restored from a cloud backup).
      final assetMap = <int, int>{};
      for (final a in srcAssets) {
        final id = a['id'] as int;
        if (a['source'] == 'gallery') {
          galleryItems++;
          final local = await _matchGalleryAsset(txn, a);
          if (local != null) {
            assetMap[id] = local;
            galleryFound++;
          } else {
            assetMap[id] = await txn.insert('assets', {
              'source': 'gallery',
              'type': a['type'],
              'mime': a['mime'],
              'display_name': a['display_name'],
              'album': a['album'],
              'relative_path': a['relative_path'],
              'taken_at': a['taken_at'] ?? _now,
              'date_modified': a['date_modified'],
              'size': a['size'],
              'missing_since': _now,
              'created_at': a['created_at'] ?? _now,
            });
          }
          step();
          continue;
        }
        final from = staged('media', id);
        if (a['source'] != 'app' || !await File(from).exists()) {
          step();
          continue;
        }
        final same = await index.find('media', from);
        if (same != null) {
          assetMap[id] = same;
        } else {
          final to = newMediaPath(a['path']);
          moves.add((from, to));
          assetMap[id] = await txn.insert('assets', {
            'source': 'app',
            'type': a['type'],
            'mime': a['mime'],
            'display_name': a['display_name'],
            'taken_at': a['taken_at'] ?? _now,
            'size': await File(from).length(),
            'path': to,
            'created_at': a['created_at'] ?? _now,
          });
        }
        step();
      }
      for (final at in srcAssetTags) {
        final assetId = assetMap[at['asset_id']];
        final tagId = tagMap[at['tag_id']];
        if (assetId == null || tagId == null) continue;
        await txn.insert('asset_tags', {
          'asset_id': assetId,
          'tag_id': tagId,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }

      // Moment items (and draft items).
      final mediaMap = <int, int>{};
      final sortOffset = <int, int>{};
      for (final m in srcItems) {
        final assetId = assetMap[m['asset_id']];
        if (assetId == null) continue;
        final srcMoment = m['moment_id'] as int?;
        final momentId = srcMoment == null ? null : momentMap[srcMoment];
        if (srcMoment != null && momentId == null) continue;
        if (momentId != null) {
          final existing = await txn.query(
            'media',
            columns: ['id'],
            where: 'moment_id = ? AND asset_id = ?',
            whereArgs: [momentId, assetId],
          );
          if (existing.isNotEmpty) {
            mediaMap[m['id'] as int] = existing.first['id'] as int;
            continue;
          }
        }
        var sort = (m['sort_order'] as int?) ?? 0;
        if (momentId != null && joined.contains(momentId)) {
          sort += sortOffset[momentId] ??=
              (Sqflite.firstIntValue(
                    await txn.rawQuery(
                      'SELECT MAX(sort_order) FROM media WHERE moment_id = ?',
                      [momentId],
                    ),
                  ) ??
                  -1) +
              1;
        }
        mediaMap[m['id'] as int] = await txn.insert('media', {
          'moment_id': momentId,
          'asset_id': assetId,
          'is_draft': momentId == null ? 1 : 0,
          'sort_order': sort,
          'created_at': m['created_at'] ?? _now,
        });
        addedItems++;
      }

      // Voice notes.
      final voiceMap = <int, int>{};
      for (final v in srcVoice) {
        final id = v['id'] as int;
        final from = staged('voice', id);
        final momentId = momentMap[v['moment_id']];
        if (momentId != null && await File(from).exists()) {
          final same = await index.find('voice', from);
          if (same != null) {
            voiceMap[id] = same;
          } else {
            final to = newMediaPath(v['path']);
            moves.add((from, to));
            voiceMap[id] = await txn.insert('voice_notes', {
              'moment_id': momentId,
              'path': to,
              'duration_ms': v['duration_ms'] ?? 0,
              'waveform': v['waveform'] ?? '[]',
              'created_at': v['created_at'] ?? _now,
            });
          }
        }
        step();
      }

      // Diary pages and covers, with the new ids.
      for (final m in srcMoments) {
        final localId = momentMap[m['id'] as int]!;
        final notes = remapNotesJson(
          m['notes'] as String?,
          media: mediaMap,
          voice: voiceMap,
          stickers: stickerMap,
        );
        final local = (await txn.query(
          'moments',
          columns: ['notes', 'cover_media_id'],
          where: 'id = ?',
          whereArgs: [localId],
        )).first;
        final localNotes = local['notes'] as String?;
        final merged = !joined.contains(localId)
            ? notes
            : (notes == null || notes == localNotes)
            ? localNotes
            : mergeNotesJson(localNotes, notes);
        await txn.update(
          'moments',
          {
            'notes': merged,
            'notes_text': notesPlainText(merged),
            'cover_media_id':
                local['cover_media_id'] ?? mediaMap[m['cover_media_id']],
          },
          where: 'id = ?',
          whereArgs: [localId],
        );
        await _fixCover(txn, localId);
      }

      // Tags of the backup that no restored item uses.
      await _deleteUnusedTags(txn);

      // Preferences the phone does not have yet (not the backup bookkeeping).
      for (final s in srcSettings) {
        final key = s['key'] as String;
        if (key.startsWith('backup.')) continue;
        await txn.insert('settings', {
          'key': key,
          'value': s['value'],
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });

    for (final (from, to) in moves) {
      final file = File(from);
      try {
        await file.rename(to);
      } on FileSystemException {
        await file.copy(to);
        await file.delete();
      }
    }
    for (final path in oldFiles) {
      await _deleteFile(path);
    }
    _changed();
    return ImportResult(
      moments: srcMoments.length,
      items: srcItems.where((m) => m['moment_id'] != null).length,
      addedMoments: addedMoments,
      addedItems: addedItems,
      tags: srcTags.length,
      pages: srcMoments.where((m) => (m['notes'] as String?) != null).length,
      galleryItems: galleryItems,
      galleryFound: galleryFound,
    );
  }

  /// The local gallery asset a backed-up gallery item [a] is, if any.
  Future<int?> _matchGalleryAsset(
    DatabaseExecutor txn,
    Map<String, Object?> a,
  ) async {
    final name = a['display_name'];
    final size = a['size'];
    if (name == null || size == null) return null;
    for (final (where, args) in [
      ('store_id = ?', [a['store_id']]),
      ('taken_at = ?', [a['taken_at']]),
      ('1 = 1', const <Object?>[]),
    ]) {
      if (args.isNotEmpty && args.first == null) continue;
      final rows = await txn.query(
        'assets',
        columns: ['id'],
        where:
            "source = 'gallery' AND store_id IS NOT NULL "
            'AND missing_since IS NULL AND display_name = ? AND size = ? '
            'AND $where',
        whereArgs: [name, size, ...args],
        limit: 1,
      );
      if (rows.isNotEmpty) return rows.first['id'] as int;
    }
    return null;
  }

  /// Links restored items that were missing (no MediaStore id) to gallery
  /// items with the same name and size that a sync has just indexed: their
  /// moment links and tags move onto the gallery item (spec 022).
  Future<int> _relinkRestored(DatabaseExecutor txn) async {
    final pairs = await txn.rawQuery("""
      SELECT r.id AS restored, g.id AS gallery FROM assets r
      JOIN assets g ON g.source = 'gallery' AND g.store_id IS NOT NULL
        AND g.missing_since IS NULL AND g.display_name = r.display_name
        AND g.size = r.size AND g.id != r.id
      WHERE r.source = 'gallery' AND r.store_id IS NULL
        AND r.missing_since IS NOT NULL
      GROUP BY r.id""");
    final moments = <int>{};
    for (final p in pairs) {
      final from = p['restored'] as int;
      final to = p['gallery'] as int;
      await txn.rawInsert(
        'INSERT OR IGNORE INTO asset_tags (asset_id, tag_id) '
        'SELECT ?, tag_id FROM asset_tags WHERE asset_id = ?',
        [to, from],
      );
      for (final r in await txn.query(
        'media',
        columns: ['moment_id'],
        where: 'asset_id = ? AND moment_id IS NOT NULL',
        whereArgs: [from],
      )) {
        moments.add(r['moment_id'] as int);
      }
      await txn.rawUpdate(
        'UPDATE OR IGNORE media SET asset_id = ? WHERE asset_id = ?',
        [to, from],
      );
      // Links that would duplicate one the moment already has: keep the
      // existing one and point diary page / cover at it.
      for (final r in await txn.rawQuery(
        'SELECT d.id AS dup, k.id AS keep, d.moment_id FROM media d '
        'JOIN media k ON k.moment_id = d.moment_id AND k.asset_id = ? '
        'WHERE d.asset_id = ?',
        [to, from],
      )) {
        await txn.rawUpdate(
          'UPDATE moments SET cover_media_id = ? WHERE cover_media_id = ?',
          [r['keep'], r['dup']],
        );
        final notes = await txn.query(
          'moments',
          columns: ['notes'],
          where: 'id = ?',
          whereArgs: [r['moment_id']],
        );
        await txn.update(
          'moments',
          {
            'notes': remapMediaIdsJson(notes.first['notes'] as String?, {
              r['dup'] as int: r['keep'] as int,
            }),
          },
          where: 'id = ?',
          whereArgs: [r['moment_id']],
        );
      }
      await txn.delete('assets', where: 'id = ?', whereArgs: [from]);
    }
    for (final m in moments) {
      await _fixCover(txn, m);
    }
    return pairs.length;
  }
}

/// A file a backup must contain.
class BackupFileRef {
  const BackupFileRef({
    required this.kind,
    required this.id,
    required this.path,
    required this.size,
  });

  /// `media`, `stickers` or `voice` — the entry is named `<kind>/<id>`.
  final String kind;
  final int id;
  final String path;
  final int size;
}

class ImportResult {
  const ImportResult({
    required this.moments,
    required this.items,
    required this.addedMoments,
    required this.addedItems,
    this.tags = 0,
    this.pages = 0,
    this.galleryItems = 0,
    this.galleryFound = 0,
  });

  /// Tags and diary pages in the backup.
  final int tags;
  final int pages;

  /// Photos and videos of the phone's gallery the backup links to, and how
  /// many of them were found on this phone (spec 022).
  final int galleryItems;
  final int galleryFound;

  int get galleryMissing => galleryItems - galleryFound;

  /// Moments and items in the backup.
  final int moments;
  final int items;

  /// Moments and items that were not on the phone yet.
  final int addedMoments;
  final int addedItems;
}

/// Finds local files with the same content (size first, SHA-256 on demand).
class _ContentIndex {
  final _bySize = <String, Map<int, List<(int, String)>>>{};
  final _hashes = <String, Digest>{};

  Future<void> add(String kind, int id, String path) async {
    final file = File(path);
    if (!await file.exists()) return;
    final size = await file.length();
    _bySize.putIfAbsent(kind, () => {}).putIfAbsent(size, () => []).add((
      id,
      path,
    ));
  }

  Future<int?> find(String kind, String path) async {
    final candidates = _bySize[kind]?[await File(path).length()];
    if (candidates == null) return null;
    final hash = await _hash(path);
    for (final (id, other) in candidates) {
      if (await _hash(other) == hash) return id;
    }
    return null;
  }

  Future<Digest> _hash(String path) async =>
      _hashes[path] ??= await sha256.bind(File(path).openRead()).first;
}

/// Rewrites the ids a diary page refers to (photos, voice notes, custom
/// stickers `c:<id>`) after a restore (spec 020). Elements whose photo or
/// voice note is missing are dropped.
String? remapNotesJson(
  String? json, {
  required Map<int, int> media,
  required Map<int, int> voice,
  required Map<int, int> stickers,
}) {
  if (json == null || json.isEmpty) return json;
  final Map<String, Object?> map;
  try {
    map = jsonDecode(json) as Map<String, Object?>;
  } on FormatException {
    return null;
  }
  final out = <Map<String, Object?>>[];
  for (final raw in (map['elements'] as List? ?? const [])) {
    final e = Map<String, Object?>.from(raw as Map);
    final mediaId = e['mediaId'];
    if (mediaId is int) {
      final to = media[mediaId];
      if (to == null) continue;
      e['mediaId'] = to;
    }
    final voiceId = e['voiceId'];
    if (voiceId is int) {
      final to = voice[voiceId];
      if (to == null) continue;
      e['voiceId'] = to;
    }
    final sticker = e['sticker'];
    if (sticker is String && sticker.startsWith('c:')) {
      final to = stickers[int.tryParse(sticker.substring(2))];
      if (to == null) continue;
      e['sticker'] = 'c:$to';
    }
    out.add(e);
  }
  map['elements'] = out;
  return jsonEncode(map);
}

/// Points diary page photo elements at other moment items: every `mediaId`
/// found in [map] is replaced, everything else is kept as it is.
String? remapMediaIdsJson(String? json, Map<int, int> map) {
  if (json == null || json.isEmpty || map.isEmpty) return json;
  final Map<String, Object?> data;
  try {
    data = jsonDecode(json) as Map<String, Object?>;
  } on FormatException {
    return json;
  }
  data['elements'] = [
    for (final raw in (data['elements'] as List? ?? const []))
      {
        ...Map<String, Object?>.from(raw as Map),
        if (map[raw['mediaId']] != null) 'mediaId': map[raw['mediaId']],
      },
  ];
  return jsonEncode(data);
}

/// Appends the diary page elements of [from] below those of [into].
/// Works on the raw JSON so the data layer does not depend on the UI model.
String? mergeNotesJson(String? into, String? from) {
  List<Map<String, Object?>> elements(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final map = jsonDecode(json) as Map<String, Object?>;
      return [
        for (final e in (map['elements'] as List? ?? const []))
          Map<String, Object?>.from(e as Map),
      ];
    } on FormatException {
      return [];
    }
  }

  final a = elements(into);
  final b = elements(from);
  if (b.isEmpty) return into;
  if (a.isEmpty) return from;
  var bottom = 0.0;
  for (final e in a) {
    final y = (e['y'] as num?)?.toDouble() ?? 0;
    final w = (e['w'] as num?)?.toDouble() ?? 0;
    if (y + w > bottom) bottom = y + w;
  }
  var top = double.infinity;
  for (final e in b) {
    final y = (e['y'] as num?)?.toDouble() ?? 0;
    if (y < top) top = y;
  }
  final shift = bottom + 0.2 - top;
  for (final e in b) {
    e['y'] = ((e['y'] as num?)?.toDouble() ?? 0) + shift;
  }
  return jsonEncode({
    'v': 1,
    'elements': [...a, ...b],
  });
}

/// Escapes `%`, `_` and `\` for a LIKE pattern used with `ESCAPE '\'`.
String escapeLike(String s) =>
    s.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');
