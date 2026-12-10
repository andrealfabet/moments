import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/text.dart';
import '../../data/gallery/gallery_migration.dart';
import '../../theme.dart';

bool _moveStarted = false;

/// At app start: when moments still keeps photos or videos in its own folder,
/// shows [GalleryMoveScreen] once per app run (spec 022, one-time move).
Future<void> runGalleryMoveIfNeeded(BuildContext context) async {
  if (_moveStarted) return;
  _moveStarted = true;
  final int pending;
  try {
    pending = await GalleryMigration.instance.pendingCount();
  } on Object {
    return;
  }
  if (pending == 0 || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => GalleryMoveScreen(total: pending),
    ),
  );
}

/// "Moving photos to your gallery" (spec 022): moves moments' own photo and
/// video copies into the phone's gallery. Cannot be closed while it runs;
/// closes itself when done, or on a failure with a message (the move is
/// tried again at the next start).
class GalleryMoveScreen extends StatefulWidget {
  const GalleryMoveScreen({super.key, required this.total});

  /// Items pending when the screen opened (until the first progress report).
  final int total;

  @override
  State<GalleryMoveScreen> createState() => _GalleryMoveScreenState();
}

class _GalleryMoveScreenState extends State<GalleryMoveScreen> {
  int _done = 0;
  late int _total = widget.total;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    var ok = false;
    try {
      ok = await GalleryMigration.instance.run(
        onProgress: (done, total) {
          if (mounted) {
            setState(() {
              _done = done;
              _total = total;
            });
          }
        },
      );
    } on Object {
      ok = false;
    }
    if (!mounted) return;
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      nav.pop();
    } else {
      nav.removeRoute(route);
    }
    if (!ok) {
      showAppMessage(
        'Some photos could not be moved yet. moments tries again next time.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final progress = _total == 0 ? null : _done / _total;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.outline),
                    ),
                    child: Icon(
                      Icons.photo_library_outlined,
                      size: 32,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Moving photos to your gallery',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontFamily: displayFont,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  "moments now keeps your photos and videos in the phone's "
                  'gallery instead of its own folder. This happens once.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 15, height: 1.5),
                ),
                const SizedBox(height: 32),
                Semantics(
                  liveRegion: true,
                  child: Row(
                    children: [
                      Text(
                        '${formatCount(_done)} of ${formatCount(_total)}',
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Album: $movedPhotosFolder',
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: muted, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    color: scheme.primary,
                    backgroundColor: scheme.outline,
                  ),
                ),
                const Spacer(),
                Text(
                  'Each photo is moved, not copied, so storage use does not '
                  'grow. If moments closes, it continues next time — nothing '
                  'is lost.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 13, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
