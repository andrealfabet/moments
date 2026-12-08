import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../moment/moment_detail_screen.dart';
import 'pin_screen.dart';

// Lock & PIN flow (spec 015). Public API used by Home, Search, Tag detail and
// Moment detail. Implementation: PIN screens in pin_screen.dart.

/// Asks for a new 6-digit PIN (entered twice) and locks [moment].
/// Returns `true` when the moment is now locked.
Future<bool> lockMoment(BuildContext context, Moment moment) async {
  final pin = await Navigator.of(context).push(PinScreen.setRoute());
  if (pin == null) return false;
  await MomentsRepository.instance.setPin(moment.id, pin);
  showAppMessage('Moment locked');
  return true;
}

/// Asks for the PIN of a locked [moment]. Returns `true` when the correct PIN
/// was entered (or the moment is not locked). Handles lockout waits and the
/// automatic deletion notice (then returns `false`).
Future<bool> unlockMoment(BuildContext context, Moment moment) async {
  if (!moment.locked) return true;
  final unlocked = await Navigator.of(context)
      .push(PinScreen.unlockRoute(moment));
  return unlocked ?? false;
}

/// Verifies the PIN, then removes the lock. Returns `true` when removed.
Future<bool> removeMomentLock(BuildContext context, Moment moment) async {
  if (!await unlockMoment(context, moment)) return false;
  await MomentsRepository.instance.clearPin(moment.id);
  showAppMessage('Lock removed');
  return true;
}

/// Opens the moment detail; asks for the PIN first when the moment is locked.
Future<void> openMoment(BuildContext context, Moment moment) async {
  if (moment.locked && !await unlockMoment(context, moment)) return;
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MomentDetailScreen(momentId: moment.id),
    ),
  );
}
