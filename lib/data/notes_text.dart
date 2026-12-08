import 'dart:convert';

/// Plain text of a diary page JSON (text elements only, template
/// placeholders excluded). Stored in `moments.notes_text` for search.
/// Works on raw JSON so the data layer does not depend on the UI model.
String? notesPlainText(String? json) {
  if (json == null || json.isEmpty) return null;
  try {
    final map = jsonDecode(json) as Map<String, Object?>;
    final texts = [
      for (final e in (map['elements'] as List? ?? const []))
        if (e is Map && e['type'] == 'text' && e['ph'] != true)
          (e['text'] as String? ?? '').trim(),
    ].where((t) => t.isNotEmpty);
    final joined = texts.join('\n');
    return joined.isEmpty ? null : joined;
  } on FormatException {
    return null;
  }
}
