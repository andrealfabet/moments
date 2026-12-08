/// Tag rules (REQUIREMENTS 5.1, Langkah 3):
/// lowercase, only `a-z`, `0-9`, `-`; spaces become `-`;
/// repeated dashes collapse; leading/trailing dashes removed.
String normalizeTag(String input) {
  var s = input.toLowerCase().trim();
  s = s.replaceAll(RegExp(r'\s+'), '-');
  s = s.replaceAll(RegExp(r'[^a-z0-9-]'), '');
  s = s.replaceAll(RegExp(r'-{2,}'), '-');
  s = s.replaceAll(RegExp(r'^-+|-+$'), '');
  return s;
}

/// Same as [normalizeTag] but keeps a trailing dash so the user can keep
/// typing the next word ("liburan " -> "liburan-" -> "liburan-bali").
String normalizeTagWhileTyping(String input) {
  var s = input.toLowerCase();
  s = s.replaceAll(RegExp(r'\s+'), '-');
  s = s.replaceAll(RegExp(r'[^a-z0-9-]'), '');
  s = s.replaceAll(RegExp(r'-{2,}'), '-');
  s = s.replaceAll(RegExp(r'^-+'), '');
  return s;
}
