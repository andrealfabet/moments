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
    final id = await db.insert('media', {
      'type': mediaType.name,
      'path': target,
      'original_name': originalName,
      'captured_at': now,
      'created_at': now,
      'is_draft': 1,
    });
    _changed();
    return MediaItem(
      id: id,
      type: mediaType,
      path: target,
      capturedAt: now,
      originalName: originalName,
    );
  }

  Future<List<MediaItem>> draftItems() async {
    final db = await _database;
    final rows = await db.query(
      'media',
      where: 'is_draft = 1',
      orderBy: 'captured_at, id',
    );
    return rows.map(MediaItem.fromRow).toList();
  }

  Future<void> removeDraftItem(MediaItem item) async {
    final db = await _database;
    await db.delete(
      'media',
      where: 'id = ? AND is_draft = 1',
      whereArgs: [item.id],
    );
    await _deleteFile(item.path);
    _changed();
  }

  Future<void> discardDraft() async {
    final items = await draftItems();
    final db = await _database;
    await db.delete('media', where: 'is_draft = 1');
    for (final item in items) {
      await _deleteFile(item.path);
    }
    _changed();
  }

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
        columns: ['id'],
        where: 'is_draft = 1',
        orderBy: 'captured_at, id',
      );
      var sort = maxSort + 1;
      for (final row in drafts) {
        final mediaId = row['id'] as int;
        await txn.update(
          'media',
          {'moment_id': momentId, 'is_draft': 0, 'sort_order': sort++},
          where: 'id = ?',
          whereArgs: [mediaId],
        );
        for (final tagId in tagIds) {
          await txn.insert('media_tags', {
            'media_id': mediaId,
            'tag_id': tagId,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }

      await txn.rawUpdate(
        '''
        UPDATE moments SET updated_at = ?,
          cover_media_id = COALESCE(cover_media_id,
            (SELECT id FROM media WHERE moment_id = ? AND type = 'photo'
             ORDER BY sort_order LIMIT 1),
            (SELECT id FROM media WHERE moment_id = ? ORDER BY sort_order LIMIT 1))
        WHERE id = ?''',
        [now, momentId, momentId, momentId],
      );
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
        JOIN media_tags mt ON mt.tag_id = t.id
        JOIN media m ON m.id = mt.media_id
        GROUP BY t.id ORDER BY MAX(m.created_at) DESC LIMIT ?''',
        [limit],
      );
      return rows.map((r) => r['name'] as String).toList();
    }
    final rows = await db.rawQuery(
      '''
      SELECT t.name, COUNT(mt.media_id) AS uses,
        CASE WHEN t.name LIKE ? THEN 0 ELSE 1 END AS rank
      FROM tags t LEFT JOIN media_tags mt ON mt.tag_id = t.id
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
      where: q.isEmpty
          ? 'is_unsorted = 0'
          : 'is_unsorted = 0 AND name_key LIKE ?',
      whereArgs: q.isEmpty ? null : ['%$q%'],
      orderBy: 'moment_date DESC, updated_at DESC',
      limit: limit,
    );
    return rows.map(Moment.fromRow).toList();
  }

  // ---------------------------------------------------------------- reads

  /// Moments for the Home list, the Unsorted moment first (spec 021). With
  /// [search], only moments whose name or diary-page text contains it
  /// (case-insensitive, FR-06); Unsorted has neither, so it never matches.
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
        c.path AS cover_path, c.type AS cover_type
      FROM moments mo
      LEFT JOIN media c ON c.id = mo.cover_media_id
      $where
      ORDER BY mo.is_unsorted DESC, mo.moment_date DESC, mo.updated_at DESC''',
      q.isEmpty ? null : [like, like],
    );
    final result = <MomentSummary>[];
    for (final r in rows) {
      final moment = Moment.fromRow(r);
      result.add(
        MomentSummary(
          moment: moment,
          mediaCount: r['media_count'] as int,
          coverPath: r['cover_path'] as String?,
          coverType: r['cover_type'] == null
              ? null
              : MediaType.fromName(r['cover_type'] as String),
          preview: moment.isUnsorted
              ? (await db.query(
                  'media',
                  where: 'moment_id = ?',
                  whereArgs: [moment.id],
                  orderBy: 'sort_order DESC, id DESC',
                  limit: 4,
                )).map(MediaItem.fromRow).toList()
              : const [],
        ),
      );
    }
    return result;
  }

  /// Tags for the Home grid; with [search], only tags containing it.
  Future<List<TagSummary>> tagSummaries({String? search}) async {
    final db = await _database;
    final q = normalizeTag(search ?? '');
    final where = q.isEmpty ? '' : r"WHERE t.name LIKE ? ESCAPE '\'";
    final rows = await db.rawQuery(
      '''
      SELECT t.name, COUNT(m.id) AS media_count,
        (SELECT m2.path FROM media_tags mt2 JOIN media m2 ON m2.id = mt2.media_id
         LEFT JOIN moments lm2 ON lm2.id = m2.moment_id
         WHERE mt2.tag_id = t.id AND m2.is_draft = 0 AND lm2.pin_hash IS NULL
         ORDER BY (m2.type = 'photo') DESC, m2.created_at DESC LIMIT 1) AS cover_path,
        (SELECT m2.type FROM media_tags mt2 JOIN media m2 ON m2.id = mt2.media_id
         LEFT JOIN moments lm2 ON lm2.id = m2.moment_id
         WHERE mt2.tag_id = t.id AND m2.is_draft = 0 AND lm2.pin_hash IS NULL
         ORDER BY (m2.type = 'photo') DESC, m2.created_at DESC LIMIT 1) AS cover_type
      FROM tags t
      JOIN media_tags mt ON mt.tag_id = t.id
      JOIN media m ON m.id = mt.media_id AND m.is_draft = 0
      LEFT JOIN moments lm ON lm.id = m.moment_id
      WHERE lm.pin_hash IS NULL ${where.isEmpty ? '' : 'AND ${where.substring(6)}'}
      GROUP BY t.id
      ORDER BY MAX(m.created_at) DESC''',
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
    final rows = await db.query(
      'media',
      where: 'moment_id = ?',
      whereArgs: [momentId],
      orderBy: 'sort_order, id',
    );
    return rows.map(MediaItem.fromRow).toList();
  }

  Future<List<String>> tagsOfMoment(int momentId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT t.name, COUNT(*) AS uses FROM tags t
      JOIN media_tags mt ON mt.tag_id = t.id
      JOIN media m ON m.id = mt.media_id
      WHERE m.moment_id = ?
      GROUP BY t.id ORDER BY uses DESC, t.name''',
      [momentId],
    );
    return rows.map((r) => r['name'] as String).toList();
  }

  /// All media with [tag], grouped by their moment (newest moment first,
  /// the Unsorted moment last). Media of locked moments are hidden.
  Future<List<MomentGroup>> mediaByTag(String tag) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT m.*, mo.id AS mo_id, mo.name AS mo_name, mo.moment_date AS mo_date,
        mo.created_at AS mo_created, mo.cover_media_id AS mo_cover,
        mo.is_unsorted AS mo_unsorted
      FROM media m
      JOIN media_tags mt ON mt.media_id = m.id
      JOIN tags t ON t.id = mt.tag_id
      JOIN moments mo ON mo.id = m.moment_id
      WHERE t.name = ? AND m.is_draft = 0 AND mo.pin_hash IS NULL
      ORDER BY mo.is_unsorted, mo.moment_date DESC, mo.id, m.sort_order, m.id''',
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
            isUnsorted: r['mo_unsorted'] == 1,
          ),
          items: [],
        ),
      );
      group.items.add(MediaItem.fromRow(r));
    }
    return groups.values.toList();
  }

  /// Tags of every media item in a moment (for the tag filter, spec 016).
  Future<Map<int, Set<String>>> tagsByMediaOfMoment(int momentId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT m.id AS media_id, t.name FROM media m
      JOIN media_tags mt ON mt.media_id = m.id
      JOIN tags t ON t.id = mt.tag_id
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
  /// On [PinOutcome.delete] the moment **and its media** are deleted.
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

  /// Deletes a moment and its diary page but keeps its photos, videos,
  /// files and their tags (spec 021): they move into the Unsorted moment,
  /// which is created the first time and reused after that. A moment without
  /// items is simply deleted. Returns the number of items moved.
  ///
  /// The Unsorted moment itself is deleted with [deleteMoment] instead.
  Future<int> deleteMomentToUnsorted(int momentId) async {
    final voices = await voiceNotesOfMoment(momentId);
    final db = await _database;
    final moved = await db.transaction((txn) async {
      final count =
          Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COUNT(*) FROM media WHERE moment_id = ?',
              [momentId],
            ),
          ) ??
          0;
      if (count > 0) {
        final now = _now;
        final unsortedId = await unsortedMomentId(txn, now);
        final maxSort =
            Sqflite.firstIntValue(
              await txn.rawQuery(
                'SELECT MAX(sort_order) FROM media WHERE moment_id = ?',
                [unsortedId],
              ),
            ) ??
            -1;
        await txn.rawUpdate(
          'UPDATE media SET moment_id = ?, sort_order = sort_order + ? '
          'WHERE moment_id = ?',
          [unsortedId, maxSort + 1, momentId],
        );
        await txn.update(
          'moments',
          {'updated_at': now},
          where: 'id = ?',
          whereArgs: [unsortedId],
        );
      }
      await txn.delete('moments', where: 'id = ?', whereArgs: [momentId]);
      return count;
    });
    for (final v in voices) {
      await _deleteFile(v.path);
    }
    _changed();
    return moved;
  }

  /// Deletes several media items at once (spec 016).
  Future<void> deleteMediaItems(List<MediaItem> items) async {
    for (final item in items) {
      await deleteMedia(item, notify: false);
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
      JOIN media_tags mt ON mt.tag_id = t.id
      WHERE mt.media_id = (SELECT id FROM media WHERE moment_id = ?
                           ORDER BY created_at DESC, id DESC LIMIT 1)
      ORDER BY t.name''',
      [momentId],
    );
    return rows.map((r) => r['name'] as String).toList();
  }

  Future<List<String>> tagsOfMedia(int mediaId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      '''
      SELECT t.name FROM tags t JOIN media_tags mt ON mt.tag_id = t.id
      WHERE mt.media_id = ? ORDER BY t.name''',
      [mediaId],
    );
    return rows.map((r) => r['name'] as String).toList();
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
      await txn.rawUpdate(
        '''
        UPDATE moments SET updated_at = ?,
          cover_media_id = COALESCE(cover_media_id,
            (SELECT id FROM media WHERE moment_id = ? ORDER BY (type = 'photo') DESC, sort_order LIMIT 1))
        WHERE id = ?''',
        [_now, intoId, intoId],
      );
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

  /// Replaces the tags of one media item (min. 1 tag).
  Future<void> setMediaTags(int mediaId, List<String> tags) async {
    final clean = tags.map(normalizeTag).where((t) => t.isNotEmpty).toSet();
    if (clean.isEmpty) throw ArgumentError('At least one tag is required');
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete(
        'media_tags',
        where: 'media_id = ?',
        whereArgs: [mediaId],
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
        await txn.insert('media_tags', {
          'media_id': mediaId,
          'tag_id': row.first['id'],
        });
      }
      await txn.rawDelete(
        'DELETE FROM tags WHERE id NOT IN (SELECT tag_id FROM media_tags)',
      );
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

  Future<void> deleteMedia(MediaItem item, {bool notify = true}) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete('media', where: 'id = ?', whereArgs: [item.id]);
      if (item.momentId != null) {
        await txn.rawUpdate(
          '''
          UPDATE moments SET cover_media_id =
            (SELECT id FROM media WHERE moment_id = ? ORDER BY (type = 'photo') DESC, sort_order LIMIT 1)
          WHERE id = ? AND (cover_media_id = ? OR cover_media_id IS NULL)''',
          [item.momentId, item.momentId, item.id],
        );
      }
      await dropEmptyUnsorted(txn);
      await txn.rawDelete(
        'DELETE FROM tags WHERE id NOT IN (SELECT tag_id FROM media_tags)',
      );
    });
    await _deleteFile(item.path);
    if (notify) _changed();
  }

  /// Deletes a moment with its items, diary page and voice notes; tags no
  /// other item uses go too. Used for the Unsorted moment (spec 021) and the
  /// automatic deletion after too many wrong PINs (spec 015).
  Future<void> deleteMoment(int momentId) async {
    final items = await mediaOfMoment(momentId);
    final voices = await voiceNotesOfMoment(momentId);
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete('moments', where: 'id = ?', whereArgs: [momentId]);
      await txn.rawDelete(
        'DELETE FROM tags WHERE id NOT IN (SELECT tag_id FROM media_tags)',
      );
    });
    for (final item in items) {
      await _deleteFile(item.path);
    }
    for (final v in voices) {
      await _deleteFile(v.path);
    }
    _changed();
  }

  Future<void> _deleteFile(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone; nothing to do.
    }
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
  Future<List<BackupFileRef>> backupFiles() async {
    final db = await _database;
    final refs = <BackupFileRef>[];
    for (final (table, kind) in const [
      ('media', 'media'),
      ('stickers', 'stickers'),
      ('voice_notes', 'voice'),
    ]) {
      final rows = await db.query(table, columns: ['id', 'path']);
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

    final srcMoments = await rows('moments', orderBy: 'id');
    final srcMedia = await rows('media', orderBy: 'moment_id, sort_order, id');
    final srcTags = await rows('tags');
    final srcMediaTags = await rows('media_tags');
    final srcStickers = await rows('stickers', orderBy: 'id');
    final srcVoice = await rows('voice_notes', orderBy: 'id');
    final srcSettings = await rows('settings');

    final total = srcMedia.length + srcStickers.length + srcVoice.length;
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

    await db.transaction((txn) async {
      final index = _ContentIndex();
      if (replace) {
        for (final table in const ['media', 'stickers', 'voice_notes']) {
          for (final r in await txn.query(table, columns: ['path'])) {
            oldFiles.add(r['path'] as String);
          }
        }
        for (final table in const [
          'media_tags',
          'voice_notes',
          'media',
          'tags',
          'stickers',
          'moments',
        ]) {
          await txn.delete(table);
        }
      } else {
        for (final (table, kind) in const [
          ('media', 'media'),
          ('stickers', 'stickers'),
          ('voice_notes', 'voice'),
        ]) {
          for (final r in await txn.query(table, columns: ['id', 'path'])) {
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
            'is_unsorted': m['is_unsorted'] ?? 0,
            'created_at': m['created_at'] ?? _now,
            'updated_at': m['updated_at'] ?? _now,
          });
          addedMoments++;
        }
      }

      // Media.
      final mediaMap = <int, int>{};
      final sortOffset = <int, int>{};
      for (final m in srcMedia) {
        final id = m['id'] as int;
        final from = staged('media', id);
        if (!await File(from).exists()) {
          step();
          continue;
        }
        final same = await index.find('media', from);
        if (same != null) {
          mediaMap[id] = same;
        } else {
          final srcMoment = m['moment_id'] as int?;
          var momentId = srcMoment == null ? null : momentMap[srcMoment];
          if (momentId == null && (m['is_draft'] ?? 0) == 0) {
            // Kept from a deleted moment in a backup made before v7.
            momentId = await unsortedMomentId(txn, _now);
            joined.add(momentId);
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
          final to = newMediaPath(m['path']);
          moves.add((from, to));
          mediaMap[id] = await txn.insert('media', {
            'moment_id': momentId,
            'type': m['type'],
            'path': to,
            'original_name': m['original_name'],
            'captured_at': m['captured_at'] ?? _now,
            'created_at': m['created_at'] ?? _now,
            'is_draft': momentId == null ? (m['is_draft'] ?? 0) : 0,
            'sort_order': sort,
          });
          addedItems++;
        }
        step();
      }
      for (final mt in srcMediaTags) {
        final mediaId = mediaMap[mt['media_id']];
        final tagId = tagMap[mt['tag_id']];
        if (mediaId == null || tagId == null) continue;
        await txn.insert('media_tags', {
          'media_id': mediaId,
          'tag_id': tagId,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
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
      }
      final restored = momentMap.values.toSet().join(',');
      if (restored.isNotEmpty) {
        await txn.rawUpdate(
          '''
          UPDATE moments SET cover_media_id =
            (SELECT id FROM media WHERE moment_id = moments.id
             ORDER BY (type = 'photo') DESC, sort_order LIMIT 1)
          WHERE id IN ($restored) AND (cover_media_id IS NULL
             OR cover_media_id NOT IN (SELECT id FROM media WHERE moment_id = moments.id))''',
        );
      }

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
      items: srcMedia.length,
      addedMoments: addedMoments,
      addedItems: addedItems,
    );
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
  });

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
