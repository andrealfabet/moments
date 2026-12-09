import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/gallery/gallery_capture.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../moment/moment_detail_screen.dart';
import 'capture_screen.dart';

const captureRouteName = 'capture';

/// Where a capture session will be saved.
/// - `null` target (Flow A): tags + moment are asked after capturing.
/// - [CaptureTarget.existing] (5.4): saved into a known moment; tags asked
///   after capturing, pre-filled with the moment's last tags.
/// - [CaptureTarget.newMoment] (Flow B): name, date and tags already known;
///   saved directly when the user taps "Selesai".
class CaptureTarget {
  const CaptureTarget.existing({
    required int this.momentId,
    required this.label,
  }) : newName = null,
       newDate = null,
       tags = null;

  CaptureTarget.newMoment({
    required String this.newName,
    required DateTime this.newDate,
    required List<String> this.tags,
  }) : momentId = null,
       label = momentLabel(newName, toDateKey(newDate));

  final int? momentId;
  final String? newName;
  final DateTime? newDate;
  final List<String>? tags;

  /// "Name — 12 Des 2026"
  final String label;
}

/// Opens the capture screen. With a [target], an existing draft batch must be
/// resolved first (it would otherwise be saved into the target).
Future<void> openCapture(
  BuildContext context, {
  CaptureTarget? target,
  bool replace = false,
}) async {
  if (target != null && !await _resolveExistingDraft(context)) return;
  if (!context.mounted) return;
  final route = MaterialPageRoute<void>(
    settings: const RouteSettings(name: captureRouteName),
    builder: (_) => CaptureScreen(target: target),
  );
  final nav = Navigator.of(context);
  replace ? nav.pushReplacement(route) : nav.push(route);
}

/// Closes every screen of the capture flow, then optionally opens a moment.
void finishCaptureFlow(
  BuildContext context, {
  required String message,
  int? openMomentId,
}) {
  final nav = Navigator.of(context);
  nav.popUntil((r) => r.settings.name == captureRouteName || r.isFirst);
  if (!nav.canPop()) {
    // Capture route not found (should not happen): already at root.
  } else {
    nav.pop();
  }
  if (openMomentId != null) {
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => MomentDetailScreen(momentId: openMomentId),
      ),
    );
  }
  showAppMessage(message);
}

Future<bool> _resolveExistingDraft(BuildContext context) async {
  final repo = MomentsRepository.instance;
  final drafts = await repo.draftItems();
  if (drafts.isEmpty || !context.mounted) return true;
  final choice = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('You have an unsaved draft'),
      content: Text(
        '${itemCount(drafts.length)} from an earlier session. Include them in this moment, or discard them?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, 'cancel'),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, 'discard'),
          child: const Text('Discard'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, 'include'),
          child: const Text('Include'),
        ),
      ],
    ),
  );
  if (choice == 'discard') {
    await repo.discardDraft();
    return true;
  }
  return choice == 'include';
}

/// Android may stop moments while the phone's camera app is open (low
/// memory). The shot is then handed over on the next start; this puts it into
/// the phone's gallery and the draft so the Home draft banner offers it
/// (specs 018, 022). Returns how many items were recovered.
Future<int> recoverLostCaptures() async {
  if (!Platform.isAndroid) return 0;
  final LostDataResponse response;
  try {
    response = await ImagePicker().retrieveLostData();
  } catch (_) {
    return 0;
  }
  if (response.isEmpty) return 0;
  final files = response.files ?? const <XFile>[];
  final type = response.type == RetrieveType.video
      ? MediaType.video
      : MediaType.photo;
  for (final f in files) {
    await captureToGallery(f.path, type);
  }
  return files.length;
}
