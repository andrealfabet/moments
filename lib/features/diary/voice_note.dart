import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

import '../../data/models.dart';
import '../../theme.dart';

String formatDuration(Duration d) {
  final m = d.inMinutes.toString().padLeft(1, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Playable voice-note pill on the diary page (FR-11.5).
/// The player is created only when the user taps play (NFR-13).
/// Playback reuses `video_player` (ExoPlayer/AVPlayer) — no extra audio package.
class VoiceNoteView extends StatefulWidget {
  const VoiceNoteView({super.key, required this.note, required this.height});

  final VoiceNote? note;
  final double height;

  @override
  State<VoiceNoteView> createState() => _VoiceNoteViewState();
}

class _VoiceNoteViewState extends State<VoiceNoteView> {
  VideoPlayerController? _player;
  bool _playing = false;
  Duration _position = Duration.zero;

  @override
  void dispose() {
    _player?.removeListener(_tick);
    _player?.dispose();
    super.dispose();
  }

  void _tick() {
    final v = _player!.value;
    final done = v.isInitialized && v.position >= v.duration && !v.isPlaying;
    setState(() {
      _position = v.position;
      _playing = v.isPlaying && !done;
    });
    if (done) {
      _player!.seekTo(Duration.zero);
      _position = Duration.zero;
    }
  }

  Future<void> _toggle() async {
    final note = widget.note;
    if (note == null) return;
    var player = _player;
    if (player == null) {
      player = VideoPlayerController.file(File(note.path));
      _player = player;
      await player.initialize();
      player.addListener(_tick);
    }
    player.value.isPlaying ? await player.pause() : await player.play();
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    final h = widget.height;
    final total = note?.duration ?? Duration.zero;
    final progress = total.inMilliseconds == 0
        ? 0.0
        : (_position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(h / 2),
        border: Border.all(color: const Color(0xFFE2DFD8)),
      ),
      child: Padding(
        padding: EdgeInsets.all(h * 0.14),
        child: Row(
          children: [
            Semantics(
              button: true,
              label: _playing ? 'Pause voice note' : 'Play voice note',
              child: GestureDetector(
                onTap: _toggle,
                child: Container(
                  width: h * 0.72,
                  height: h * 0.72,
                  decoration: const BoxDecoration(
                    color: AppColors.ink,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: h * 0.46,
                  ),
                ),
              ),
            ),
            SizedBox(width: h * 0.22),
            Expanded(
              child: CustomPaint(
                size: Size.infinite,
                painter: WaveformPainter(
                  bars: note?.waveform ?? const [],
                  progress: progress,
                ),
              ),
            ),
            SizedBox(width: h * 0.22),
            Text(
              formatDuration(
                _playing || _position > Duration.zero
                    ? total - _position
                    : total,
              ),
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: h * 0.28,
                color: const Color(0xFF6B6862),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            SizedBox(width: h * 0.12),
          ],
        ),
      ),
    );
  }
}

class WaveformPainter extends CustomPainter {
  const WaveformPainter({
    required this.bars,
    this.progress = 0,
    this.live = false,
  });

  final List<double> bars;
  final double progress;

  /// Live recording: newest bars on the right, fixed bar count.
  final bool live;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) {
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        Paint()
          ..color = const Color(0xFFCFCBC3)
          ..strokeWidth = 2,
      );
      return;
    }
    final n = bars.length;
    final slot = size.width / n;
    final barW = math.max(1.5, slot * 0.55);
    final played = Paint()..color = AppColors.ink;
    final rest = Paint()..color = const Color(0xFFCFCBC3);
    for (var i = 0; i < n; i++) {
      final h = math.max(barW, bars[i].clamp(0.0, 1.0) * size.height);
      final x = i * slot + slot / 2;
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x, size.height / 2),
          width: barW,
          height: h,
        ),
        Radius.circular(barW / 2),
      );
      canvas.drawRRect(r, live || (i + 0.5) / n <= progress ? played : rest);
    }
  }

  @override
  bool shouldRepaint(WaveformPainter old) => true;
}

/// Result of recording: temp file + duration + waveform bars.
class RecordedVoice {
  const RecordedVoice(this.path, this.duration, this.waveform);

  final String path;
  final Duration duration;
  final List<double> waveform;
}

Future<RecordedVoice?> showRecordSheet(BuildContext context) {
  return showModalBottomSheet<RecordedVoice>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    showDragHandle: true,
    builder: (_) => const _RecordSheet(),
  );
}

class _RecordSheet extends StatefulWidget {
  const _RecordSheet();

  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  static const _maxDuration = Duration(minutes: 10);
  static const _barCount = 48;

  final _recorder = AudioRecorder();
  StreamSubscription<Amplitude>? _amp;
  Timer? _timer;
  bool _recording = false;
  String? _error;
  String? _path;
  final Stopwatch _watch = Stopwatch();
  final List<double> _levels = [];

  @override
  void dispose() {
    _amp?.cancel();
    _timer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!await _recorder.hasPermission()) {
      setState(
        () => _error = 'Microphone permission denied. Enable it in Settings.',
      );
      return;
    }
    final dir = await getTemporaryDirectory();
    _path = p.join(
      dir.path,
      'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
    );
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000, // small files, clear speech
        sampleRate: 44100,
        numChannels: 1,
      ),
      path: _path!,
    );
    _watch
      ..reset()
      ..start();
    _amp = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 100))
        .listen((a) => _levels.add(((a.current + 50) / 50).clamp(0.0, 1.0)));
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (_watch.elapsed >= _maxDuration) {
        _stop();
      } else {
        setState(() {});
      }
    });
    setState(() {
      _recording = true;
      _error = null;
    });
  }

  Future<void> _stop() async {
    _timer?.cancel();
    await _amp?.cancel();
    _watch.stop();
    final path = await _recorder.stop();
    if (!mounted) return;
    if (path == null || _watch.elapsed < const Duration(milliseconds: 500)) {
      setState(() => _recording = false);
      return;
    }
    Navigator.pop(
      context,
      RecordedVoice(path, _watch.elapsed, _downsample(_levels)),
    );
  }

  Future<void> _cancel() async {
    if (_recording) {
      await _recorder.cancel();
    }
    if (mounted) Navigator.pop(context);
  }

  static List<double> _downsample(List<double> levels) {
    if (levels.isEmpty) return List.filled(_barCount, 0.1);
    return [
      for (var i = 0; i < _barCount; i++)
        () {
          final from = (i * levels.length / _barCount).floor();
          final to = math.max(
            from + 1,
            ((i + 1) * levels.length / _barCount).floor(),
          );
          final slice = levels.sublist(from, math.min(to, levels.length));
          return slice.isEmpty ? 0.1 : slice.reduce(math.max);
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final live = _levels.length > _barCount
        ? _levels.sublist(_levels.length - _barCount)
        : _levels;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Record voice', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            width: double.infinity,
            child: CustomPaint(
              painter: WaveformPainter(bars: live, live: true),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _error ?? formatDuration(_watch.elapsed),
            style: TextStyle(
              color: _error != null ? scheme.error : scheme.onSurfaceVariant,
              fontSize: _error != null ? 14 : 18,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: _cancel,
                  child: const Text('Cancel'),
                ),
              ),
              Semantics(
                button: true,
                label: _recording ? 'Stop and save' : 'Start recording',
                child: GestureDetector(
                  onTap: _recording ? _stop : _start,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.onSurface, width: 3),
                    ),
                    alignment: Alignment.center,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: _recording ? 26 : 52,
                      height: _recording ? 26 : 52,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(
                          _recording ? 6 : 26,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const Expanded(child: SizedBox()),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _recording
                ? 'Tap to stop and paste'
                : 'Tap to start (max. 10 minutes)',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
