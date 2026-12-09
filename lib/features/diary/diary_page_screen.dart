import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/gallery/media_source.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../theme.dart';
import 'diary_sheets.dart';
import 'page_elements.dart';
import 'page_export.dart';
import 'page_model.dart';
import 'sticker_cutout_screen.dart';
import 'stickers.dart';
import 'template_sheet.dart';
import 'voice_note.dart';

/// Free-canvas diary page of one moment (FR-11, part a: photos + text).
///
/// - Tap an element to select it; tap empty paper to deselect.
/// - Selected element: drag to move, two fingers to scale/rotate, or the
///   corner handle to scale/rotate with one finger. Page scrolling is paused
///   while something is selected so gestures never fight the scroll.
/// - Every change is pushed to the undo history and autosaved (debounced).
class DiaryPageScreen extends StatefulWidget {
  const DiaryPageScreen({super.key, required this.momentId});

  final int momentId;

  @override
  State<DiaryPageScreen> createState() => _DiaryPageScreenState();
}

class _DiaryPageScreenState extends State<DiaryPageScreen> {
  static const _margin = 16.0;
  static const _maxHistory = 50;

  final _repo = MomentsRepository.instance;
  final _scroll = ScrollController();
  final _pageKey = GlobalKey();
  final _exportKey = GlobalKey();
  double _lastPageHeight = 0;
  bool _exporting = false;

  DiaryPageData _page = DiaryPageData.empty();
  Map<int, MediaItem> _media = {};
  Map<int, String> _customStickers = {};
  List<CustomSticker> _customStickerList = [];
  Map<int, VoiceNote> _voices = {};

  // Draw mode (FR-11.2 coretan): strokes in page pixels until "Selesai".
  bool _drawMode = false;
  final List<DrawStroke> _liveStrokes = [];
  String _penColor = '#141414';
  List<String> _recentColors = defaultRecentColors;
  static const _recentColorsKey = 'diary.recent_colors';
  List<String> _recentStickers = [];
  static const _recentStickersKey = 'diary.recent_stickers';
  int _penWidth = 1;
  static const _penWidths = [0.008, 0.016, 0.032]; // page-width units
  bool _loaded = false;
  String? _selectedId;

  final List<String> _undo = [];
  final List<String> _redo = [];
  String _snapshot = DiaryPageData.empty().toJson();
  Timer? _saveTimer;

  double _pageWidth = 0;
  double _viewportHeight = 0;

  // Gesture state.
  PageElement? _start;
  Offset _startFocal = Offset.zero;
  Offset _handleCenter = Offset.zero;
  Offset _handleStartVector = const Offset(1, 0);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      _saveNow();
    }
    // Undo history ends here: drop recordings no longer on the page.
    if (_loaded) {
      _repo.deleteUnusedVoiceNotes(widget.momentId, {
        for (final e in _page.elements)
          if (e.type == ElementType.voice && e.voiceId != null) e.voiceId!,
      });
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final moment = await _repo.moment(widget.momentId);
    final media = await _repo.mediaOfMoment(widget.momentId);
    final stickers = await _repo.customStickers();
    final voices = await _repo.voiceNotesOfMoment(widget.momentId);
    final recentJson = await _repo.setting(_recentColorsKey);
    final recentStickersJson = await _repo.setting(_recentStickersKey);
    final byId = {for (final m in media) m.id: m};
    final page = DiaryPageData.parse(moment?.notes);
    // Drop photos whose media was deleted.
    page.elements.removeWhere(
      (e) =>
          e.type == ElementType.photo &&
          e.mediaId != null &&
          !byId.containsKey(e.mediaId),
    );
    if (!mounted) return;
    setState(() {
      _media = byId;
      _setCustomStickers(stickers);
      _voices = {for (final v in voices) v.id: v};
      if (recentJson != null) {
        _recentColors = (jsonDecode(recentJson) as List).cast<String>();
      }
      if (recentStickersJson != null) {
        _recentStickers = (jsonDecode(recentStickersJson) as List)
            .cast<String>();
      }
      _page = page;
      _snapshot = page.toJson();
      _loaded = true;
    });
  }

  // ------------------------------------------------------------ history

  PageElement? get _selected {
    for (final e in _page.elements) {
      if (e.id == _selectedId) return e;
    }
    return null;
  }

  /// Records the current state as one undo step and schedules a save.
  void _commit() {
    final next = _page.toJson();
    if (next == _snapshot) {
      setState(() {});
      return;
    }
    _undo.add(_snapshot);
    if (_undo.length > _maxHistory) _undo.removeAt(0);
    _redo.clear();
    _snapshot = next;
    _scheduleSave();
    setState(() {});
  }

  void _restore(String json) {
    _page = DiaryPageData.parse(json);
    _snapshot = json;
    if (_selected == null) _selectedId = null;
    _scheduleSave();
    setState(() {});
  }

  void _undoStep() {
    if (_undo.isEmpty) return;
    _redo.add(_snapshot);
    _restore(_undo.removeLast());
  }

  void _redoStep() {
    if (_redo.isEmpty) return;
    _undo.add(_snapshot);
    _restore(_redo.removeLast());
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _saveNow);
  }

  void _saveNow() {
    _repo.saveNotes(widget.momentId, _page.elements.isEmpty ? null : _snapshot);
  }

  void _setCustomStickers(List<CustomSticker> list) {
    _customStickerList = list;
    _customStickers = {for (final s in list) s.id: s.path};
  }

  // ------------------------------------------------------------ actions

  double get _visibleCenterY {
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    return math.max(
      0.15,
      (offset + _viewportHeight * 0.4 - _margin) / _pageWidth,
    );
  }

  void _select(PageElement? e) => setState(() => _selectedId = e?.id);

  Future<void> _addText() async {
    final e = PageElement(
      id: PageElement.newId(),
      type: ElementType.text,
      x: 0.5,
      y: _visibleCenterY,
      w: 0.8,
    );
    final text = await showTextEditSheet(context, '');
    if (!mounted || text == null || text.trim().isEmpty) return;
    e.text = text.trimRight();
    _page.elements.add(e);
    _selectedId = e.id;
    _commit();
  }

  Future<void> _addPhoto() async {
    final photos = _media.values
        .where((m) => m.type == MediaType.photo && !m.missing)
        .toList();
    final picked = await showPhotoPickSheet(context, photos);
    if (!mounted || picked == null) return;
    final aspect = await imageAspect(mediaItemImage(picked, px: 64));
    if (!mounted) return;
    final e = PageElement(
      id: PageElement.newId(),
      type: ElementType.photo,
      x: 0.5,
      y: _visibleCenterY,
      w: 0.62,
      mediaId: picked.id,
      aspect: aspect,
    );
    _page.elements.add(e);
    _selectedId = e.id;
    _commit();
  }

  Future<void> _addSticker() async {
    final choice = await showStickerSheet(
      context,
      custom: _customStickerList,
      recent: [
        for (final r in _recentStickers)
          if (!r.startsWith('c:') ||
              _customStickers.containsKey(int.tryParse(r.substring(2))))
            r,
      ],
    );
    if (!mounted || choice == null) return;
    String? ref = choice.ref;
    double aspect = 1;
    if (choice.createFromPhoto) {
      final photos = _media.values
          .where((m) => m.type == MediaType.photo && !m.missing)
          .toList();
      final photo = await showPhotoPickSheet(context, photos);
      if (!mounted || photo == null) return;
      final created = await Navigator.of(context).push<CustomSticker>(
        MaterialPageRoute(builder: (_) => StickerCutoutScreen(photo: photo)),
      );
      if (!mounted || created == null) return;
      _setCustomStickers(await _repo.customStickers());
      ref = 'c:${created.id}';
    }
    if (ref == null || !mounted) return;
    _recentStickers = [
      ref,
      ..._recentStickers.where((r) => r != ref),
    ].take(24).toList();
    _repo.setSetting(_recentStickersKey, jsonEncode(_recentStickers));
    if (ref.startsWith('o:')) {
      aspect = 1; // OpenMoji art is square (72x72 viewBox)
    } else if (ref.startsWith('b:')) {
      aspect = builtinStickerById[ref.substring(2)]?.aspect ?? 1;
    } else {
      final path = _customStickers[int.tryParse(ref.substring(2))];
      if (path != null) aspect = await imageAspect(FileImage(File(path)));
    }
    if (!mounted) return;
    final e = PageElement(
      id: PageElement.newId(),
      type: ElementType.sticker,
      x: 0.5,
      y: _visibleCenterY,
      w: aspect < 0.5 ? 0.5 : 0.3,
      sticker: ref,
      aspect: aspect,
    );
    _page.elements.add(e);
    _selectedId = e.id;
    _commit();
  }

  Future<void> _addVoice() async {
    final rec = await showRecordSheet(context);
    if (!mounted || rec == null) return;
    final note = await _repo.addVoiceNote(
      widget.momentId,
      rec.path,
      duration: rec.duration,
      waveform: rec.waveform,
    );
    if (!mounted) return;
    _voices[note.id] = note;
    final e = PageElement(
      id: PageElement.newId(),
      type: ElementType.voice,
      x: 0.5,
      y: _visibleCenterY,
      w: 0.66,
      aspect: voiceAspect,
      voiceId: note.id,
    );
    _page.elements.add(e);
    _selectedId = e.id;
    _commit();
  }

  // ------------------------------------------------------------ drawing

  void _startDrawing() => setState(() {
    _selectedId = null;
    _drawMode = true;
    _liveStrokes.clear();
  });

  void _cancelDrawing() => setState(() {
    _drawMode = false;
    _liveStrokes.clear();
  });

  void _drawStart(Offset p) => setState(
    () => _liveStrokes.add(
      DrawStroke(
        color: _penColor,
        width: _penWidths[_penWidth] * _pageWidth,
        points: [p],
      ),
    ),
  );

  void _drawUpdate(Offset p) {
    final pts = _liveStrokes.last.points;
    if ((p - pts.last).distance < 1.5) return;
    setState(() => pts.add(p));
  }

  /// Turns the live strokes into one movable drawing element.
  void _finishDrawing() {
    if (_liveStrokes.isEmpty) return _cancelDrawing();
    var bounds = Rect.zero;
    var first = true;
    double maxWidth = 0;
    for (final s in _liveStrokes) {
      maxWidth = math.max(maxWidth, s.width);
      for (final p in s.points) {
        final r = Rect.fromCenter(center: p, width: 0, height: 0);
        bounds = first ? r : bounds.expandToInclude(r);
        first = false;
      }
    }
    bounds = bounds.inflate(maxWidth / 2 + 2);
    bounds = Rect.fromCenter(
      center: bounds.center,
      width: math.max(24, bounds.width),
      height: math.max(24, bounds.height),
    );
    final scale = bounds.width;
    final e = PageElement(
      id: PageElement.newId(),
      type: ElementType.drawing,
      x: bounds.center.dx / _pageWidth,
      y: bounds.center.dy / _pageWidth,
      w: bounds.width / _pageWidth,
      aspect: bounds.height / bounds.width,
      strokes: [
        for (final s in _liveStrokes)
          DrawStroke(
            color: s.color,
            width: s.width / scale,
            points: [for (final p in s.points) (p - bounds.topLeft) / scale],
          ),
      ],
    );
    _page.elements.add(e);
    _drawMode = false;
    _liveStrokes.clear();
    _commit();
  }

  Future<void> _editText(PageElement e) async {
    final text = await showTextEditSheet(context, e.placeholder ? '' : e.text);
    if (!mounted || text == null) return;
    if (text.trim().isEmpty) {
      if (!e.placeholder) _delete(e);
    } else {
      e.text = text.trimRight();
      e.placeholder = false;
      _commit();
    }
  }

  /// Fills an empty template photo slot, keeping the slot's shape.
  Future<void> _fillSlot(PageElement e) async {
    final photos = _media.values
        .where((m) => m.type == MediaType.photo && !m.missing)
        .toList();
    final picked = await showPhotoPickSheet(context, photos);
    if (!mounted || picked == null) return;
    e.mediaId = picked.id;
    _selectedId = e.id;
    _commit();
  }

  // ------------------------------------------------------------ templates & export

  Future<void> _addTemplate() async {
    final template = await showTemplateSheet(
      context,
      pageHasContent: _page.elements.isNotEmpty,
    );
    if (!mounted || template == null) return;
    final offset = _page.elements.isEmpty
        ? 0.0
        : contentBottom(_page.elements) + 0.12;
    final added = template.build();
    for (final e in added) {
      e.y += offset;
    }
    _page.elements.addAll(added);
    _selectedId = null;
    _commit();
    if (offset > 0 && _scroll.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        _scroll.animateTo(
          math.min(offset * _pageWidth, _scroll.position.maxScrollExtent),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  Future<void> _export() async {
    if (_page.elements.isEmpty || _exporting) return;
    setState(() {
      _selectedId = null;
      _drawMode = false;
      _exporting = true;
    });
    // Let the frame without selection handles paint first.
    await WidgetsBinding.instance.endOfFrame;
    try {
      final boundary =
          _exportKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final moment = await _repo.moment(widget.momentId);
      final safeName = (moment?.name ?? 'page')
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-+|-+$'), '');
      final file = await renderPagePng(
        boundary,
        pageWidth: _pageWidth,
        pageHeight: _lastPageHeight,
        fileName: 'moments-${safeName.isEmpty ? 'page' : safeName}.png',
      );
      if (mounted) await showExportSheet(context, file);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not export the page.')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _delete(PageElement e) {
    _page.elements.remove(e);
    _selectedId = null;
    _commit();
  }

  void _duplicate(PageElement e) {
    final copy = e.copyWith(
      id: PageElement.newId(),
      x: e.x + 0.04,
      y: e.y + 0.04,
    );
    _page.elements.insert(_page.elements.indexOf(e) + 1, copy);
    _selectedId = copy.id;
    _commit();
  }

  void _toFront(PageElement e) {
    _page.elements
      ..remove(e)
      ..add(e);
    _commit();
  }

  void _toBack(PageElement e) {
    _page.elements
      ..remove(e)
      ..insert(0, e);
    _commit();
  }

  void _cycleSize(PageElement e) {
    final i = fontSizePresets.indexWhere((s) => s > e.fontSize + 0.001);
    e.fontSize = fontSizePresets[i == -1 ? 0 : i];
    _commit();
  }

  void _cycleAlign(PageElement e) {
    e.align = switch (e.align) {
      TextAlign.left => TextAlign.center,
      TextAlign.center => TextAlign.right,
      _ => TextAlign.left,
    };
    _commit();
  }

  /// Remembers [hex] as the most recent color (text and pen share it).
  void _useColor(String hex) {
    _recentColors = pushRecentColor(_recentColors, hex);
    _repo.setSetting(_recentColorsKey, jsonEncode(_recentColors));
  }

  Future<void> _pickColor(PageElement e) async {
    final color = await showColorSheet(
      context,
      current: e.color,
      recent: _recentColors,
    );
    if (color == null) return;
    e.color = color;
    _useColor(color);
    _commit();
  }

  Future<void> _pickPenColor() async {
    final color = await showColorSheet(
      context,
      current: _penColor,
      recent: _recentColors,
    );
    if (color == null || !mounted) return;
    _useColor(color);
    setState(() => _penColor = color);
  }

  /// Flips a sticker or drawing horizontally.
  void _mirror(PageElement e) {
    e.flipX = !e.flipX;
    _commit();
  }

  /// Adds a flipped copy right next to the item (left if there is no room).
  void _mirrorCopy(PageElement e) {
    final gap = e.w * 1.05;
    final x = e.x + gap <= 1.0 ? e.x + gap : e.x - gap;
    final copy = e.copyWith(id: PageElement.newId(), x: x.clamp(0.0, 1.0))
      ..flipX = !e.flipX;
    _page.elements.insert(_page.elements.indexOf(e) + 1, copy);
    _selectedId = copy.id;
    _commit();
  }

  // ------------------------------------------------------------ gestures

  int _gesturePointers = 0;

  void _gestureStart(PageElement e, ScaleStartDetails d) {
    _start = PageElement.fromJson(e.toJson());
    _startFocal = d.focalPoint;
    _gesturePointers = d.pointerCount;
  }

  /// Gesture on the selected item. With [move] (gesture started on the item)
  /// dragging moves it; page-wide gestures (spec 012) only rotate and scale
  /// with two fingers, so a tiny sticker can be turned from anywhere.
  void _gestureUpdate(PageElement e, ScaleUpdateDetails d, {bool move = true}) {
    if (d.pointerCount != _gesturePointers) {
      // A finger was added or lifted: the recognizer re-baselines scale and
      // rotation, so take a new snapshot instead of jumping.
      _start = PageElement.fromJson(e.toJson());
      _startFocal = d.focalPoint;
      _gesturePointers = d.pointerCount;
      return;
    }
    final s = _start;
    if (s == null) return;
    if (move) {
      final delta = (d.focalPoint - _startFocal) / _pageWidth;
      e.x = (s.x + delta.dx).clamp(0.0, 1.0);
      e.y = math.max(0, s.y + delta.dy);
    }
    if (d.pointerCount >= 2) {
      _applyScale(e, s, d.scale);
      e.rotation = _snapRotation(s.rotation + d.rotation);
    }
    setState(() {});
  }

  void _handleStart(PageElement e, DragStartDetails d) {
    _start = PageElement.fromJson(e.toJson());
    final box = _pageKey.currentContext!.findRenderObject()! as RenderBox;
    _handleCenter = box.localToGlobal(
      Offset(e.x * _pageWidth, e.y * _pageWidth),
    );
    _handleStartVector = d.globalPosition - _handleCenter;
  }

  void _handleUpdate(PageElement e, DragUpdateDetails d) {
    final s = _start;
    if (s == null || _handleStartVector.distance < 1) return;
    final v = d.globalPosition - _handleCenter;
    _applyScale(e, s, v.distance / _handleStartVector.distance);
    e.rotation = _snapRotation(
      s.rotation + v.direction - _handleStartVector.direction,
    );
    setState(() {});
  }

  void _applyScale(PageElement e, PageElement start, double factor) {
    e.w = (start.w * factor).clamp(0.12, 1.6);
    e.fontSize = start.fontSize * (e.w / start.w);
  }

  /// Snaps to straight angles within ±3°.
  double _snapRotation(double r) {
    const snap = 3 * math.pi / 180;
    final quarter = (r / (math.pi / 2)).roundToDouble() * (math.pi / 2);
    return (r - quarter).abs() < snap ? quarter : r;
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: dark ? AppColors.darkBackground : AppColors.lightDesk,
      appBar: AppBar(
        backgroundColor: dark ? AppColors.darkBackground : AppColors.lightDesk,
        title: const Text('Diary page'),
        actions: [
          IconButton(
            tooltip: 'Export image',
            onPressed: _page.elements.isEmpty || _exporting ? null : _export,
            icon: const Icon(Icons.ios_share),
          ),
          IconButton(
            tooltip: 'Undo',
            onPressed: _undo.isEmpty ? null : _undoStep,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: _redo.isEmpty ? null : _redoStep,
            icon: const Icon(Icons.redo),
          ),
        ],
      ),
      body: !_loaded
          ? const SizedBox.shrink()
          : Column(
              children: [
                Expanded(child: _buildCanvas()),
                if (_drawMode)
                  _DrawToolbar(
                    color: _penColor,
                    recent: _recentColors,
                    onMoreColors: _pickPenColor,
                    widthIndex: _penWidth,
                    canUndo: _liveStrokes.isNotEmpty,
                    onColor: (c) => setState(() => _penColor = c),
                    onWidth: () => setState(
                      () => _penWidth = (_penWidth + 1) % _penWidths.length,
                    ),
                    onUndoStroke: () =>
                        setState(() => _liveStrokes.removeLast()),
                    onCancel: _cancelDrawing,
                    onDone: _finishDrawing,
                  )
                else
                  _Toolbar(
                    selected: _selected,
                    onAddPhoto: _addPhoto,
                    onAddText: _addText,
                    onAddSticker: _addSticker,
                    onStartDraw: _startDrawing,
                    onAddVoice: _addVoice,
                    onTemplate: _addTemplate,
                    onEditText: _editText,
                    onCycleSize: _cycleSize,
                    onPickColor: _pickColor,
                    onToggleBold: (e) {
                      e.bold = !e.bold;
                      _commit();
                    },
                    onCycleAlign: _cycleAlign,
                    onToggleFont: (e) {
                      e.font = e.font == PageFont.sans
                          ? PageFont.display
                          : PageFont.sans;
                      _commit();
                    },
                    onReplacePhoto: _fillSlot,
                    onToggleFrame: (e) {
                      e.frame = !e.frame;
                      _commit();
                    },
                    onFront: _toFront,
                    onBack: _toBack,
                    onDuplicate: _duplicate,
                    onMirror: _mirror,
                    onMirrorCopy: _mirrorCopy,
                    onDelete: _delete,
                    onDone: () => _select(null),
                  ),
              ],
            ),
    );
  }

  Widget _buildCanvas() {
    return LayoutBuilder(
      builder: (context, constraints) {
        _pageWidth = constraints.maxWidth - _margin * 2;
        _viewportHeight = constraints.maxHeight;
        final w = _pageWidth;
        final minHeight = math.max(
          w * 1.4,
          constraints.maxHeight - _margin * 2,
        );
        final height = pageHeight(_page.elements, w, minHeight);
        _lastPageHeight = height;
        final selected = _selected;

        return SingleChildScrollView(
          controller: _scroll,
          physics: selected == null && !_drawMode
              ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(_margin),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _select(null),
            onScaleStart: selected == null || _drawMode
                ? null
                : (d) => _gestureStart(selected, d),
            onScaleUpdate: selected == null || _drawMode
                ? null
                : (d) => _gestureUpdate(selected, d, move: false),
            onScaleEnd: selected == null || _drawMode ? null : (_) => _commit(),
            child: RepaintBoundary(
              key: _exportKey,
              child: Container(
                key: _pageKey,
                width: w,
                height: height,
                decoration: const BoxDecoration(
                  color: pagePaper,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x1F000000),
                      blurRadius: 10,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: ClipRect(
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (final e in _page.elements) _buildElement(e, w),
                          ],
                        ),
                      ),
                    ),
                    if (_page.elements.isEmpty && !_drawMode)
                      Positioned.fill(
                        child: _EmptyPageHint(onTemplate: _addTemplate),
                      ),
                    if (selected != null) ..._buildSelection(selected, w),
                    if (_drawMode)
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (d) => _drawStart(d.localPosition),
                          onPanUpdate: (d) => _drawUpdate(d.localPosition),
                          child: CustomPaint(
                            painter: DrawingPainter(
                              _liveStrokes,
                              scaleToWidth: false,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildElement(PageElement e, double w) {
    final size = elementSize(e, w);
    final isSelected = e.id == _selectedId;
    return Positioned(
      left: e.x * w - size.width / 2,
      top: e.y * w - size.height / 2,
      width: size.width,
      height: size.height,
      child: Transform.rotate(
        angle: e.rotation,
        child: Semantics(
          button: true,
          label: switch (e.type) {
            ElementType.text => 'Text: ${e.text}',
            ElementType.photo => 'Photo',
            ElementType.sticker => 'Sticker',
            ElementType.drawing => 'Drawing',
            ElementType.voice => 'Voice note',
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (e.type == ElementType.photo && e.mediaId == null) {
                _fillSlot(e);
              } else if (e.type == ElementType.text &&
                  (isSelected || e.placeholder)) {
                _editText(e);
              } else {
                _select(e);
              }
            },
            onScaleStart: isSelected ? (d) => _gestureStart(e, d) : null,
            onScaleUpdate: isSelected ? (d) => _gestureUpdate(e, d) : null,
            onScaleEnd: isSelected ? (_) => _commit() : null,
            child: Transform.flip(
              flipX: e.flipX,
              child: PageElementView(
                element: e,
                pageWidth: w,
                size: size,
                media: e.mediaId == null ? null : _media[e.mediaId],
                customStickerPaths: _customStickers,
                voiceNotes: _voices,
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSelection(PageElement e, double w) {
    final size = elementSize(e, w);
    const pad = 6.0;
    final center = Offset(e.x * w, e.y * w);
    final corner =
        center +
        _rotate(
          Offset(size.width / 2 + pad, size.height / 2 + pad),
          e.rotation,
        );
    return [
      Positioned(
        left: center.dx - size.width / 2 - pad,
        top: center.dy - size.height / 2 - pad,
        width: size.width + pad * 2,
        height: size.height + pad * 2,
        child: IgnorePointer(
          child: Transform.rotate(
            angle: e.rotation,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.accent, width: 1.5),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: corner.dx - 22,
        top: corner.dy - 22,
        width: 44,
        height: 44,
        child: Semantics(
          label: 'Resize and rotate',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) => _handleStart(e, d),
            onPanUpdate: (d) => _handleUpdate(e, d),
            onPanEnd: (_) => _commit(),
            child: Center(
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.accent, width: 2),
                ),
                child: const Icon(
                  Icons.open_in_full,
                  size: 14,
                  color: AppColors.accent,
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }

  static Offset _rotate(Offset o, double angle) {
    final c = math.cos(angle), s = math.sin(angle);
    return Offset(o.dx * c - o.dy * s, o.dx * s + o.dy * c);
  }
}

class _EmptyPageHint extends StatelessWidget {
  const _EmptyPageHint({required this.onTemplate});

  final VoidCallback onTemplate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Empty page.\nPaste a photo or write something from below,\nor start from a template.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF8A867E), height: 1.5),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onTemplate,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.ink,
                side: const BorderSide(color: Color(0xFFCFCBC3)),
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.dashboard_outlined, size: 20),
              label: const Text('Choose template'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.selected,
    required this.onAddPhoto,
    required this.onAddText,
    required this.onAddSticker,
    required this.onStartDraw,
    required this.onAddVoice,
    required this.onTemplate,
    required this.onEditText,
    required this.onCycleSize,
    required this.onPickColor,
    required this.onToggleBold,
    required this.onCycleAlign,
    required this.onToggleFont,
    required this.onReplacePhoto,
    required this.onToggleFrame,
    required this.onFront,
    required this.onBack,
    required this.onDuplicate,
    required this.onMirror,
    required this.onMirrorCopy,
    required this.onDelete,
    required this.onDone,
  });

  final PageElement? selected;
  final VoidCallback onAddPhoto;
  final VoidCallback onAddText;
  final VoidCallback onAddSticker;
  final VoidCallback onStartDraw;
  final VoidCallback onAddVoice;
  final VoidCallback onTemplate;
  final ValueChanged<PageElement> onEditText;
  final ValueChanged<PageElement> onCycleSize;
  final ValueChanged<PageElement> onPickColor;
  final ValueChanged<PageElement> onToggleBold;
  final ValueChanged<PageElement> onCycleAlign;
  final ValueChanged<PageElement> onToggleFont;
  final ValueChanged<PageElement> onReplacePhoto;
  final ValueChanged<PageElement> onToggleFrame;
  final ValueChanged<PageElement> onFront;
  final ValueChanged<PageElement> onBack;
  final ValueChanged<PageElement> onDuplicate;
  final ValueChanged<PageElement> onMirror;
  final ValueChanged<PageElement> onMirrorCopy;
  final ValueChanged<PageElement> onDelete;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final e = selected;
    final List<Widget> buttons;
    if (e == null) {
      buttons = [
        _ToolButton(
          icon: Icons.add_photo_alternate_outlined,
          label: 'Photo',
          onTap: onAddPhoto,
        ),
        _ToolButton(icon: Icons.title, label: 'Text', onTap: onAddText),
        _ToolButton(
          icon: Icons.emoji_nature_outlined,
          label: 'Sticker',
          onTap: onAddSticker,
        ),
        _ToolButton(icon: Icons.gesture, label: 'Draw', onTap: onStartDraw),
        _ToolButton(icon: Icons.mic_none, label: 'Voice', onTap: onAddVoice),
        _ToolButton(
          icon: Icons.dashboard_outlined,
          label: 'Template',
          onTap: onTemplate,
        ),
      ];
    } else {
      final alignIcon = switch (e.align) {
        TextAlign.center => Icons.format_align_center,
        TextAlign.right => Icons.format_align_right,
        _ => Icons.format_align_left,
      };
      buttons = [
        _ToolButton(icon: Icons.check, label: 'Done', onTap: onDone),
        if (e.type == ElementType.text) ...[
          _ToolButton(
            icon: Icons.edit_outlined,
            label: 'Edit',
            onTap: () => onEditText(e),
          ),
          _ToolButton(
            icon: Icons.format_size,
            label: 'Size',
            onTap: () => onCycleSize(e),
          ),
          _ToolButton(
            icon: Icons.palette_outlined,
            label: 'Color',
            onTap: () => onPickColor(e),
          ),
          _ToolButton(
            icon: Icons.format_bold,
            label: 'Bold',
            active: e.bold,
            onTap: () => onToggleBold(e),
          ),
          _ToolButton(
            icon: alignIcon,
            label: 'Align',
            onTap: () => onCycleAlign(e),
          ),
          _ToolButton(
            icon: Icons.font_download_outlined,
            label: e.font.label,
            onTap: () => onToggleFont(e),
          ),
        ],
        if (e.type == ElementType.photo)
          _ToolButton(
            icon: Icons.photo_library_outlined,
            label: 'Replace photo',
            onTap: () => onReplacePhoto(e),
          ),
        if (e.type == ElementType.photo)
          _ToolButton(
            icon: Icons.crop_square,
            label: 'Frame',
            active: e.frame,
            onTap: () => onToggleFrame(e),
          ),
        if (e.type == ElementType.sticker || e.type == ElementType.drawing) ...[
          _ToolButton(
            icon: Icons.flip,
            label: 'Mirror',
            active: e.flipX,
            onTap: () => onMirror(e),
          ),
          _ToolButton(
            icon: Icons.compare,
            label: 'Mirror copy',
            onTap: () => onMirrorCopy(e),
          ),
        ],
        _ToolButton(
          icon: Icons.flip_to_front,
          label: 'Front',
          onTap: () => onFront(e),
        ),
        _ToolButton(
          icon: Icons.flip_to_back,
          label: 'Back',
          onTap: () => onBack(e),
        ),
        _ToolButton(
          icon: Icons.copy_outlined,
          label: 'Duplicate',
          onTap: () => onDuplicate(e),
        ),
        _ToolButton(
          icon: Icons.delete_outline,
          label: 'Delete',
          onTap: () => onDelete(e),
        ),
      ];
    }
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Container(
          height: 72,
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: scheme.outline)),
          ),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: buttons,
          ),
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = active ? AppColors.accent : scheme.onSurface;
    return Semantics(
      button: true,
      selected: active,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 68,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawToolbar extends StatelessWidget {
  const _DrawToolbar({
    required this.color,
    required this.recent,
    required this.onMoreColors,
    required this.widthIndex,
    required this.canUndo,
    required this.onColor,
    required this.onWidth,
    required this.onUndoStroke,
    required this.onCancel,
    required this.onDone,
  });

  final String color;

  /// Most recent colors (spec 012); the rainbow button opens the palette.
  final List<String> recent;
  final VoidCallback onMoreColors;
  final int widthIndex;
  final bool canUndo;
  final ValueChanged<String> onColor;
  final VoidCallback onWidth;
  final VoidCallback onUndoStroke;
  final VoidCallback onCancel;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const widthLabels = ['Thin', 'Medium', 'Thick'];
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: scheme.outline)),
          ),
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final hex in recent)
                      Semantics(
                        button: true,
                        selected: colorFromKey(hex) == colorFromKey(color),
                        label: 'Pen color $hex',
                        child: GestureDetector(
                          onTap: () => onColor(hex),
                          child: Container(
                            width: 40,
                            alignment: Alignment.center,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: colorFromKey(hex),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color:
                                      colorFromKey(hex) == colorFromKey(color)
                                      ? scheme.onSurface
                                      : const Color(0x33000000),
                                  width:
                                      colorFromKey(hex) == colorFromKey(color)
                                      ? 3
                                      : 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 10,
                      ),
                      color: scheme.outline,
                    ),
                    Semantics(
                      button: true,
                      label: 'More colors',
                      child: GestureDetector(
                        onTap: onMoreColors,
                        child: Container(
                          width: 44,
                          alignment: Alignment.center,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: SweepGradient(
                                colors: [
                                  Color(0xFFE53935),
                                  Color(0xFFFDD835),
                                  Color(0xFF43A047),
                                  Color(0xFF1E88E5),
                                  Color(0xFF7E57C2),
                                  Color(0xFFE53935),
                                ],
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.add,
                                size: 12,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 64,
                child: Row(
                  children: [
                    _ToolButton(
                      icon: Icons.close,
                      label: 'Cancel',
                      onTap: onCancel,
                    ),
                    _ToolButton(
                      icon: Icons.line_weight,
                      label: widthLabels[widthIndex],
                      onTap: onWidth,
                    ),
                    if (canUndo)
                      _ToolButton(
                        icon: Icons.undo,
                        label: 'Undo stroke',
                        onTap: onUndoStroke,
                      ),
                    const Spacer(),
                    _ToolButton(
                      icon: Icons.check,
                      label: 'Done',
                      onTap: onDone,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
