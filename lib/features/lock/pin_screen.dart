import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/lockout.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';

const _pinLength = 6;
const _emptyDot = Color(0xFFA8A39A);
const _bannerBackground = Color(0xFFFFE1E6);
const _bannerText = Color(0xFF8A1C2B);

enum _PinMode { set, unlock }

/// Full-screen 6-digit PIN pad (spec 015).
///
/// - [PinScreen.set] asks for a new PIN twice and pops it as a `String`.
/// - [PinScreen.unlock] checks the PIN of a locked moment with
///   [MomentsRepository.tryPin] and pops `true` when unlocked, `false` when
///   the moment was deleted after too many wrong PINs. Lockouts survive app
///   restarts because the state is read from the repository on open.
class PinScreen extends StatefulWidget {
  const PinScreen.set({super.key}) : _mode = _PinMode.set, moment = null;

  const PinScreen.unlock({super.key, required Moment this.moment})
    : _mode = _PinMode.unlock;

  final _PinMode _mode;

  /// The locked moment (unlock mode only).
  final Moment? moment;

  /// Route for choosing a new PIN; completes with the PIN or `null`.
  static Route<String> setRoute() =>
      MaterialPageRoute<String>(builder: (_) => const PinScreen.set());

  /// Route for unlocking [moment]; completes with `true` when unlocked,
  /// `false` when deleted, `null` when cancelled.
  static Route<bool> unlockRoute(Moment moment) =>
      MaterialPageRoute<bool>(builder: (_) => PinScreen.unlock(moment: moment));

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen>
    with SingleTickerProviderStateMixin {
  final _repo = MomentsRepository.instance;
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  String _entered = '';

  /// Set mode: the first entry, waiting for confirmation.
  String? _first;
  String? _message;

  /// Unlock mode: lockout state read on open and after each attempt.
  LockoutState _lockout = LockoutState.initial;
  Timer? _ticker;
  bool _busy = false;

  bool get _unlock => widget._mode == _PinMode.unlock;

  bool get _lockedOut => _lockout.isLocked(DateTime.now());

  bool get _enabled => !_busy && !_lockedOut;

  @override
  void initState() {
    super.initState();
    if (_unlock) _loadLockout();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _shake.dispose();
    super.dispose();
  }

  Future<void> _loadLockout() async {
    setState(() => _busy = true);
    final state = await _repo.lockoutState(widget.moment!.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _lockout = state;
    });
    _startTicker();
  }

  /// Ticks once a second while a lockout runs, then re-enables the keypad.
  void _startTicker() {
    _ticker?.cancel();
    if (!_lockedOut) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || !_lockedOut) t.cancel();
      if (mounted) setState(() {});
    });
  }

  void _onDigit(String digit) {
    if (!_enabled || _entered.length >= _pinLength) return;
    setState(() {
      _entered += digit;
      if (_entered.length == 1) _message = null;
    });
    if (_entered.length == _pinLength) _submit(_entered);
  }

  void _onBackspace() {
    if (!_enabled || _entered.isEmpty) return;
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  Future<void> _submit(String pin) async {
    if (!_unlock) {
      if (_first == null) {
        setState(() {
          _first = pin;
          _entered = '';
        });
      } else if (_first == pin) {
        Navigator.of(context).pop(pin);
      } else {
        _fail("PINs don't match. Try again.", restart: true);
      }
      return;
    }

    setState(() => _busy = true);
    // Let the sixth dot paint before the (slow) PIN hash runs.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final moment = widget.moment!;
    final result = await _repo.tryPin(moment.id, pin);
    if (!mounted) return;
    switch (result.outcome) {
      case PinOutcome.unlocked:
        Navigator.of(context).pop(true);
      case PinOutcome.wrong:
        setState(() => _lockout = result.state);
        _fail('Wrong PIN');
      case PinOutcome.lockedOut:
      case PinOutcome.stillLocked:
        setState(() {
          _lockout = result.state;
          _entered = '';
          _message = null;
          _busy = false;
        });
        _shake.forward(from: 0);
        _startTicker();
      case PinOutcome.delete:
        Navigator.of(context).pop(false);
        // Only the moment goes; its photos stay (spec 022).
        showAppMessage(
          '"${moment.name}" was deleted after too many wrong PINs. '
          "Its photos stay in your phone's gallery.",
        );
    }
  }

  void _fail(String message, {bool restart = false}) {
    setState(() {
      _message = message;
      _entered = '';
      _busy = false;
      if (restart) _first = null;
    });
    _shake.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final muted = TextStyle(color: scheme.onSurfaceVariant, fontSize: 15);

    final title = _unlock ? widget.moment!.name : 'Lock moment';
    final subtitle = _unlock
        ? 'Enter PIN'
        : _first == null
        ? 'Choose a 6-digit PIN'
        : 'Enter it again';

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: BackButton(onPressed: () => Navigator.of(context).pop()),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: dark
                              ? AppColors.darkRaised
                              : AppColors.lightSurface,
                          border: dark
                              ? null
                              : Border.all(color: scheme.outline),
                        ),
                        child: Icon(
                          Icons.lock_outline,
                          color: scheme.onSurface,
                          size: 26,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontSize: 26,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: muted,
                        ),
                      ),
                      if (!_unlock) ...[
                        const SizedBox(height: 4),
                        Text(
                          'There is no way to recover a forgotten PIN.\n\n'
                          'The PIN hides this moment inside moments only. '
                          "Its photos and videos stay visible in your phone's "
                          'gallery.',
                          textAlign: TextAlign.center,
                          style: muted.copyWith(fontSize: 13),
                        ),
                      ],
                      const SizedBox(height: 28),
                      _ShakeX(
                        animation: _shake,
                        child: _Dots(
                          filled: _entered.length,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 20),
                      _messageArea(scheme),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: _Keypad(
                enabled: _enabled,
                dark: dark,
                onDigit: _onDigit,
                onBackspace: _onBackspace,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _messageArea(ColorScheme scheme) {
    if (_unlock && _lockedOut) {
      return Semantics(
        liveRegion: true,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: _bannerBackground,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Wrong PIN 3 times. Try again in '
                '${formatCountdown(_lockout.remaining(DateTime.now()))}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _bannerText,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              lockoutExplanation(_lockout.level),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 24),
      child: Semantics(
        liveRegion: true,
        child: Text(
          _message ?? '',
          textAlign: TextAlign.center,
          style: TextStyle(color: scheme.error, fontSize: 14),
        ),
      ),
    );
  }
}

/// `m:ss`, rounded up so the countdown never shows 0:00 while locked.
String formatCountdown(Duration d) {
  final secs = (d.inMilliseconds / 1000).ceil();
  return '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';
}

String _formatLockout(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  if (m == 0) return '$s s';
  return s == 0 ? '$m min' : '$m min $s s';
}

/// What happens next, after [level] lockouts were started (spec 015).
String lockoutExplanation(int level) {
  final next = level < lockoutDurations.length
      ? lockoutDurations.sublist(level)
      : const <Duration>[];
  if (next.isEmpty) {
    return 'One more lockout deletes this moment automatically.';
  }
  final label = next.length == 1 ? 'Next lockout' : 'Next lockouts';
  return '$label: ${next.map(_formatLockout).join(' → ')}. '
      'After the last lockout this moment is deleted automatically.';
}

class _Dots extends StatelessWidget {
  const _Dots({required this.filled, required this.color});

  final int filled;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$filled of $_pinLength digits entered',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < _pinLength; i++)
          Container(
            width: 14,
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < filled ? color : null,
              border: i < filled
                  ? null
                  : Border.all(color: _emptyDot, width: 1.5),
            ),
          ),
      ],
    ),
  );
}

/// Small decaying horizontal shake after a wrong PIN.
class _ShakeX extends AnimatedWidget {
  const _ShakeX({required Animation<double> animation, required this.child})
    : super(listenable: animation);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = (listenable as Animation<double>).value;
    final dx = t == 0 || t == 1
        ? 0.0
        : math.sin(t * math.pi * 6) * 10 * (1 - t);
    return Transform.translate(offset: Offset(dx, 0), child: child);
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.enabled,
    required this.dark,
    required this.onDigit,
    required this.onBackspace,
  });

  final bool enabled;
  final bool dark;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = TextButton.styleFrom(
      backgroundColor: dark ? AppColors.darkRaised : const Color(0xFFF1EFEA),
      foregroundColor: scheme.onSurface,
      disabledBackgroundColor:
          (dark ? AppColors.darkRaised : const Color(0xFFF1EFEA)).withValues(
            alpha: 0.5,
          ),
      disabledForegroundColor: scheme.onSurfaceVariant.withValues(alpha: 0.6),
      minimumSize: const Size.fromHeight(64),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500),
    );

    Widget digit(String d) => TextButton(
      style: style,
      onPressed: enabled ? () => onDigit(d) : null,
      child: Text(d),
    );

    final backspace = TextButton(
      style: style.copyWith(
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      onPressed: enabled ? onBackspace : null,
      child: const Icon(
        Icons.backspace_outlined,
        size: 24,
        semanticLabel: 'Delete last digit',
      ),
    );

    Widget row(List<Widget> keys) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          for (var i = 0; i < keys.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: keys[i]),
          ],
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row([digit('1'), digit('2'), digit('3')]),
        row([digit('4'), digit('5'), digit('6')]),
        row([digit('7'), digit('8'), digit('9')]),
        row([const SizedBox(height: 64), digit('0'), backspace]),
      ],
    );
  }
}
