import 'package:intl/intl.dart';

/// Moment dates are stored as `yyyy-MM-dd` strings (no time, no timezone).
String toDateKey(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

DateTime fromDateKey(String key) => DateTime.parse(key);

/// "12 Dec 2026"
String formatMomentDate(String dateKey) =>
    DateFormat('d MMM yyyy', 'en').format(fromDateKey(dateKey));

/// "Bali Trip — 12 Dec 2026"
String momentLabel(String name, String dateKey) =>
    '$name — ${formatMomentDate(dateKey)}';

/// "12 Dec 2026, 16:42" from epoch milliseconds (local time).
String formatTakenAt(int ms) => DateFormat(
  'd MMM yyyy, HH:mm',
  'en',
).format(DateTime.fromMillisecondsSinceEpoch(ms));
