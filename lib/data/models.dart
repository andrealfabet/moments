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
    this.isUnsorted = false,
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

  /// The system moment that holds the items of deleted moments (spec 021):
  /// no date, diary page, lock, rename or new media.
  final bool isUnsorted;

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
    isUnsorted: (r['is_unsorted'] as int? ?? 0) == 1,
  );
}

class MediaItem {
  const MediaItem({
    required this.id,
    required this.type,
    required this.path,
    required this.capturedAt,
    this.momentId,
    this.originalName,
  });

  final int id;
  final MediaType type;
  final String path;
  final int capturedAt;
  final int? momentId;
  final String? originalName;

  factory MediaItem.fromRow(Map<String, Object?> r) => MediaItem(
    id: r['id'] as int,
    type: MediaType.fromName(r['type'] as String),
    path: r['path'] as String,
    capturedAt: r['captured_at'] as int,
    momentId: r['moment_id'] as int?,
    originalName: r['original_name'] as String?,
  );
}

/// Row for the "Group by Moment" list.
class MomentSummary {
  const MomentSummary({
    required this.moment,
    required this.mediaCount,
    this.coverPath,
    this.coverType,
    this.preview = const [],
  });

  final Moment moment;
  final int mediaCount;
  final String? coverPath;
  final MediaType? coverType;

  /// Up to 4 latest items, for the Unsorted card in the grid (spec 021).
  final List<MediaItem> preview;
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

/// Media of one moment inside a tag view.
class MomentGroup {
  const MomentGroup({required this.moment, required this.items});

  final Moment moment;
  final List<MediaItem> items;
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
