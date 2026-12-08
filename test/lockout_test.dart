import 'package:flutter_test/flutter_test.dart';
import 'package:moments/core/lockout.dart';

void main() {
  final t0 = DateTime(2026, 12, 8, 10);

  PinAttemptResult wrong(LockoutState s, DateTime at) =>
      applyPinAttempt(s, correct: false, now: at);

  test('correct PIN unlocks and resets the state', () {
    final r = applyPinAttempt(
      const LockoutState(fails: 2, level: 2),
      correct: true,
      now: t0,
    );
    expect(r.outcome, PinOutcome.unlocked);
    expect(r.state.fails, 0);
    expect(r.state.level, 0);
  });

  test('3 wrong PINs within a minute start a 30 s lockout', () {
    var s = LockoutState.initial;
    s = wrong(s, t0).state;
    s = wrong(s, t0.add(const Duration(seconds: 10))).state;
    final r = wrong(s, t0.add(const Duration(seconds: 20)));
    expect(r.outcome, PinOutcome.lockedOut);
    expect(r.state.level, 1);
    expect(
      r.state.lockedUntil,
      t0.add(const Duration(seconds: 20)).add(const Duration(seconds: 30)),
    );
  });

  test('wrong PINs spread over more than a minute do not lock', () {
    var s = LockoutState.initial;
    s = wrong(s, t0).state;
    s = wrong(s, t0.add(const Duration(seconds: 30))).state;
    final r = wrong(s, t0.add(const Duration(seconds: 90)));
    expect(r.outcome, PinOutcome.wrong);
    expect(r.state.fails, 1);
  });

  test('attempts during a lockout are not counted', () {
    final s = LockoutState(
      level: 1,
      lockedUntil: t0.add(const Duration(seconds: 30)),
    );
    final r = wrong(s, t0.add(const Duration(seconds: 5)));
    expect(r.outcome, PinOutcome.stillLocked);
    expect(identical(r.state, s), isTrue);
  });

  test('lockouts grow 30 s → 45 s → 60 s, then the moment is deleted', () {
    var s = LockoutState.initial;
    var now = t0;
    final waits = <Duration>[];
    for (var round = 0; round < 3; round++) {
      for (var i = 0; i < 2; i++) {
        s = wrong(s, now).state;
        now = now.add(const Duration(seconds: 1));
      }
      final r = wrong(s, now);
      expect(r.outcome, PinOutcome.lockedOut);
      waits.add(r.state.lockedUntil!.difference(now));
      s = r.state;
      now = r.state.lockedUntil!.add(const Duration(seconds: 1));
    }
    expect(waits, const [
      Duration(seconds: 30),
      Duration(seconds: 45),
      Duration(seconds: 60),
    ]);
    s = wrong(s, now).state;
    s = wrong(s, now.add(const Duration(seconds: 1))).state;
    final last = wrong(s, now.add(const Duration(seconds: 2)));
    expect(last.outcome, PinOutcome.delete);
  });
}
