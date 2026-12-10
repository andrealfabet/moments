/// "1 item" / "3 items".
String itemCount(int n) => n == 1 ? '1 item' : '$n items';

/// "1 moment" / "3 moments".
String momentCount(int n) => n == 1 ? '1 moment' : '$n moments';

/// "1 tag" / "3 tags".
String tagCount(int n) => n == 1 ? '1 tag' : '$n tags';

/// "1 diary page" / "3 diary pages".
String diaryPageCount(int n) => n == 1 ? '1 diary page' : '$n diary pages';

/// "1 element" / "3 elements".
String elementCount(int n) => n == 1 ? '1 element' : '$n elements';

/// "820 KB" / "1.2 GB" (1 KB = 1024 bytes).
String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = unit == 0 || value >= 100 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

/// "1,204" — thousands with commas.
String formatCount(int n) {
  final s = '$n';
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

/// Snackbar after a gallery sync removed items (spec 022), e.g.
/// "2 photos were deleted from your gallery. Tag "sunset" was removed — no
/// other item used it." Photos and videos are both called "photos".
String galleryDeletionMessage(int count, List<String> removedTags) {
  final head = count == 1
      ? '1 photo was deleted from your gallery.'
      : '$count photos were deleted from your gallery.';
  if (removedTags.isEmpty) return head;
  final names = removedTags.map((t) => '"$t"').join(', ');
  return removedTags.length == 1
      ? '$head Tag $names was removed — no other item used it.'
      : '$head Tags $names were removed — no other item used them.';
}
