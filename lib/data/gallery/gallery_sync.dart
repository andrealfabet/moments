import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models.dart';
import '../repository.dart';
import 'gallery_channel.dart';
import 'media_source.dart';

/// Keeps the local gallery index in step with the phone's gallery (spec 022).
///
/// The first sync after access is granted reads every photo and video; later
/// syncs read only what changed (MediaStore generation on Android 11+, else
/// the modification date) and compare ids to find deletions. It runs only
/// while the app is open: at start, when the app comes back to the front,
/// and when the gallery reports a change. Android does not wake a closed app,
/// so deletions made meanwhile are found at the next start or resume.
class GallerySync {
  GallerySync(this._repo, this._channel);

  static final GallerySync instance = GallerySync(
    MomentsRepository.instance,
    galleryChannel,
  );

  static const _pageSize = 500;
  static const lastSyncKey = 'gallery.last_sync_at';
  static const lastGenerationKey = 'gallery.last_generation';
  static const lastAccessKey = 'gallery.last_access';

  final MomentsRepository _repo;
  final GalleryChannel _channel;

  /// What the last sync removed; the Home screen shows it once and sets it
  /// back to `null`.
  final ValueNotifier<GalleryDeletion?> lastDeletion = ValueNotifier(null);

  /// The current access, updated by every sync.
  final ValueNotifier<GalleryAccess> access = ValueNotifier(GalleryAccess.none);

  Future<void>? _running;
  bool _again = false;
  StreamSubscription<void>? _changes;
  AppLifecycleListener? _lifecycle;
  Timer? _debounce;

  /// Starts listening to gallery changes and app resume, and syncs now.
  void start() {
    if (_lifecycle != null) return;
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(sync()));
    try {
      _changes = _channel.changes.listen((_) {
        _debounce?.cancel();
        _debounce = Timer(const Duration(seconds: 1), () => sync());
      }, onError: (Object _) {});
    } on Object {
      // No platform channel (tests, other platforms).
    }
    unawaited(sync());
  }

  void stop() {
    _debounce?.cancel();
    _changes?.cancel();
    _changes = null;
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  /// Runs one sync; calls while one runs are folded into one more run.
  Future<void> sync() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    final run = _syncLoop().whenComplete(() => _running = null);
    _running = run;
    return run;
  }

  Future<void> _syncLoop() async {
    do {
      _again = false;
      try {
        await _syncOnce();
      } on Object catch (e) {
        debugPrint('Gallery sync failed: $e');
      }
    } while (_again);
  }

  Future<void> _syncOnce() async {
    final access = await _channel.permissionState();
    this.access.value = access;
    if (access == GalleryAccess.none) return;

    final generation = await _channel.generation();
    // A changed access (e.g. more photos allowed) needs a full scan: newly
    // visible photos keep their old generation and modification date.
    final accessChanged = await _repo.setting(lastAccessKey) != access.name;
    final lastSync = accessChanged
        ? null
        : int.tryParse(await _repo.setting(lastSyncKey) ?? '');
    final lastGeneration = int.tryParse(
      await _repo.setting(lastGenerationKey) ?? '',
    );
    final startedAt = DateTime.now().millisecondsSinceEpoch;

    int? sinceGeneration;
    int? sinceModified;
    if (lastSync != null) {
      if (generation != null && lastGeneration != null) {
        sinceGeneration = lastGeneration;
      } else {
        sinceModified = lastSync ~/ 1000 - 1;
      }
    }

    var afterId = 0;
    while (true) {
      final rows = await _channel.scan(
        afterId: afterId,
        limit: _pageSize,
        sinceGeneration: sinceGeneration,
        sinceModified: sinceModified,
      );
      if (rows.isEmpty) break;
      await _repo.upsertGalleryAssets(rows);
      afterId = rows.last.id;
      if (rows.length < _pageSize) break;
    }

    // With partial access, photos the user did not pick are merely hidden:
    // they must keep their tags.
    if (access == GalleryAccess.full) {
      final deletion = await _repo.applyGalleryDeletions(
        await _channel.allIds(),
      );
      if (!deletion.isEmpty) lastDeletion.value = deletion;
    }

    await _repo.setSetting(lastSyncKey, '$startedAt');
    await _repo.setSetting(lastAccessKey, access.name);
    if (generation != null) {
      await _repo.setSetting(lastGenerationKey, '$generation');
    }
  }
}
