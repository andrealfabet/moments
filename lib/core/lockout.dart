/// Wrong-PIN lockout rules for locked moments (spec 015, feedback F-20).
///
/// - 3 wrong PINs within 1 minute → a lockout.
/// - Lockouts last 30 s, then 45 s, then 60 s.
/// - When a 4th lockout would start, the moment is deleted automatically.
/// - A correct PIN resets everything.
library;

const lockoutWindow = Duration(minutes: 1);
const lockoutFailsPerWindow = 3;
const lockoutDurations = [
  Duration(seconds: 30),
  Duration(seconds: 45),
  Duration(seconds: 60),
];

class LockoutState {
  const LockoutState({
    this.fails = 0,
    this.firstFailAt,
    this.level = 0,
    this.lockedUntil,
  });

  /// Wrong attempts in the current 1-minute window.
  final int fails;
  final DateTime? firstFailAt;

  /// Number of lockouts already served (0…3).
  final int level;
  final DateTime? lockedUntil;

  static const initial = LockoutState();

  bool isLocked(DateTime now) =>
      lockedUntil != null && now.isBefore(lockedUntil!);

  Duration remaining(DateTime now) =>
      isLocked(now) ? lockedUntil!.difference(now) : Duration.zero;

  /// Lockouts left before the moment is deleted.
  int get lockoutsLeft => lockoutDurations.length - level;
}

enum PinOutcome {
  /// PIN correct: unlocked, state reset.
  unlocked,

  /// PIN wrong, try again.
  wrong,

  /// PIN wrong and a lockout started (see [LockoutState.lockedUntil]).
  lockedOut,

  /// Still inside a lockout; the attempt was not counted.
  stillLocked,

  /// Too many lockouts: the moment must be deleted.
  delete,
}

class PinAttemptResult {
  const PinAttemptResult(this.outcome, this.state);

  final PinOutcome outcome;
  final LockoutState state;
}

/// Pure state transition for one PIN attempt.
PinAttemptResult applyPinAttempt(
  LockoutState state, {
  required bool correct,
  required DateTime now,
}) {
  if (state.isLocked(now)) {
    return PinAttemptResult(PinOutcome.stillLocked, state);
  }
  if (correct) {
    return const PinAttemptResult(PinOutcome.unlocked, LockoutState.initial);
  }
  final windowExpired =
      state.firstFailAt == null ||
      now.difference(state.firstFailAt!) > lockoutWindow;
  final fails = windowExpired ? 1 : state.fails + 1;
  final firstFailAt = windowExpired ? now : state.firstFailAt;
  if (fails < lockoutFailsPerWindow) {
    return PinAttemptResult(
      PinOutcome.wrong,
      LockoutState(fails: fails, firstFailAt: firstFailAt, level: state.level),
    );
  }
  if (state.level >= lockoutDurations.length) {
    return PinAttemptResult(PinOutcome.delete, state);
  }
  return PinAttemptResult(
    PinOutcome.lockedOut,
    LockoutState(
      level: state.level + 1,
      lockedUntil: now.add(lockoutDurations[state.level]),
    ),
  );
}
