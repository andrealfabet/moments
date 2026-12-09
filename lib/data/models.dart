import 'dart:convert';

enum MediaType {
  photo,
  video,
  file;

  static MediaType fromName(String name) =>
      MediaType.values.firstWhere((t) => t.name == name, orElse: () => file);

  static MediaType fromPath(String path) {
    final ext = path.toLowerCase().split('.').last;
    const photos = {'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'gif'};
    const videos = {'mp4', 'mov', 'm4v', '3gp', 'webm', 'mkv'};
    if (photos.contains(ext)) return photo;
    if (videos.contains(ext)) return video;
    return file;
  }
}

class Moment {
  const Moment({
    required this.id,
    required this.name,
    required this.dateKey,
    required this.createdAt,
    this.coverMediaId,
    this.notes,
    this.notesText,
    this.noteColor,
    this.locked = false,
  });

  final int id;
  final String name;
  final String dateKey;
  final int createdAt;
  final int? coverMediaId;

  /// Diary page JSON (FR-11), `null` when the page is empty.
  final String? notes;

  /// Plain text of the diary page (search snippets).
  final String? notesText;

  /// Sticky-note color key chosen by the user (`null` = automatic, spec 014).
  final String? noteColor;

  /// Protected by a 6-digit PIN (spec 015). The hash never leaves the
  /// repository.
  final bool locked;

  factory Moment.fromRow(Map<String, Object?> r) => Moment(
    id: r['id'] as int,
    name: r['name'] as String,
    dateKey: r['moment_date'] as String,
    createdAt: r['created_at'] as int,
    coverMediaId: r['cover_media_id'] as int?,
    notes: r['notes'] as String?,
    notesText: r['notes_text'] as String?,
    noteColor: r['note_color'] as String?,
    locked: r['pin_hash'] != null,
  );
}

/// One item in a moment (or the capture draft): a `media` row that points at
/// an asset (spec 022). Read with `mediaItemColumns` (database.dart).
class MediaItem {
  const MediaItem({
    required this.id,
    required this.assetId,
    required this.type,
    required this.path,
    required this.capturedAt,
    this.momentId,
    this.originalName,
    this.storeId,
    this.missing = false,
  });

  /// The `media` row (the item in its moment). Diary pages and covers use it.
  final int id;

  /// The photo/video itself; its tags belong to it.
  final int assetId;
  final MediaType type;

  /// File path of an app-owned asset (empty for gallery assets).
  final String path;
  final int capturedAt;
  final int? momentId;
  final String? originalName;

  /// MediaStore id of a gallery asset.
  final int? storeId;

  /// Deleted from the phone's gallery; shown as a "Missing" tile.
  final bool missing;

  factory MediaItem.fromRow(Map<String, Object?> r) => MediaItem(
    id: r['id'] as int,
    assetId: r['asset_id'] as int,
    type: MediaType.fromName(r['type'] as String),
    path: r['path'] as String? ?? '',
    capturedAt: r['captured_at'] as int,
    momentId: r['moment_id'] as int?,
    originalName: r['original_name'] as String?,
    storeId: r['store_id'] as int?,
    missing: r['missing_since'] != null,
  );
}

/// Row for the "Group by Moment" list.
class MomentSummary {
  const MomentSummary({
    required this.moment,
    required this.mediaCount,
    this.coverPath,
    this.coverType,
  });

  final Moment moment;
  final int mediaCount;
  final String? coverPath;
  final MediaType? coverType;
}

/// Row for the "Group by Tag" list.
class TagSummary {
  const TagSummary({
    required this.name,
    required this.mediaCount,
    this.coverPath,
    this.coverType,
  });

  final String name;
  final int mediaCount;
  final String? coverPath;
  final MediaType? coverType;
}

/// Media of one moment inside a tag view. [moment] is `null` for the last
/// group, "Gallery": items in no visible moment (spec 022).
class MomentGroup {
  const MomentGroup({required this.moment, required this.items});

  final Moment? moment;
  final List<MediaItem> items;
}

/// What one gallery sync removed (spec 022): photos deleted from the
/// phone's gallery and the tags that went with them.
class GalleryDeletion {
  const GalleryDeletion({required this.count, this.removedTags = const []});

  /// Photos and videos that are gone.
  final int count;

  /// Tags deleted because no other item used them, sorted.
  final List<String> removedTags;

  bool get isEmpty => count == 0;
}

/// A custom sticker cut out from a photo (FR-11.4).
class CustomSticker {
  const CustomSticker({required this.id, required this.path});

  final int id;
  final String path;

  factory CustomSticker.fromRow(Map<String, Object?> r) =>
      CustomSticker(id: r['id'] as int, path: r['path'] as String);
}

/// A recorded voice note shown as a playable widget on the diary page.
class VoiceNote {
  const VoiceNote({
    required this.id,
    required this.momentId,
    required this.path,
    required this.duration,
    required this.waveform,
  });

  final int id;
  final int momentId;
  final String path;
  final Duration duration;

  /// Normalized loudness bars (0..1).
  final List<double> waveform;

  factory VoiceNote.fromRow(Map<String, Object?> r) => VoiceNote(
    id: r['id'] as int,
    momentId: r['moment_id'] as int,
    path: r['path'] as String,
    duration: Duration(milliseconds: r['duration_ms'] as int),
    waveform: [
      for (final v in (jsonDecode(r['waveform'] as String) as List))
        (v as num).toDouble(),
    ],
  );
}
