import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import 'add_to_moment_sheet.dart';
import 'gallery_feed.dart';
import 'tag_many_sheet.dart';

/// Long-press select of the Gallery grids (spec 022): the selected asset
/// ids, in the order they were picked.
class GallerySelection extends ChangeNotifier {
  Set<int>? _ids;

  /// The tile touched last; **Select day** selects its day.
  int? _lastId;

  /// Select mode is on (possibly with nothing selected yet).
  bool get active => _ids != null;

  /// `null` outside select mode.
  Set<int>? get ids => _ids;
  int get count => _ids?.length ?? 0;
  List<int> get list => [...?_ids];

  /// Turns select mode on, with [first] selected when given.
  void start([Asset? first]) {
    _ids ??= <int>{};
    if (first != null) {
      _ids!.add(first.id);
      _lastId = first.id;
    }
    notifyListeners();
  }

  void toggle(Asset asset) {
    final ids = _ids ??= <int>{};
    if (!ids.remove(asset.id)) ids.add(asset.id);
    _lastId = asset.id;
    notifyListeners();
  }

  /// Selects every loaded item of the day of the tile touched last (the
  /// first day when none was touched yet).
  void selectDay(List<GallerySection> sections) {
    if (sections.isEmpty) return;
    final last = _lastId;
    final section = sections.firstWhere(
      (s) => last != null && s.items.any((a) => a.id == last),
      orElse: () => sections.first,
    );
    (_ids ??= <int>{}).addAll(section.items.map((a) => a.id));
    notifyListeners();
  }

  /// Leaves select mode.
  void clear() {
    if (_ids == null) return;
    _ids = null;
    _lastId = null;
    notifyListeners();
  }

  /// Opens the "Tag `<n>` items" sheet for the selection.
  Future<void> tag(BuildContext context) async {
    final ids = list;
    if (ids.isEmpty) return;
    await showTagManySheet(context, ids);
  }

  /// Opens the "Add to moment" sheet for the selection.
  Future<void> addToMoment(BuildContext context) async {
    final ids = list;
    if (ids.isEmpty) return;
    await showAddToMomentSheet(context, ids);
  }
}
