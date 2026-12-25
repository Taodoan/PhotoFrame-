import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../l10n/app_strings.dart';
import '../utils/image_processor.dart';
import 'glossy_surface.dart';

class _HandStroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  const _HandStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
  });

  _HandStroke copy() => _HandStroke(
        points: List<Offset>.from(points),
        color: color,
        strokeWidth: strokeWidth,
      );
}

class _NoteOverlayState {
  String text;
  Offset pos;
  double fontSize;
  Color textColor;
  String fontStyle; // sans, serif, mono, script
  bool textBg;
  Color textBgColor;
  double textBgRadius;
  List<_HandStroke> handStrokes;
  double penWidth;
  double handScale;

  _NoteOverlayState({
    required this.text,
    required this.pos,
    required this.fontSize,
    required this.textColor,
    required this.fontStyle,
    required this.textBg,
    required this.textBgColor,
    required this.textBgRadius,
    List<_HandStroke>? handStrokes,
    this.penWidth = 4.0,
    this.handScale = 1.0,
  }) : handStrokes = handStrokes ?? [];

  bool get isHandwrite => fontStyle == 'script';

  bool get hasContent =>
      isHandwrite ? handStrokes.isNotEmpty : text.trim().isNotEmpty;

  _NoteOverlayState copy() => _NoteOverlayState(
        text: text,
        pos: pos,
        fontSize: fontSize,
        textColor: textColor,
        fontStyle: fontStyle,
        textBg: textBg,
        textBgColor: textBgColor,
        textBgRadius: textBgRadius,
        handStrokes: handStrokes.map((s) => s.copy()).toList(),
        penWidth: penWidth,
        handScale: handScale,
      );

  bool equals(_NoteOverlayState o) =>
      text == o.text &&
      pos == o.pos &&
      fontSize == o.fontSize &&
      textColor == o.textColor &&
      fontStyle == o.fontStyle &&
      textBg == o.textBg &&
      textBgColor == o.textBgColor &&
      textBgRadius == o.textBgRadius &&
      handStrokes.length == o.handStrokes.length &&
      penWidth == o.penWidth &&
      handScale == o.handScale;
}

class _EditorSnapshot {
  final int rotationQuarter;
  final Rect sel;
  final double viewScale;
  final Offset viewTranslate;
  final bool polaroid;
  final ColorPreset colorPreset;
  final _NoteOverlayState freeNote;
  final _NoteOverlayState polaroidNote;

  const _EditorSnapshot({
    required this.rotationQuarter,
    required this.sel,
    required this.viewScale,
    required this.viewTranslate,
    required this.polaroid,
    required this.colorPreset,
    required this.freeNote,
    required this.polaroidNote,
  });

  bool equals(_EditorSnapshot o) =>
      rotationQuarter == o.rotationQuarter &&
      sel == o.sel &&
      viewScale == o.viewScale &&
      viewTranslate == o.viewTranslate &&
      polaroid == o.polaroid &&
      colorPreset == o.colorPreset &&
      freeNote.equals(o.freeNote) &&
      polaroidNote.equals(o.polaroidNote);
}

enum _DragTarget { none, pan, moveSel, tl, tr, bl, br, overlay }

class StoryEditorCard extends StatefulWidget {
  final AppStrings s;
  final bool canUpload;
  final bool canSendRemote;
  final bool uploading;
  final double uploadProgress;
  final bool sendingRemote;
  final Future<void> Function(Uint8List mediaBytes, {required String filename})
  onUpload;
  final Future<void> Function(Uint8List mediaBytes, {required String filename})
  onSendRemote;
  final void Function(String msg, {bool error}) onToast;
  final ValueChanged<bool>? onScrollLockChanged;

  const StoryEditorCard({
    super.key,
    required this.s,
    required this.canUpload,
    required this.canSendRemote,
    required this.uploading,
    this.uploadProgress = 0.0,
    required this.sendingRemote,
    required this.onUpload,
    required this.onSendRemote,
    required this.onToast,
    this.onScrollLockChanged,
  });

  @override
  State<StoryEditorCard> createState() => _StoryEditorCardState();
}

class _StoryEditorCardState extends State<StoryEditorCard> {
  static const double _virtualSize = 480.0;
  static const double _refCardSpan = 432.0; // kích thước vùng cắt chuẩn (480 - 2*24)
  static const Size _padVirtualSize = Size(320.0, 152.0);
  static const double _minViewScale = 0.35;
  static const double _maxViewScale = 5.0;
  static const double _dragDeadzoneVirtual = 4.2;
  static const int _historyLimit = 30;
  static const Color _polaroidInk = Color(0xFF1E293B);

  static const List<Color> _presetTextColors = [
    Color(0xFFFFFFFF),
    Color(0xFF1E293B),
    Color(0xFFFFEB3B),
    Color(0xFF00E5FF),
    Color(0xFFFF80AB),
    Color(0xFFFF6E40),
    Color(0xFF69F0AE),
    Color(0xFFB388FF),
  ];

  static const List<Color> _presetBgColors = [
    Color(0xFF000000),
    Color(0xFF0E1726),
    Color(0xFF1E3A8A),
    Color(0xFF7F1D1D),
    Color(0xFF064E3B),
    Color(0xFF4C1D95),
    Color(0xFFFFFFFF),
  ];

  final ImagePicker _picker = ImagePicker();
  final TextEditingController _textCtrl = TextEditingController();
  final Set<int> _lockedPointers = <int>{};

  // 0 = Photo & Polaroid Studio, 1 = Mini GIF / Animation Studio
  int _editorMode = 0;

  ui.Image? _sourceImage;
  bool _loadingImage = false;
  bool _exporting = false;

  // Sub-tool tab for Photo Studio: 0 = Crop & Polaroid, 1 = Note / Handwrite, 2 = Filter & HQ
  int _toolTab = 0;

  // Transform & Square 1:1 Crop state on 480x480 virtual space
  int _rotationQuarter = 0;
  Rect _sel = const Rect.fromLTWH(24, 24, 432, 432);
  bool _panMode = false;
  double _viewScale = 1.0;
  Offset _viewTranslate = Offset.zero;
  bool _polaroid = false;
  ColorPreset _colorPreset = ColorPreset.none;

  // 3 trạng thái chữ / chữ viết tay hoàn toàn độc lập:
  // 1) Ảnh tĩnh KHÔNG khung Polaroid (giữ nguyên trải nghiệm cũ, pos theo canvas 480x480)
  late _NoteOverlayState _photoFreeNote = _NoteOverlayState(
    text: '',
    pos: const Offset(48, 382),
    fontSize: 26,
    textColor: const Color(0xFFFFFFFF),
    fontStyle: 'sans',
    textBg: true,
    textBgColor: const Color(0xFF000000),
    textBgRadius: 8,
    penWidth: 4.0,
    handScale: 1.0,
  );

  // 2) Ảnh tĩnh CÓ khung Polaroid (pos lưu theo tọa độ thẻ Polaroid 240x240, mặc định ở dải giấy trắng dưới, kéo tự do khắp khung)
  late _NoteOverlayState _photoPolaroidNote = _NoteOverlayState(
    text: '',
    pos: const Offset(18, 198),
    fontSize: 25,
    textColor: _polaroidInk,
    fontStyle: 'sans',
    textBg: false,
    textBgColor: const Color(0xFFFAF7F0),
    textBgRadius: 6,
    penWidth: 4.0,
    handScale: 0.95,
  );

  // 3) Ảnh động GIF CÓ khung Polaroid (ẩn hoàn toàn khi tắt Polaroid; khi bật cho phép gõ chữ / viết tay & kéo tự do trong khung 240x240)
  late final _NoteOverlayState _gifPolaroidNote = _NoteOverlayState(
    text: '',
    pos: const Offset(18, 198),
    fontSize: 25,
    textColor: _polaroidInk,
    fontStyle: 'sans',
    textBg: false,
    textBgColor: const Color(0xFFFAF7F0),
    textBgRadius: 6,
    penWidth: 4.0,
    handScale: 0.95,
  );

  // Đang vẽ nét bút trực tiếp trên ô viết tay (0px slop)
  int? _activePenPointer;
  List<Offset>? _activeStrokePoints;

  // Filter & Export state
  bool _deepBlack = true;
  bool _hqChroma = true;

  // Mini GIF / Animation Studio state
  bool _gifPolaroid = false;
  Uint8List? _rawGifSourceBytes;
  List<Uint8List>? _rawMultiPhotoBytes;
  List<Uint8List> _gifPreviewFrames = [];
  Uint8List? _gifPfaBytes;
  int _gifMaxFrames = 10;
  int _gifDelayMs = 110;
  int _gifPlayIdx = 0;
  double _gifZoom = 1.0;
  double _gifPanX = 0.0;
  double _gifPanY = 0.0;
  bool _buildingGif = false;
  bool _draggingGifOverlay = false;
  Timer? _gifTimer;

  // Gesture state on main photo canvas
  _DragTarget _dragTarget = _DragTarget.none;
  Offset _dragStartVirtual = Offset.zero;
  Offset _dragLastVirtual = Offset.zero;
  Offset _dragCornerGrabOffset = Offset.zero;
  bool _dragPassedDeadzone = false;
  double _pinchStartScale = 1.0;
  Offset _pinchStartCenter = Offset.zero;
  Offset _pinchStartTranslate = Offset.zero;
  bool _wasMultiTouch = false;
  Offset _lastDoubleTapLocal = Offset.zero;

  // History (30 steps for Photo Studio)
  final List<_EditorSnapshot> _undoStack = [];
  final List<_EditorSnapshot> _redoStack = [];
  Timer? _burstTimer;

  _NoteOverlayState get _activePhotoNote =>
      _polaroid ? _photoPolaroidNote : _photoFreeNote;

  _NoteOverlayState get _activeEditorNote =>
      _editorMode == 1 ? _gifPolaroidNote : _activePhotoNote;

  List<_HandStroke> _displayStrokesFor(_NoteOverlayState note) {
    final active = _activeStrokePoints;
    if (active == null || active.isEmpty) return note.handStrokes;
    return [
      ...note.handStrokes,
      _HandStroke(
        points: active,
        color: note.textColor,
        strokeWidth: note.penWidth,
      ),
    ];
  }

  void _syncTextCtrlToActiveNote() {
    final target = _activeEditorNote.text;
    if (_textCtrl.text != target) {
      _textCtrl.value = TextEditingValue(
        text: target,
        selection: TextSelection.collapsed(offset: target.length),
      );
    }
    _activePenPointer = null;
    _activeStrokePoints = null;
  }

  void _setPointerLock(int pointerId, bool down) {
    final wasLocked = _lockedPointers.isNotEmpty;
    if (down) {
      _lockedPointers.add(pointerId);
    } else {
      _lockedPointers.remove(pointerId);
    }
    final nowLocked = _lockedPointers.isNotEmpty;
    if (wasLocked != nowLocked) {
      widget.onScrollLockChanged?.call(nowLocked);
    }
  }

  void _releaseAllPointerLocks() {
    if (_lockedPointers.isNotEmpty) {
      _lockedPointers.clear();
      widget.onScrollLockChanged?.call(false);
    }
  }

  Widget _wrapScrollLock(Widget child) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _setPointerLock(e.pointer, true),
      onPointerUp: (e) => _setPointerLock(e.pointer, false),
      onPointerCancel: (e) => _setPointerLock(e.pointer, false),
      child: child,
    );
  }

  @override
  void dispose() {
    _lockedPointers.clear();
    _burstTimer?.cancel();
    _gifTimer?.cancel();
    _textCtrl.dispose();
    _sourceImage?.dispose();
    super.dispose();
  }

  void _restartGifPreviewTimer() {
    _gifTimer?.cancel();
    if (_gifPreviewFrames.length < 2) return;
    _gifTimer = Timer.periodic(Duration(milliseconds: _gifDelayMs), (_) {
      if (!mounted || _editorMode != 1 || _gifPreviewFrames.isEmpty) return;
      setState(() {
        _gifPlayIdx = (_gifPlayIdx + 1) % _gifPreviewFrames.length;
      });
    });
  }

  _EditorSnapshot _captureSnapshot() => _EditorSnapshot(
        rotationQuarter: _rotationQuarter,
        sel: _sel,
        viewScale: _viewScale,
        viewTranslate: _viewTranslate,
        polaroid: _polaroid,
        colorPreset: _colorPreset,
        freeNote: _photoFreeNote.copy(),
        polaroidNote: _photoPolaroidNote.copy(),
      );

  void _restoreSnapshot(_EditorSnapshot snap) {
    setState(() {
      _rotationQuarter = snap.rotationQuarter;
      _sel = snap.sel;
      _viewScale = snap.viewScale;
      _viewTranslate = snap.viewTranslate;
      _polaroid = snap.polaroid;
      _colorPreset = snap.colorPreset;
      _photoFreeNote = snap.freeNote.copy();
      _photoPolaroidNote = snap.polaroidNote.copy();
      _syncTextCtrlToActiveNote();
    });
  }

  void _pushHistory() {
    if (_editorMode != 0) return;
    final snap = _captureSnapshot();
    if (_undoStack.isNotEmpty && _undoStack.last.equals(snap)) return;
    setState(() {
      _undoStack.add(snap);
      if (_undoStack.length > _historyLimit) {
        _undoStack.removeAt(0);
      }
      _redoStack.clear();
    });
  }

  void _pushHistoryBurst() {
    if (_editorMode != 0) return;
    if (_burstTimer == null) {
      _pushHistory();
    }
    _burstTimer?.cancel();
    _burstTimer = Timer(const Duration(milliseconds: 550), () {
      _burstTimer = null;
    });
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    final prev = _undoStack.removeLast();
    _redoStack.add(_captureSnapshot());
    _restoreSnapshot(prev);
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    final next = _redoStack.removeLast();
    _undoStack.add(_captureSnapshot());
    _restoreSnapshot(next);
  }

  void _fitCropToCanvas({bool recenterFreeNote = false}) {
    const pad = 24.0;
    const sw = _virtualSize - pad * 2;
    _sel = const Rect.fromLTWH(pad, pad, sw, sw);
    if (recenterFreeNote) {
      _photoFreeNote.pos = const Offset(pad + 24, pad + sw - 74);
    } else {
      _photoFreeNote.pos = Offset(
        _photoFreeNote.pos.dx.clamp(6.0, _virtualSize - 36.0),
        _photoFreeNote.pos.dy.clamp(6.0, _virtualSize - 22.0),
      );
    }
    _photoPolaroidNote.pos = _clampPosInside240Card(_photoPolaroidNote);
  }

  /// Giữ ảnh không bị trượt văng mất khỏi vùng nhìn khi kéo/zoom mạnh
  void _clampPhotoTransform() {
    final src = _sourceImage;
    if (src == null) return;
    final swap = (_rotationQuarter % 2) != 0;
    final iw = (swap ? src.height : src.width).toDouble();
    final ih = (swap ? src.width : src.height).toDouble();
    final ar = iw / ih;
    final dw = ar > 1.0 ? _virtualSize * ar : _virtualSize;
    final dh = ar > 1.0 ? _virtualSize : _virtualSize / ar;
    final dx = (_virtualSize - dw) / 2.0;
    final dy = (_virtualSize - dh) / 2.0;

    final rw = _viewScale * dw;
    final rh = _viewScale * dh;
    const keepMargin = 72.0;

    final minRx = keepMargin - rw;
    final maxRx = _virtualSize - keepMargin;
    final minRy = keepMargin - rh;
    final maxRy = _virtualSize - keepMargin;

    final curRx = _viewTranslate.dx + _viewScale * dx;
    final curRy = _viewTranslate.dy + _viewScale * dy;

    final clampedRx = curRx.clamp(min(minRx, maxRx), max(minRx, maxRx));
    final clampedRy = curRy.clamp(min(minRy, maxRy), max(minRy, maxRy));

    _viewTranslate = Offset(
      clampedRx - _viewScale * dx,
      clampedRy - _viewScale * dy,
    );
  }

  /// Tính kích thước chữ / chữ ký quy chiếu trên khung thẻ 240x240 để giới hạn di chuyển mượt trong khung Polaroid
  Size _measureNoteSizeIn240(_NoteOverlayState note, List<_HandStroke> strokes) {
    const cardScale = 240.0 / _refCardSpan;
    if (note.isHandwrite) {
      final raw = _computeStrokesRawBounds(strokes);
      if (raw == null) return const Size(24, 16);
      return Size(
        (raw.width * note.handScale * cardScale).clamp(12.0, 224.0),
        (raw.height * note.handScale * cardScale).clamp(10.0, 224.0),
      );
    }
    if (note.text.trim().isEmpty) return const Size(24, 16);
    final tp = TextPainter(
      text: TextSpan(
        text: note.text,
        style: _buildOverlayTextStyle(
          fontStyle: note.fontStyle,
          fontSize: max(6.0, note.fontSize * cardScale),
          color: note.textColor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return Size(tp.width.clamp(10.0, 228.0), tp.height.clamp(10.0, 228.0));
  }

  Offset _clampPosInside240Card(_NoteOverlayState note) {
    final sz = _measureNoteSizeIn240(note, _displayStrokesFor(note));
    final maxX = max(4.0, 236.0 - sz.width);
    final maxY = max(4.0, 236.0 - sz.height);
    return Offset(
      note.pos.dx.clamp(4.0, maxX),
      note.pos.dy.clamp(4.0, maxY),
    );
  }

  void _togglePhotoPolaroid(bool enable) {
    _pushHistory();
    setState(() {
      _polaroid = enable;
      if (enable) {
        _photoPolaroidNote.pos = _clampPosInside240Card(_photoPolaroidNote);
      }
      _syncTextCtrlToActiveNote();
    });
  }

  void _toggleGifPolaroid(bool enable) {
    setState(() {
      _gifPolaroid = enable;
      if (enable) {
        _gifPolaroidNote.pos = _clampPosInside240Card(_gifPolaroidNote);
      }
      _syncTextCtrlToActiveNote();
    });
    if (_rawGifSourceBytes != null || _rawMultiPhotoBytes != null) {
      _rebuildMiniGif();
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final xfile = await _picker.pickImage(source: source);
      if (xfile == null) return;
      setState(() => _loadingImage = true);

      final rawBytes = await xfile.readAsBytes();
      final prepared = await prepareEditorSource(rawBytes);
      final codec = await ui.instantiateImageCodec(prepared.normalizedPngBytes);
      final frame = await codec.getNextFrame();
      codec.dispose();

      if (!mounted) {
        frame.image.dispose();
        return;
      }

      final old = _sourceImage;
      setState(() {
        _sourceImage = frame.image;
        _loadingImage = false;
        _rotationQuarter = 0;
        _viewScale = 1.0;
        _viewTranslate = Offset.zero;
        _fitCropToCanvas(recenterFreeNote: !_photoFreeNote.hasContent);
        _undoStack.clear();
        _redoStack.clear();
      });
      old?.dispose();
    } catch (e) {
      if (mounted) setState(() => _loadingImage = false);
      widget.onToast(widget.s.readPhotoError(e), error: true);
    }
  }

  Future<void> _pickAnimatedGifOrWebP() async {
    try {
      final xfile = await _picker.pickMedia();
      if (xfile == null) return;
      final bytes = await xfile.readAsBytes();
      setState(() {
        _rawGifSourceBytes = bytes;
        _rawMultiPhotoBytes = null;
        _gifZoom = 1.0;
        _gifPanX = 0.0;
        _gifPanY = 0.0;
      });
      await _rebuildMiniGif();
    } catch (e) {
      widget.onToast(widget.s.pickAnimError(e), error: true);
    }
  }

  Future<void> _pickMultiPhotosForGif() async {
    try {
      final files = await _picker.pickMultiImage(limit: 16);
      if (files.length < 2) {
        if (files.isNotEmpty) {
          widget.onToast(
            widget.s.pickAtLeastTwoPhotos,
            error: true,
          );
        }
        return;
      }
      final list = <Uint8List>[];
      for (final f in files.take(16)) {
        list.add(await f.readAsBytes());
      }
      setState(() {
        _rawMultiPhotoBytes = list;
        _rawGifSourceBytes = null;
        _gifZoom = 1.0;
        _gifPanX = 0.0;
        _gifPanY = 0.0;
      });
      await _rebuildMiniGif();
    } catch (e) {
      widget.onToast(widget.s.pickMultiPhotoError(e), error: true);
    }
  }

  Future<void> _rebuildMiniGif() async {
    if (_rawGifSourceBytes == null && _rawMultiPhotoBytes == null) return;
    setState(() => _buildingGif = true);
    try {
      final res = await buildMiniAnimationPfa(
        MiniAnimationBuildRequest(
          animatedFileBytes: _rawGifSourceBytes,
          multiPhotoBytes: _rawMultiPhotoBytes,
          maxFrames: _gifMaxFrames,
          frameDelayMs: _gifDelayMs,
          preset: _colorPreset,
          deepBlack: _deepBlack,
          polaroid: _gifPolaroid,
          zoom: _gifZoom,
          panX: _gifPanX,
          panY: _gifPanY,
        ),
      );
      if (!mounted) return;
      setState(() {
        _gifPreviewFrames = res.previewJpegFrames;
        _gifPfaBytes = res.pfaBytes;
        _gifPlayIdx = 0;
        _buildingGif = false;
      });
      _restartGifPreviewTimer();
    } catch (e) {
      if (!mounted) return;
      setState(() => _buildingGif = false);
      widget.onToast('$e', error: true);
    }
  }

  void _updateGifDelayFast(int nextDelayMs) {
    setState(() {
      _gifDelayMs = nextDelayMs;
      if (_gifPreviewFrames.isNotEmpty) {
        _gifPfaBytes = packPfaBinary(_gifPreviewFrames, delayMs: _gifDelayMs);
      }
    });
    _restartGifPreviewTimer();
  }

  static TextStyle _buildOverlayTextStyle({
    required String fontStyle,
    required double fontSize,
    required Color color,
    List<Shadow>? shadows,
  }) {
    switch (fontStyle) {
      case 'serif':
        return TextStyle(
          fontFamily: 'serif',
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: color,
          shadows: shadows,
          height: 1.15,
        );
      case 'mono':
        return TextStyle(
          fontFamily: 'monospace',
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: color,
          shadows: shadows,
          height: 1.15,
        );
      default:
        return TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: color,
          shadows: shadows,
          height: 1.15,
        );
    }
  }

  static Rect? _computeStrokesRawBounds(List<_HandStroke> strokes) {
    if (strokes.isEmpty) return null;
    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;
    bool hasPt = false;

    for (final st in strokes) {
      final halfW = st.strokeWidth / 2.0;
      for (final p in st.points) {
        hasPt = true;
        minX = min(minX, p.dx - halfW);
        minY = min(minY, p.dy - halfW);
        maxX = max(maxX, p.dx + halfW);
        maxY = max(maxY, p.dy + halfW);
      }
    }
    if (!hasPt) return null;
    return Rect.fromLTRB(minX, minY, max(minX + 4, maxX), max(minY + 4, maxY));
  }

  /// Tọa độ và tỉ lệ vẽ chữ hiện tại trên canvas 480x480 của Ảnh tĩnh
  ({Offset virtPos, double scaleFactor}) _photoNoteVirtualPlacement() {
    if (_polaroid) {
      final cardToVirt = _sel.width / 240.0;
      return (
        virtPos: Offset(
          _sel.left + _photoPolaroidNote.pos.dx * cardToVirt,
          _sel.top + _photoPolaroidNote.pos.dy * cardToVirt,
        ),
        scaleFactor: _sel.width / _refCardSpan,
      );
    }
    return (virtPos: _photoFreeNote.pos, scaleFactor: 1.0);
  }

  Rect _computePhotoOverlayHitBox() {
    final note = _activePhotoNote;
    final strokes = _displayStrokesFor(note);
    final placement = _photoNoteVirtualPlacement();
    final sf = placement.scaleFactor;
    final pos = placement.virtPos;
    final padX = 8.0 * sf;
    final padY = 6.0 * sf;

    if (note.isHandwrite) {
      final raw = _computeStrokesRawBounds(strokes);
      if (raw == null) return Rect.zero;
      return Rect.fromLTWH(
        pos.dx - padX,
        pos.dy - padY,
        raw.width * note.handScale * sf + padX * 2,
        raw.height * note.handScale * sf + padY * 2,
      );
    }

    if (note.text.trim().isEmpty) return Rect.zero;
    final tp = TextPainter(
      text: TextSpan(
        text: note.text,
        style: _buildOverlayTextStyle(
          fontStyle: note.fontStyle,
          fontSize: note.fontSize * sf,
          color: note.textColor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return Rect.fromLTWH(
      pos.dx - padX,
      pos.dy - padY,
      tp.width + padX * 2,
      tp.height + padY * 2,
    );
  }

  /// Khoảng cách từ điểm chạm tới chữ L ở góc khung cắt (giúp bắt dính cả dọc theo 2 nhánh chữ L chứ không chỉ 1 điểm)
  static double _distToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 <= 1e-6) return (p - a).distance;
    final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2).clamp(
      0.0,
      1.0,
    );
    final proj = Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
    return (p - proj).distance;
  }

  ({
    _DragTarget corner,
    Offset vertex,
    double dist,
  }) _findNearestCorner(Offset p) {
    final arm = min(28.0, _sel.width * 0.25);
    final candidates = <(_DragTarget, Offset, Offset, Offset)>[
      (
        _DragTarget.tl,
        _sel.topLeft,
        _sel.topLeft + Offset(arm, 0),
        _sel.topLeft + Offset(0, arm),
      ),
      (
        _DragTarget.tr,
        _sel.topRight,
        _sel.topRight + Offset(-arm, 0),
        _sel.topRight + Offset(0, arm),
      ),
      (
        _DragTarget.bl,
        _sel.bottomLeft,
        _sel.bottomLeft + Offset(arm, 0),
        _sel.bottomLeft + Offset(0, -arm),
      ),
      (
        _DragTarget.br,
        _sel.bottomRight,
        _sel.bottomRight + Offset(-arm, 0),
        _sel.bottomRight + Offset(0, -arm),
      ),
    ];

    _DragTarget best = _DragTarget.none;
    Offset bestVertex = Offset.zero;
    double bestDist = double.infinity;

    for (final c in candidates) {
      final d = min(
        _distToSegment(p, c.$2, c.$3),
        _distToSegment(p, c.$2, c.$4),
      );
      if (d < bestDist) {
        bestDist = d;
        best = c.$1;
        bestVertex = c.$2;
      }
    }
    return (corner: best, vertex: bestVertex, dist: bestDist);
  }

  void _onCanvasDoubleTap( double displaySize) {
    if (_sourceImage == null) return;
    _pushHistory();
    final k = _virtualSize / displaySize;
    final focal = _lastDoubleTapLocal * k;
    setState(() {
      if (_viewScale > 1.08) {
        _viewScale = 1.0;
        _viewTranslate = Offset.zero;
      } else {
        const target = 2.0;
        final kk = target / _viewScale;
        _viewTranslate = Offset(
          focal.dx - kk * (focal.dx - _viewTranslate.dx),
          focal.dy - kk * (focal.dy - _viewTranslate.dy),
        );
        _viewScale = target;
        _clampPhotoTransform();
      }
    });
  }

  void _onScaleStart(ScaleStartDetails d, double displaySize) {
    if (_sourceImage == null) return;
    final k = _virtualSize / displaySize;
    final p = d.localFocalPoint * k;

    if (d.pointerCount >= 2) {
      if (!_wasMultiTouch) _pushHistory();
      _wasMultiTouch = true;
      _dragTarget = _DragTarget.none;
      _pinchStartScale = _viewScale;
      _pinchStartCenter = p;
      _pinchStartTranslate = _viewTranslate;
      return;
    }

    _wasMultiTouch = false;
    _dragStartVirtual = p;
    _dragLastVirtual = p;
    _dragPassedDeadzone = false;

    final overlayBox = _computePhotoOverlayHitBox();
    final hitOverlay = !overlayBox.isEmpty && overlayBox.inflate(14 * k.clamp(0.8, 1.5)).contains(p);

    // Vùng bắt góc chữ L rộng tối thiểu ~44dp thực tế trên màn hình điện thoại
    final cornerHitRadius = max(38.0, 40.0 * k);
    final nearestCorner = _findNearestCorner(p);

    if (!_panMode && nearestCorner.dist <= cornerHitRadius) {
      // Nếu ngón tay chạm thẳng vào giữa dòng chữ và xa đỉnh góc hơn, ưu tiên kéo chữ
      if (hitOverlay &&
          overlayBox.contains(p) &&
          nearestCorner.dist > 22.0) {
        _pushHistory();
        _dragTarget = _DragTarget.overlay;
        return;
      }
      _pushHistory();
      _dragTarget = nearestCorner.corner;
      _dragCornerGrabOffset = nearestCorner.vertex - p;
      setState(() {});
      return;
    }

    if (hitOverlay) {
      _pushHistory();
      _dragTarget = _DragTarget.overlay;
      setState(() {});
      return;
    }

    _pushHistory();
    if (_panMode || !_sel.contains(p)) {
      // Kéo ngoài khung hoặc đang bật Kéo ảnh -> dịch ảnh mượt, tuyệt đối KHÔNG nhảy khung cắt đột ngột
      _dragTarget = _DragTarget.pan;
    } else {
      _dragTarget = _DragTarget.moveSel;
    }
  }

  void _resizeSquareFromCorner(_DragTarget corner, Offset effectiveCornerPos) {
    const minSide = 76.0;

    late Offset anchor;
    late double sx;
    late double sy;

    switch (corner) {
      case _DragTarget.tl:
        anchor = _sel.bottomRight;
        sx = -1;
        sy = -1;
        break;
      case _DragTarget.tr:
        anchor = _sel.bottomLeft;
        sx = 1;
        sy = -1;
        break;
      case _DragTarget.bl:
        anchor = _sel.topRight;
        sx = -1;
        sy = 1;
        break;
      case _DragTarget.br:
        anchor = _sel.topLeft;
        sx = 1;
        sy = 1;
        break;
      default:
        return;
    }

    final rawSide = max(
      minSide,
      max(
        (effectiveCornerPos.dx - anchor.dx) * sx,
        (effectiveCornerPos.dy - anchor.dy) * sy,
      ),
    );
    final maxW = sx > 0 ? _virtualSize - anchor.dx : anchor.dx;
    final maxH = sy > 0 ? _virtualSize - anchor.dy : anchor.dy;
    final side = min(rawSide, min(maxW, maxH));
    if (side < minSide) return;

    final left = sx > 0 ? anchor.dx : anchor.dx - side;
    final top = sy > 0 ? anchor.dy : anchor.dy - side;
    _sel = Rect.fromLTWH(left, top, side, side);
  }

  void _onScaleUpdate(ScaleUpdateDetails d, double displaySize) {
    if (_sourceImage == null) return;
    final k = _virtualSize / displaySize;
    final p = d.localFocalPoint * k;

    if (d.pointerCount >= 2) {
      if (!_wasMultiTouch) {
        _wasMultiTouch = true;
        _dragTarget = _DragTarget.none;
        _pinchStartScale = _viewScale;
        _pinchStartCenter = p;
        _pinchStartTranslate = _viewTranslate;
      }
      final newScale =
          (_pinchStartScale * d.scale).clamp(_minViewScale, _maxViewScale);
      final kk = newScale / _pinchStartScale;
      setState(() {
        _viewScale = newScale;
        _viewTranslate = Offset(
          p.dx - kk * (_pinchStartCenter.dx - _pinchStartTranslate.dx),
          p.dy - kk * (_pinchStartCenter.dy - _pinchStartTranslate.dy),
        );
        _clampPhotoTransform();
      });
      return;
    }

    // Khi vừa nhả 1 trong 2 ngón sau khi pinch-zoom -> bỏ qua ngón còn lại để ảnh không bị giật trượt!
    if (_wasMultiTouch) return;

    if (!_dragPassedDeadzone) {
      if ((p - _dragStartVirtual).distance < _dragDeadzoneVirtual) {
        return;
      }
      _dragPassedDeadzone = true;
      _dragLastVirtual = p;
    }

    final delta = p - _dragLastVirtual;
    _dragLastVirtual = p;

    setState(() {
      switch (_dragTarget) {
        case _DragTarget.pan:
          _viewTranslate += delta;
          _clampPhotoTransform();
          break;
        case _DragTarget.moveSel:
          final nx = (_sel.left + delta.dx).clamp(
            0.0,
            _virtualSize - _sel.width,
          );
          final ny = (_sel.top + delta.dy).clamp(
            0.0,
            _virtualSize - _sel.height,
          );
          // Nếu khung cắt đã chạm kịch biên (mặc định chiếm 90% màn), tự động chuyển phần lực kéo dư sang dịch ảnh mượt mà
          final usedDx = nx - _sel.left;
          final usedDy = ny - _sel.top;
          _sel = Rect.fromLTWH(nx, ny, _sel.width, _sel.height);
          final remDx = delta.dx - usedDx;
          final remDy = delta.dy - usedDy;
          if (remDx.abs() > 0.2 || remDy.abs() > 0.2) {
            _viewTranslate += Offset(remDx, remDy);
            _clampPhotoTransform();
          }
          break;
        case _DragTarget.overlay:
          if (_polaroid) {
            final cardToVirt = _sel.width / 240.0;
            _photoPolaroidNote.pos += delta / cardToVirt;
            _photoPolaroidNote.pos = _clampPosInside240Card(_photoPolaroidNote);
          } else {
            _photoFreeNote.pos = Offset(
              (_photoFreeNote.pos.dx + delta.dx).clamp(4.0, _virtualSize - 24.0),
              (_photoFreeNote.pos.dy + delta.dy).clamp(4.0, _virtualSize - 16.0),
            );
          }
          break;
        case _DragTarget.tl:
        case _DragTarget.tr:
        case _DragTarget.bl:
        case _DragTarget.br:
          _resizeSquareFromCorner(_dragTarget, p + _dragCornerGrabOffset);
          break;
        case _DragTarget.none:
          break;
      }
    });
  }

  void _onScaleEnd(ScaleEndDetails _) {
    if (_dragTarget != _DragTarget.none || _wasMultiTouch) {
      setState(() {
        _dragTarget = _DragTarget.none;
        _wasMultiTouch = false;
      });
    }
  }

  void _zoomAroundCenter(double targetScale) {
    final clamped = targetScale.clamp(_minViewScale, _maxViewScale);
    final center = _sel.center;
    final kk = clamped / _viewScale;
    setState(() {
      _viewTranslate = Offset(
        center.dx - kk * (center.dx - _viewTranslate.dx),
        center.dy - kk * (center.dy - _viewTranslate.dy),
      );
      _viewScale = clamped;
      _clampPhotoTransform();
    });
  }

  Future<Color?> _pickCustomColorDialog(Color initialColor) async {
    return showDialog<Color>(
      context: context,
      builder: (ctx) => _HsvColorPickerDialog(
        s: widget.s,
        initialColor: initialColor,
      ),
    );
  }

  /// Vẽ lớp chữ / chữ viết tay của một _NoteOverlayState lên ảnh RGBA 240x240 trong suốt
  Future<Uint8List?> _renderNoteOverlayRgba240({
    required _NoteOverlayState note,
    required Offset pos240,
    required double scaleTo240,
    required bool softShadow,
  }) async {
    if (!note.hasContent) return null;
    const targetSize = 240;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    if (note.isHandwrite) {
      _StoryCanvasPainter.drawHandwritingOverlay(
        canvas: canvas,
        strokes: note.handStrokes,
        pos: pos240,
        handScale: note.handScale * scaleTo240,
        showBg: note.textBg,
        bgColor: note.textBgColor,
        bgRadius: note.textBgRadius * scaleTo240,
        canvasScale: scaleTo240,
        softShadow: softShadow,
      );
    } else {
      _StoryCanvasPainter.drawStoryText(
        canvas: canvas,
        text: note.text,
        pos: pos240,
        fontSize: max(6.0, note.fontSize * scaleTo240),
        fontStyle: note.fontStyle,
        textColor: note.textColor,
        showBg: note.textBg,
        bgColor: note.textBgColor,
        bgRadius: note.textBgRadius * scaleTo240,
        scaleFactor: scaleTo240,
        softShadow: softShadow,
      );
    }

    final pic = recorder.endRecording();
    final img = await pic.toImage(targetSize, targetSize);
    pic.dispose();
    final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    img.dispose();
    return byteData?.buffer.asUint8List();
  }

  Future<Uint8List?> _renderFinal240Jpeg() async {
    final src = _sourceImage;
    if (src == null) return null;

    const targetSize = 240;
    final fit = targetSize / _sel.width;

    // 1. Lớp ảnh nền (kèm bộ lọc màu nhanh + viền Polaroid trắng kem nếu bật)
    final photoRecorder = ui.PictureRecorder();
    final photoCanvas = Canvas(photoRecorder);
    photoCanvas.drawRect(
      const Rect.fromLTWH(0, 0, 240, 240),
      Paint()..color = _polaroid ? const Color(0xFFFAF7F0) : Colors.black,
    );

    if (_polaroid) {
      final il = PolaroidMetrics.innerLeft(targetSize).toDouble();
      final it = PolaroidMetrics.innerTop(targetSize).toDouble();
      final ir = PolaroidMetrics.innerRight(targetSize).toDouble();
      final ib = PolaroidMetrics.innerBottom(targetSize).toDouble();
      final innerRect = Rect.fromLTRB(il, it, ir, ib);

      photoCanvas.save();
      photoCanvas.clipRect(innerRect);
      photoCanvas.drawRect(innerRect, Paint()..color = Colors.black);
      _StoryCanvasPainter.drawTransformedPhoto(
        canvas: photoCanvas,
        image: src,
        rotationQuarter: _rotationQuarter,
        viewScale: _viewScale,
        viewTranslate: _viewTranslate,
        virtualSize: _virtualSize,
        originOffset: Offset(-_sel.left * fit, -_sel.top * fit),
        scaleFactor: fit,
        colorPreset: _colorPreset,
      );
      photoCanvas.restore();

      photoCanvas.drawRect(
        innerRect.inflate(0.5),
        Paint()
          ..color = const Color(0xFFD8D3C8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    } else {
      _StoryCanvasPainter.drawTransformedPhoto(
        canvas: photoCanvas,
        image: src,
        rotationQuarter: _rotationQuarter,
        viewScale: _viewScale,
        viewTranslate: _viewTranslate,
        virtualSize: _virtualSize,
        originOffset: Offset(-_sel.left * fit, -_sel.top * fit),
        scaleFactor: fit,
        colorPreset: _colorPreset,
      );
    }

    final photoPic = photoRecorder.endRecording();
    final photoImg = await photoPic.toImage(targetSize, targetSize);
    photoPic.dispose();
    final photoByteData = await photoImg.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    photoImg.dispose();
    if (photoByteData == null) return null;

    // 2. Lớp chữ riêng biệt (theo trạng thái có khung Polaroid hay không có khung)
    final note = _activePhotoNote;
    final Offset pos240;
    final double scaleTo240;
    if (_polaroid) {
      pos240 = _photoPolaroidNote.pos;
      scaleTo240 = 240.0 / _refCardSpan;
    } else {
      pos240 = Offset(
        (_photoFreeNote.pos.dx - _sel.left) * fit,
        (_photoFreeNote.pos.dy - _sel.top) * fit,
      );
      scaleTo240 = fit;
    }

    final overlayRgba = await _renderNoteOverlayRgba240(
      note: note,
      pos240: pos240,
      scaleTo240: scaleTo240,
      softShadow: !_polaroid,
    );

    return encodeRgbaForFrame(
      EncodeRgbaFrameRequest(
        photoRgba: photoByteData.buffer.asUint8List(),
        textRgba: overlayRgba,
        size: targetSize,
        deepBlack: _deepBlack,
        highQualityChroma: _hqChroma,
        polaroid: _polaroid,
      ),
    );
  }

  Future<void> _showPreview240Dialog() async {
    if (_sourceImage == null) {
      widget.onToast(widget.s.choosePhotoFirst, error: true);
      return;
    }
    setState(() => _exporting = true);
    Uint8List? bytes;
    try {
      bytes = await _renderFinal240Jpeg();
    } catch (e) {
      widget.onToast(widget.s.exportPhotoError(e), error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
    if (bytes == null || !mounted) return;

    final kb = (bytes.length / 1024).toStringAsFixed(1);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131721),
        title: Text(
          widget.s.isVi
              ? 'Ảnh xuất thực tế (240×240)'
              : 'Actual 240×240 Output',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF00C2FF), width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.memory(
                bytes!,
                width: 240,
                height: 240,
                filterQuality: FilterQuality.none,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '$kb KB • 240×240 px • ${_hqChroma ? 'JPEG 4:4:4 HQ' : 'JPEG 4:2:0'}',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(widget.s.close),
          ),
          if (widget.canUpload && !widget.uploading)
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onUpload(bytes!, filename: 'photo.jpg');
              },
              icon: const Icon(Icons.bolt, size: 18),
              label: Text(widget.s.sendToFrame),
            ),
        ],
      ),
    );
  }

  Future<void> _handleSendPhoto({required bool remote}) async {
    if (_sourceImage == null) {
      widget.onToast(widget.s.choosePhotoFirst, error: true);
      return;
    }
    setState(() => _exporting = true);
    Uint8List? bytes;
    try {
      bytes = await _renderFinal240Jpeg();
    } catch (e) {
      widget.onToast(widget.s.exportPhotoError(e), error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
    if (bytes == null) return;
    if (remote) {
      await widget.onSendRemote(bytes, filename: 'photo.jpg');
    } else {
      await widget.onUpload(bytes, filename: 'photo.jpg');
    }
  }

  Future<void> _handleSendGif({required bool remote}) async {
    Uint8List? pfa = _gifPfaBytes;
    if (pfa == null) return;

    // Nếu đang bật khung Polaroid và có gõ chữ / ký tên trên GIF -> kết xuất lớp chữ sắc nét ghép lên toàn bộ frame
    if (_gifPolaroid && _gifPolaroidNote.hasContent) {
      setState(() => _exporting = true);
      try {
        final overlayRgba = await _renderNoteOverlayRgba240(
          note: _gifPolaroidNote,
          pos240: _gifPolaroidNote.pos,
          scaleTo240: 240.0 / _refCardSpan,
          softShadow: false,
        );
        if (overlayRgba != null) {
          final built = await buildMiniAnimationPfa(
            MiniAnimationBuildRequest(
              animatedFileBytes: _rawGifSourceBytes,
              multiPhotoBytes: _rawMultiPhotoBytes,
              overlayRgba240: overlayRgba,
              maxFrames: _gifMaxFrames,
              frameDelayMs: _gifDelayMs,
              preset: _colorPreset,
              deepBlack: _deepBlack,
              polaroid: true,
              zoom: _gifZoom,
              panX: _gifPanX,
              panY: _gifPanY,
            ),
          );
          pfa = built.pfaBytes;
        }
      } catch (e) {
        if (mounted) setState(() => _exporting = false);
        widget.onToast(widget.s.renderGifNoteError(e), error: true);
        return;
      } finally {
        if (mounted) setState(() => _exporting = false);
      }
    }

    if (remote) {
      await widget.onSendRemote(pfa, filename: 'anim.pfa');
    } else {
      await widget.onUpload(pfa, filename: 'anim.pfa');
    }
  }

  Widget _buildFilterPresetChips(
    AppStrings s, {
    bool triggerGifRebuild = false,
  }) {
    final presets = <MapEntry<ColorPreset, String>>[
      MapEntry(ColorPreset.none, s.filterNone),
      MapEntry(ColorPreset.vivid, s.filterVivid),
      MapEntry(ColorPreset.warm, s.filterWarm),
      MapEntry(ColorPreset.vintage, s.filterVintage),
      MapEntry(ColorPreset.bw, s.filterBw),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          s.filterSectionLabel,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.white70,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: presets.map((entry) {
            return ChoiceChip(
              label: Text(entry.value, style: const TextStyle(fontSize: 12)),
              selected: _colorPreset == entry.key,
              visualDensity: VisualDensity.compact,
              onSelected: (_) {
                if (!triggerGifRebuild) _pushHistory();
                setState(() => _colorPreset = entry.key);
                if (triggerGifRebuild) _rebuildMiniGif();
              },
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildColorPalette({
    required List<Color> presets,
    required Color selected,
    required ValueChanged<Color> onSelect,
  }) {
    final isPreset = presets.any((c) => c.toARGB32() == selected.toARGB32());

    Widget buildSwatch(Color c, bool active) {
      return GestureDetector(
        onTap: () => onSelect(c),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? const Color(0xFF00C2FF) : Colors.white24,
              width: active ? 2.5 : 1,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: const Color(0xFF00C2FF).withValues(alpha: 0.45),
                      blurRadius: 6,
                    ),
                  ]
                : null,
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ...presets.map(
          (c) => buildSwatch(c, c.toARGB32() == selected.toARGB32()),
        ),
        if (!isPreset) buildSwatch(selected, true),
        GestureDetector(
          onTap: () async {
            final picked = await _pickCustomColorDialog(selected);
            if (picked != null) {
              onSelect(picked);
            }
          },
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const SweepGradient(
                colors: [
                  Color(0xFFFF0000),
                  Color(0xFFFFFF00),
                  Color(0xFF00FF00),
                  Color(0xFF00FFFF),
                  Color(0xFF0000FF),
                  Color(0xFFFF00FF),
                  Color(0xFFFF0000),
                ],
              ),
              border: Border.all(color: Colors.white54, width: 1.5),
            ),
            child: const Center(
              child: Icon(Icons.colorize, size: 16, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCropTools(AppStrings s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChip(
              selected: _polaroid,
              label: Text(s.polaroidChip),
              onSelected: _togglePhotoPolaroid,
            ),
            if (_polaroid)
              ActionChip(
                avatar: const Icon(Icons.edit_note, size: 18),
                label: Text(s.polaroidWriteShortcut),
                onPressed: () {
                  setState(() {
                    _toolTab = 1;
                    _syncTextCtrlToActiveNote();
                  });
                },
              ),
            OutlinedButton.icon(
              onPressed: _sourceImage == null
                  ? null
                  : () {
                      _pushHistory();
                      setState(() {
                        _rotationQuarter = (_rotationQuarter + 1) % 4;
                        _clampPhotoTransform();
                      });
                    },
              icon: const Icon(Icons.rotate_right, size: 18),
              label: Text(s.rotate90),
            ),
            FilterChip(
              selected: _panMode,
              avatar: const Icon(Icons.pan_tool_alt_outlined, size: 17),
              label: Text(s.panPhoto),
              onSelected: _sourceImage == null
                  ? null
                  : (v) => setState(() => _panMode = v),
            ),
            OutlinedButton.icon(
              onPressed: _sourceImage == null
                  ? null
                  : () {
                      _pushHistory();
                      setState(() => _fitCropToCanvas());
                    },
              icon: const Icon(Icons.crop_free, size: 17),
              label: Text(s.fitCanvas),
            ),
            OutlinedButton.icon(
              onPressed: _sourceImage == null
                  ? null
                  : () {
                      _pushHistory();
                      setState(() {
                        _viewScale = 1.0;
                        _viewTranslate = Offset.zero;
                      });
                    },
              icon: const Icon(Icons.restart_alt, size: 17),
              label: Text(s.resetZoom),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _buildFilterPresetChips(s),
        if (_sourceImage != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: '- Zoom',
                onPressed: _viewScale <= _minViewScale
                    ? null
                    : () {
                        _pushHistory();
                        _zoomAroundCenter(_viewScale - 0.25);
                      },
                icon: const Icon(Icons.remove_circle_outline, size: 20),
              ),
              Text(
                '${_viewScale.toStringAsFixed(2)}×',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white70,
                ),
              ),
              Expanded(
                child: Slider(
                  value: _viewScale.clamp(_minViewScale, 4.5),
                  min: _minViewScale,
                  max: 4.5,
                  onChangeStart: (_) => _pushHistory(),
                  onChanged: _zoomAroundCenter,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: '+ Zoom',
                onPressed: _viewScale >= 4.5
                    ? null
                    : () {
                        _pushHistory();
                        _zoomAroundCenter(_viewScale + 0.25);
                      },
                icon: const Icon(Icons.add_circle_outline, size: 20),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// Ô viết tay chống trượt tuyệt đối: khóa cuộn ListView ngay khi chạm + bắt sự kiện raw Listener (0px slop)
  Widget _buildHandwritingPad(
    AppStrings s, {
    required _NoteOverlayState note,
    required bool lightPaper,
    required bool clampIn240,
  }) {
    final padBg = lightPaper
        ? const Color(0xFFFAF7F0)
        : const Color(0xFF0A0E17);
    final hintCol = lightPaper ? Colors.black45 : Colors.white38;
    final allStrokes = _displayStrokesFor(note);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${s.penWidthLabel}: ${note.penWidth.toStringAsFixed(1)}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ),
            IconButton.filledTonal(
              visualDensity: VisualDensity.compact,
              tooltip: s.undoStrokeTip,
              onPressed: note.handStrokes.isEmpty
                  ? null
                  : () {
                      _pushHistory();
                      setState(() {
                        note.handStrokes = note.handStrokes.sublist(
                          0,
                          note.handStrokes.length - 1,
                        );
                        if (clampIn240) {
                          note.pos = _clampPosInside240Card(note);
                        }
                      });
                    },
              icon: const Icon(Icons.undo, size: 17),
            ),
            const SizedBox(width: 6),
            IconButton.filledTonal(
              visualDensity: VisualDensity.compact,
              tooltip: s.clearPadBtn,
              onPressed: note.handStrokes.isEmpty
                  ? null
                  : () {
                      _pushHistory();
                      setState(() => note.handStrokes = []);
                    },
              icon: const Icon(
                Icons.delete_sweep_outlined,
                size: 17,
                color: Colors.redAccent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        _wrapScrollLock(
          AspectRatio(
            aspectRatio: _padVirtualSize.width / _padVirtualSize.height,
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;

                Offset toPadSpace(Offset local) {
                  return Offset(
                    (local.dx / w * _padVirtualSize.width).clamp(
                      2.0,
                      _padVirtualSize.width - 2.0,
                    ),
                    (local.dy / h * _padVirtualSize.height).clamp(
                      2.0,
                      _padVirtualSize.height - 2.0,
                    ),
                  );
                }

                void finishStroke() {
                  final pts = _activeStrokePoints;
                  _activePenPointer = null;
                  if (pts != null && pts.isNotEmpty) {
                    setState(() {
                      note.handStrokes = [
                        ...note.handStrokes,
                        _HandStroke(
                          points: List<Offset>.from(pts),
                          color: note.textColor,
                          strokeWidth: note.penWidth,
                        ),
                      ];
                      _activeStrokePoints = null;
                      if (clampIn240) {
                        note.pos = _clampPosInside240Card(note);
                      }
                    });
                  } else {
                    setState(() => _activeStrokePoints = null);
                  }
                }

                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) {
                    if (_activePenPointer != null) return;
                    _activePenPointer = e.pointer;
                    _pushHistory();
                    setState(() {
                      _activeStrokePoints = [toPadSpace(e.localPosition)];
                    });
                  },
                  onPointerMove: (e) {
                    if (e.pointer != _activePenPointer) return;
                    final pts = _activeStrokePoints;
                    if (pts == null) return;
                    final next = toPadSpace(e.localPosition);
                    if ((next - pts.last).distance >= 0.55) {
                      setState(() => pts.add(next));
                    }
                  },
                  onPointerUp: (e) {
                    if (e.pointer != _activePenPointer) return;
                    finishStroke();
                  },
                  onPointerCancel: (e) {
                    if (e.pointer != _activePenPointer) return;
                    finishStroke();
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: padBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF00C2FF).withValues(alpha: 0.65),
                        width: 1.6,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          painter: _HandPadPainter(
                            strokes: allStrokes,
                            virtualPadSize: _padVirtualSize,
                            lightPaper: lightPaper,
                          ),
                        ),
                        if (allStrokes.isEmpty)
                          IgnorePointer(
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Text(
                                  s.handPadHint,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: hintCol,
                                    fontSize: 12.5,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 4),
        Slider(
          value: note.penWidth.clamp(1.5, 11.0),
          min: 1.5,
          max: 11.0,
          onChanged: (v) => setState(() => note.penWidth = v),
        ),
        Row(
          children: [
            Text(
              '${s.handScaleLabel}: ${note.handScale.toStringAsFixed(2)}×',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
            Expanded(
              child: Slider(
                value: note.handScale.clamp(0.35, 2.2),
                min: 0.35,
                max: 2.2,
                onChangeStart: (_) => _pushHistory(),
                onChanged: (v) {
                  setState(() {
                    note.handScale = v;
                    if (clampIn240) {
                      note.pos = _clampPosInside240Card(note);
                    }
                  });
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSharedNoteEditorControls(
    AppStrings s, {
    required _NoteOverlayState note,
    required bool lightPaper,
    required bool clampIn240,
    String? bannerText,
  }) {
    final modes = <MapEntry<String, String>>[
      MapEntry('sans', s.fontSans),
      MapEntry('serif', s.fontSerif),
      MapEntry('mono', s.fontMono),
      MapEntry('script', s.fontScript),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (bannerText != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF00C2FF).withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFF00C2FF).withValues(alpha: 0.28),
              ),
            ),
            child: Text(
              bannerText,
              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: modes.map((f) {
            return ChoiceChip(
              label: Text(f.value, style: const TextStyle(fontSize: 12)),
              selected: note.fontStyle == f.key,
              visualDensity: VisualDensity.compact,
              onSelected: (_) {
                _pushHistory();
                setState(() {
                  note.fontStyle = f.key;
                  _activePenPointer = null;
                  _activeStrokePoints = null;
                  if (clampIn240) {
                    note.pos = _clampPosInside240Card(note);
                  }
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        if (note.isHandwrite)
          _buildHandwritingPad(
            s,
            note: note,
            lightPaper: lightPaper,
            clampIn240: clampIn240,
          )
        else ...[
          TextField(
            controller: _textCtrl,
            decoration: InputDecoration(
              hintText: s.storyTextPh,
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: note.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _pushHistory();
                        _textCtrl.clear();
                        setState(() => note.text = '');
                      },
                    )
                  : null,
            ),
            onChanged: (v) {
              _pushHistoryBurst();
              setState(() {
                note.text = v;
                if (clampIn240) {
                  note.pos = _clampPosInside240Card(note);
                }
              });
            },
          ),
          Row(
            children: [
              Text(
                '${s.fontSizeLabel}: ${note.fontSize.round()}',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
              Expanded(
                child: Slider(
                  value: note.fontSize.clamp(10, 76),
                  min: 10,
                  max: 76,
                  onChangeStart: (_) => _pushHistory(),
                  onChanged: (v) {
                    setState(() {
                      note.fontSize = v;
                      if (clampIn240) {
                        note.pos = _clampPosInside240Card(note);
                      }
                    });
                  },
                ),
              ),
            ],
          ),
        ],
        Text(
          s.textColorLabel,
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        const SizedBox(height: 6),
        _buildColorPalette(
          presets: _presetTextColors,
          selected: note.textColor,
          onSelect: (c) {
            _pushHistory();
            setState(() => note.textColor = c);
          },
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(s.textBgToggle, style: const TextStyle(fontSize: 13)),
          value: note.textBg,
          onChanged: (v) {
            _pushHistory();
            setState(() => note.textBg = v);
          },
        ),
        if (note.textBg) ...[
          _buildColorPalette(
            presets: _presetBgColors,
            selected: note.textBgColor,
            onSelect: (c) {
              _pushHistory();
              setState(() => note.textBgColor = c);
            },
          ),
          Row(
            children: [
              Text(
                '${s.textBgRadiusLabel}: ${note.textBgRadius.round()}',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
              Expanded(
                child: Slider(
                  value: note.textBgRadius.clamp(0, 24),
                  min: 0,
                  max: 24,
                  onChangeStart: (_) => _pushHistory(),
                  onChanged: (v) => setState(() => note.textBgRadius = v),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildPhotoTextTools(AppStrings s) {
    final note = _activePhotoNote;
    return _buildSharedNoteEditorControls(
      s,
      note: note,
      lightPaper: _polaroid,
      clampIn240: _polaroid,
      bannerText: _polaroid
          ? s.polaroidSeparateBadge
          : s.freeNoteSeparateBadge,
    );
  }

  Widget _buildExportTools(AppStrings s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFilterPresetChips(s),
        const Divider(color: Colors.white10, height: 18),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(
            s.deepBlackTitle,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            s.deepBlackSub,
            style: const TextStyle(fontSize: 11.5, color: Colors.white54),
          ),
          value: _deepBlack,
          onChanged: (v) => setState(() => _deepBlack = v),
        ),
        const Divider(color: Colors.white10),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(
            s.hqSubsamplingTitle,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            s.hqSubsamplingSub,
            style: const TextStyle(fontSize: 11.5, color: Colors.white54),
          ),
          value: _hqChroma,
          onChanged: (v) => setState(() => _hqChroma = v),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: (_sourceImage == null || _exporting || widget.uploading)
                ? null
                : _showPreview240Dialog,
            icon: const Icon(Icons.visibility_outlined, size: 18),
            label: Text(s.preview240Btn),
          ),
        ),
      ],
    );
  }

  Widget _buildMiniGifStudio(AppStrings s, bool busy) {
    final hasAnim = _gifPreviewFrames.isNotEmpty && _gifPfaBytes != null;
    final kb = hasAnim ? (_gifPfaBytes!.length / 1024).toStringAsFixed(1) : '0';
    final gifStrokes = _displayStrokesFor(_gifPolaroidNote);

    Widget previewBox = Container(
      width: 244,
      height: 244,
      decoration: BoxDecoration(
        color: const Color(0xFF090B10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasAnim ? const Color(0xFF00C2FF) : Colors.white12,
          width: hasAnim ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          if (hasAnim)
            Image.memory(
              _gifPreviewFrames[_gifPlayIdx % _gifPreviewFrames.length],
              gaplessPlayback: true,
              fit: BoxFit.cover,
            )
          else
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.motion_photos_on_outlined,
                    size: 44,
                    color: Colors.white24,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.gifEmptyHint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          if (_gifPolaroid &&
              (gifStrokes.isNotEmpty || _gifPolaroidNote.text.trim().isNotEmpty))
            IgnorePointer(
              child: CustomPaint(
                painter: _GifPolaroidOverlayPainter(
                  note: _gifPolaroidNote,
                  strokes: gifStrokes,
                  refCardSpan: _refCardSpan,
                  highlightBox: _draggingGifOverlay,
                ),
              ),
            ),
          if (_buildingGif || _exporting)
            Container(
              color: Colors.black54,
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );

    // Khi bật khung Polaroid cho GIF: cho phép chạm & kéo chữ tự do khắp trong khung 240x240 mà không làm trượt trang
    if (_gifPolaroid) {
      previewBox = _wrapScrollLock(
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) {
            setState(() => _draggingGifOverlay = true);
          },
          onPanUpdate: (d) {
            setState(() {
              _gifPolaroidNote.pos += d.delta;
              _gifPolaroidNote.pos = _clampPosInside240Card(_gifPolaroidNote);
            });
          },
          onPanEnd: (_) => setState(() => _draggingGifOverlay = false),
          onPanCancel: () => setState(() => _draggingGifOverlay = false),
          child: previewBox,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : _pickAnimatedGifOrWebP,
                icon: const Icon(Icons.gif_box_outlined, size: 18),
                label: Text(
                  s.pickGifBtn,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : _pickMultiPhotosForGif,
                icon: const Icon(Icons.burst_mode_outlined, size: 18),
                label: Text(
                  s.pickMultiPhotosBtn,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Center(child: previewBox),
        if (hasAnim) ...[
          const SizedBox(height: 8),
          Center(
            child: Text(
              '${_gifPreviewFrames.length} frames • $kb / 300 KB • ${_gifDelayMs}ms/frame',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ),
        ],
        if (_gifPolaroid) ...[
          const SizedBox(height: 6),
          Center(
            child: Text(
              s.gifPolaroidDragHint,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF7CE7FF)),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          '${s.gifSpeedLabel}: ${_gifDelayMs}ms',
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        Slider(
          value: _gifDelayMs.toDouble().clamp(60, 500),
          min: 60,
          max: 500,
          divisions: 22,
          onChanged: busy ? null : (v) => _updateGifDelayFast(v.round()),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              '${s.gifMaxFramesLabel}: ',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [6, 8, 10, 12, 16].map((cnt) {
                  return ChoiceChip(
                    label: Text('$cnt', style: const TextStyle(fontSize: 11.5)),
                    selected: _gifMaxFrames == cnt,
                    visualDensity: VisualDensity.compact,
                    onSelected: busy
                        ? null
                        : (_) {
                            setState(() => _gifMaxFrames = cnt);
                            _rebuildMiniGif();
                          },
                  );
                }).toList(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChip(
              selected: _gifPolaroid,
              label: Text(s.polaroidChip),
              onSelected: busy ? null : _toggleGifPolaroid,
            ),
            FilterChip(
              selected: _deepBlack,
              label: const Text('✨ IPS Deep Black'),
              onSelected: busy
                  ? null
                  : (v) {
                      setState(() => _deepBlack = v);
                      _rebuildMiniGif();
                    },
            ),
          ],
        ),
        const SizedBox(height: 10),
        _buildFilterPresetChips(s, triggerGifRebuild: true),

        const SizedBox(height: 12),
        Text(
          s.gifFramingLabel,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.white70,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: Text(s.gifFrameTop, style: const TextStyle(fontSize: 11.5)),
              selected: _gifPanY <= -0.7,
              visualDensity: VisualDensity.compact,
              onSelected: busy
                  ? null
                  : (_) {
                      setState(() => _gifPanY = -0.85);
                      _rebuildMiniGif();
                    },
            ),
            ChoiceChip(
              label: Text(
                s.gifFrameCenter,
                style: const TextStyle(fontSize: 11.5),
              ),
              selected: _gifPanY.abs() < 0.25 && _gifPanX.abs() < 0.25,
              visualDensity: VisualDensity.compact,
              onSelected: busy
                  ? null
                  : (_) {
                      setState(() {
                        _gifPanX = 0.0;
                        _gifPanY = 0.0;
                      });
                      _rebuildMiniGif();
                    },
            ),
            ChoiceChip(
              label: Text(
                s.gifFrameBottom,
                style: const TextStyle(fontSize: 11.5),
              ),
              selected: _gifPanY >= 0.7,
              visualDensity: VisualDensity.compact,
              onSelected: busy
                  ? null
                  : (_) {
                      setState(() => _gifPanY = 0.85);
                      _rebuildMiniGif();
                    },
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${s.gifZoomLabel}: ${_gifZoom.toStringAsFixed(2)}×',
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        Slider(
          value: _gifZoom.clamp(1.0, 2.5),
          min: 1.0,
          max: 2.5,
          onChanged: busy ? null : (v) => setState(() => _gifZoom = v),
          onChangeEnd: busy ? null : (_) => _rebuildMiniGif(),
        ),
        Text(
          '${s.gifPanYLabel}: ${(_gifPanY * 100).round()}%',
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        Slider(
          value: _gifPanY.clamp(-1.0, 1.0),
          min: -1.0,
          max: 1.0,
          onChanged: busy ? null : (v) => setState(() => _gifPanY = v),
          onChangeEnd: busy ? null : (_) => _rebuildMiniGif(),
        ),
        if (_gifZoom > 1.02) ...[
          Text(
            '${s.gifPanXLabel}: ${(_gifPanX * 100).round()}%',
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
          Slider(
            value: _gifPanX.clamp(-1.0, 1.0),
            min: -1.0,
            max: 1.0,
            onChanged: busy ? null : (v) => setState(() => _gifPanX = v),
            onChangeEnd: busy ? null : (_) => _rebuildMiniGif(),
          ),
        ],

        // Đúng yêu cầu: Chỉ khi bật khung Polaroid ở chế độ GIF mới hiện bộ công cụ viết chữ / ký tên!
        if (_gifPolaroid) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFF00C2FF).withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.gifPolaroidNoteTitle,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF7CE7FF),
                  ),
                ),
                const SizedBox(height: 8),
                _buildSharedNoteEditorControls(
                  s,
                  note: _gifPolaroidNote,
                  lightPaper: true,
                  clampIn240: true,
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 14),
        if (widget.uploading) ...[
          LinearProgressIndicator(
            value: widget.uploadProgress.clamp(0.0, 1.0),
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: (!hasAnim || busy || !widget.canUpload)
                    ? null
                    : () => _handleSendGif(remote: false),
                icon: (widget.uploading || _exporting)
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : const Icon(Icons.bolt),
                label: Text(
                  widget.uploading
                      ? s.uploadingPct((widget.uploadProgress * 100).round().clamp(0, 100))
                      : (widget.canUpload
                            ? s.sendGifToFrame
                            : s.connectToUpload),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (widget.canSendRemote) ...[
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: (!hasAnim || busy)
                    ? null
                    : () => _handleSendGif(remote: true),
                icon: widget.sendingRemote
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cloud_upload_outlined, size: 18),
                label: Text(
                  widget.sendingRemote ? s.sendingRemote : s.sendRemoteBtn,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final busy =
        _loadingImage ||
        _exporting ||
        _buildingGif ||
        widget.uploading ||
        widget.sendingRemote;

    final activePhotoNote = _activePhotoNote;
    final photoPlacement = _photoNoteVirtualPlacement();
    final photoOverlayBox =
        (_sourceImage != null &&
            (_toolTab == 1 || _dragTarget == _DragTarget.overlay))
        ? _computePhotoOverlayHitBox()
        : Rect.zero;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: glossyCardDecoration(radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Chuyển giữa Ảnh tĩnh/Polaroid và Ảnh động Mini GIF
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 0,
                  label: Text(
                    s.modePhotoStudio,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text(
                    s.modeMiniGif,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
              selected: {_editorMode},
              onSelectionChanged: (set) {
                _releaseAllPointerLocks();
                setState(() {
                  _editorMode = set.first;
                  _syncTextCtrlToActiveNote();
                });
                if (_editorMode == 1) {
                  _restartGifPreviewTimer();
                } else {
                  _gifTimer?.cancel();
                }
              },
            ),
          ),

          const SizedBox(height: 12),

          if (_editorMode == 1)
            _buildMiniGifStudio(s, busy)
          else ...[
            // 1. Pick photo + Undo/Redo bar
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(s.pickGallery),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: Text(s.pickCamera),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  onPressed: (_undoStack.isEmpty || busy) ? null : _undo,
                  tooltip: 'Undo',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.undo, size: 18),
                ),
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  onPressed: (_redoStack.isEmpty || busy) ? null : _redo,
                  tooltip: 'Redo',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.redo, size: 18),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // 2. Interactive 1:1 WYSIWYG Canvas (bọc khóa cuộn ListView chống trượt trang)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: LayoutBuilder(
                    builder: (ctx, constraints) {
                      final boxSize = constraints.maxWidth;
                      return _wrapScrollLock(
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTapDown: (d) =>
                              _lastDoubleTapLocal = d.localPosition,
                          onDoubleTap: () => _onCanvasDoubleTap(boxSize),
                          onScaleStart: (d) => _onScaleStart(d, boxSize),
                          onScaleUpdate: (d) => _onScaleUpdate(d, boxSize),
                          onScaleEnd: _onScaleEnd,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF090B10),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.1),
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (_sourceImage != null)
                                  CustomPaint(
                                    painter: _StoryCanvasPainter(
                                      image: _sourceImage!,
                                      rotationQuarter: _rotationQuarter,
                                      sel: _sel,
                                      viewScale: _viewScale,
                                      viewTranslate: _viewTranslate,
                                      virtualSize: _virtualSize,
                                      polaroid: _polaroid,
                                      colorPreset: _colorPreset,
                                      showGrid:
                                          _dragTarget != _DragTarget.none ||
                                          _wasMultiTouch,
                                      activeDragTarget: _dragTarget,
                                      overlayHighlightBox: photoOverlayBox,
                                      isHandwriteMode:
                                          activePhotoNote.isHandwrite,
                                      handStrokes: _displayStrokesFor(
                                        activePhotoNote,
                                      ),
                                      handScale:
                                          activePhotoNote.handScale *
                                          photoPlacement.scaleFactor,
                                      text: activePhotoNote.text,
                                      textPos: photoPlacement.virtPos,
                                      fontSize:
                                          activePhotoNote.fontSize *
                                          photoPlacement.scaleFactor,
                                      fontStyle: activePhotoNote.fontStyle,
                                      textColor: activePhotoNote.textColor,
                                      textBg: activePhotoNote.textBg,
                                      textBgColor: activePhotoNote.textBgColor,
                                      textBgRadius:
                                          activePhotoNote.textBgRadius *
                                          photoPlacement.scaleFactor,
                                      overlayScaleFactor:
                                          photoPlacement.scaleFactor,
                                    ),
                                  )
                                else
                                  Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.crop_original_rounded,
                                            size: 46,
                                            color: Colors.white24,
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            s.canvasEmptyHint,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                if (_loadingImage || _exporting)
                                  Container(
                                    color: Colors.black54,
                                    child: const Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),

            const SizedBox(height: 8),
            Text(
              s.editorGestureTip,
              style: const TextStyle(fontSize: 11.5, color: Colors.white54),
            ),

            const SizedBox(height: 12),

            // 3. Segmented Tool Selector
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: 0,
                    icon: const Icon(Icons.crop, size: 17),
                    label: Text(
                      s.toolCrop,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: const Icon(Icons.draw_outlined, size: 17),
                    label: Text(
                      _polaroid ? s.toolPolaroidText : s.toolText,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  ButtonSegment(
                    value: 2,
                    icon: const Icon(Icons.auto_fix_high, size: 17),
                    label: Text(
                      s.toolExport,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
                selected: {_toolTab},
                onSelectionChanged: (set) => setState(() {
                  _toolTab = set.first;
                  _syncTextCtrlToActiveNote();
                }),
              ),
            ),

            const SizedBox(height: 12),

            if (_toolTab == 0)
              _buildCropTools(s)
            else if (_toolTab == 1)
              _buildPhotoTextTools(s)
            else
              _buildExportTools(s),

            const SizedBox(height: 14),
            if (widget.uploading) ...[
              LinearProgressIndicator(
                value: widget.uploadProgress.clamp(0.0, 1.0),
                minHeight: 6,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 8),
            ],

            // 4. Primary Send Actions (LAN + Remote Internet)
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed:
                        (_sourceImage == null || busy || !widget.canUpload)
                            ? null
                            : () => _handleSendPhoto(remote: false),
                    icon: (widget.uploading || _exporting)
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(Icons.bolt),
                    label: Text(
                      widget.uploading
                          ? s.uploadingPct((widget.uploadProgress * 100).round().clamp(0, 100))
                          : (widget.canUpload
                                ? s.sendToFrame
                                : s.connectToUpload),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (widget.canSendRemote) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: (_sourceImage == null || busy)
                        ? null
                        : () => _handleSendPhoto(remote: true),
                    icon: widget.sendingRemote
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_upload_outlined, size: 18),
                    label: Text(
                      widget.sendingRemote ? s.sendingRemote : s.sendRemoteBtn,
                    ),
                  ),
                ],
                if (_sourceImage != null) ...[
                  const SizedBox(width: 6),
                  IconButton.outlined(
                    onPressed: busy ? null : _showPreview240Dialog,
                    tooltip: s.preview240Btn,
                    icon: const Icon(Icons.visibility_outlined),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

void _drawSmoothStrokePath(
  Canvas canvas,
  List<Offset> points,
  Paint paint, {
  Offset translate = Offset.zero,
  double scale = 1.0,
}) {
  if (points.isEmpty) return;
  Offset tr(Offset p) => translate + p * scale;

  if (points.length == 1) {
    final c = tr(points.first);
    canvas.drawCircle(
      c,
      paint.strokeWidth / 2.0,
      Paint()
        ..color = paint.color
        ..style = PaintingStyle.fill,
    );
    return;
  }

  final path = Path();
  final p0 = tr(points.first);
  path.moveTo(p0.dx, p0.dy);

  for (int i = 1; i < points.length - 1; i++) {
    final cur = tr(points[i]);
    final next = tr(points[i + 1]);
    final mid = Offset((cur.dx + next.dx) / 2.0, (cur.dy + next.dy) / 2.0);
    path.quadraticBezierTo(cur.dx, cur.dy, mid.dx, mid.dy);
  }
  final last = tr(points.last);
  path.lineTo(last.dx, last.dy);

  canvas.drawPath(path, paint);
}

class _HandPadPainter extends CustomPainter {
  final List<_HandStroke> strokes;
  final Size virtualPadSize;
  final bool lightPaper;

  const _HandPadPainter({
    required this.strokes,
    required this.virtualPadSize,
    this.lightPaper = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / virtualPadSize.width;

    final lineY = size.height * 0.72;
    final guidePaint = Paint()
      ..color = lightPaper
          ? Colors.black.withValues(alpha: 0.12)
          : Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(14, lineY),
      Offset(size.width - 14, lineY),
      guidePaint,
    );

    for (final st in strokes) {
      final paint = Paint()
        ..color = st.color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = st.strokeWidth * sx
        ..isAntiAlias = true;
      _drawSmoothStrokePath(canvas, st.points, paint, scale: sx);
    }
  }

  @override
  bool shouldRepaint(covariant _HandPadPainter oldDelegate) => true;
}

class _GifPolaroidOverlayPainter extends CustomPainter {
  final _NoteOverlayState note;
  final List<_HandStroke> strokes;
  final double refCardSpan;
  final bool highlightBox;

  const _GifPolaroidOverlayPainter({
    required this.note,
    required this.strokes,
    required this.refCardSpan,
    required this.highlightBox,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final kBox = size.width / 240.0;
    final scaleToBox = (240.0 / refCardSpan) * kBox;
    final drawPos = note.pos * kBox;

    if (note.isHandwrite && strokes.isNotEmpty) {
      _StoryCanvasPainter.drawHandwritingOverlay(
        canvas: canvas,
        strokes: strokes,
        pos: drawPos,
        handScale: note.handScale * scaleToBox,
        showBg: note.textBg,
        bgColor: note.textBgColor,
        bgRadius: note.textBgRadius * scaleToBox,
        canvasScale: scaleToBox,
        softShadow: false,
      );
    } else if (!note.isHandwrite && note.text.trim().isNotEmpty) {
      _StoryCanvasPainter.drawStoryText(
        canvas: canvas,
        text: note.text,
        pos: drawPos,
        fontSize: max(6.0, note.fontSize * scaleToBox),
        fontStyle: note.fontStyle,
        textColor: note.textColor,
        showBg: note.textBg,
        bgColor: note.textBgColor,
        bgRadius: note.textBgRadius * scaleToBox,
        scaleFactor: scaleToBox,
        softShadow: false,
      );
    }

    if (highlightBox) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = const Color(0xFF00C2FF).withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GifPolaroidOverlayPainter oldDelegate) => true;
}

class _StoryCanvasPainter extends CustomPainter {
  final ui.Image image;
  final int rotationQuarter;
  final Rect sel;
  final double viewScale;
  final Offset viewTranslate;
  final double virtualSize;
  final bool polaroid;
  final ColorPreset colorPreset;
  final bool showGrid;
  final _DragTarget activeDragTarget;
  final Rect overlayHighlightBox;
  final bool isHandwriteMode;
  final List<_HandStroke> handStrokes;
  final double handScale;
  final String text;
  final Offset textPos;
  final double fontSize;
  final String fontStyle;
  final Color textColor;
  final bool textBg;
  final Color textBgColor;
  final double textBgRadius;
  final double overlayScaleFactor;

  const _StoryCanvasPainter({
    required this.image,
    required this.rotationQuarter,
    required this.sel,
    required this.viewScale,
    required this.viewTranslate,
    required this.virtualSize,
    required this.polaroid,
    required this.colorPreset,
    required this.showGrid,
    required this.activeDragTarget,
    required this.overlayHighlightBox,
    required this.isHandwriteMode,
    required this.handStrokes,
    required this.handScale,
    required this.text,
    required this.textPos,
    required this.fontSize,
    required this.fontStyle,
    required this.textColor,
    required this.textBg,
    required this.textBgColor,
    required this.textBgRadius,
    required this.overlayScaleFactor,
  });

  static void drawTransformedPhoto({
    required Canvas canvas,
    required ui.Image image,
    required int rotationQuarter,
    required double viewScale,
    required Offset viewTranslate,
    required double virtualSize,
    required Offset originOffset,
    required double scaleFactor,
    ColorPreset colorPreset = ColorPreset.none,
  }) {
    final swap = (rotationQuarter % 2) != 0;
    final iw = (swap ? image.height : image.width).toDouble();
    final ih = (swap ? image.width : image.height).toDouble();
    final ar = iw / ih;

    double dw, dh;
    if (ar > 1.0) {
      dh = virtualSize;
      dw = dh * ar;
    } else {
      dw = virtualSize;
      dh = dw / ar;
    }
    final dx = (virtualSize - dw) / 2.0;
    final dy = (virtualSize - dh) / 2.0;

    final rx =
        originOffset.dx + (viewTranslate.dx + viewScale * dx) * scaleFactor;
    final ry =
        originOffset.dy + (viewTranslate.dy + viewScale * dy) * scaleFactor;
    final rw = viewScale * dw * scaleFactor;
    final rh = viewScale * dh * scaleFactor;

    canvas.save();
    canvas.translate(rx + rw / 2.0, ry + rh / 2.0);
    canvas.rotate((rotationQuarter % 4) * (pi / 2.0));

    final drawW = swap ? rh : rw;
    final drawH = swap ? rw : rh;
    final dstRect = Rect.fromCenter(
      center: Offset.zero,
      width: drawW,
      height: drawH,
    );
    final srcRect = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );

    final matrix = colorMatrixForPreset(colorPreset);
    final paint = Paint()
      ..filterQuality = FilterQuality.high
      ..isAntiAlias = true;
    if (matrix != null) {
      paint.colorFilter = ColorFilter.matrix(matrix);
    }

    canvas.drawImageRect(image, srcRect, dstRect, paint);
    canvas.restore();
  }

  static void drawStoryText({
    required Canvas canvas,
    required String text,
    required Offset pos,
    required double fontSize,
    required String fontStyle,
    required Color textColor,
    required bool showBg,
    required Color bgColor,
    required double bgRadius,
    required double scaleFactor,
    bool softShadow = true,
  }) {
    if (text.trim().isEmpty) return;

    final shadowOff = max(1.0, 2.0 * scaleFactor);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: _StoryEditorCardState._buildOverlayTextStyle(
          fontStyle: fontStyle,
          fontSize: fontSize,
          color: textColor,
          shadows: softShadow
              ? [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.65),
                    offset: Offset(shadowOff, shadowOff),
                    blurRadius: shadowOff,
                  ),
                ]
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final padX = 8.0 * scaleFactor;
    final padY = 5.0 * scaleFactor;
    if (showBg) {
      final boxRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          pos.dx - padX,
          pos.dy - padY,
          tp.width + padX * 2,
          tp.height + padY * 2,
        ),
        Radius.circular(max(0.0, bgRadius)),
      );
      canvas.drawRRect(
        boxRect,
        Paint()..color = bgColor.withValues(alpha: 0.88),
      );
    }

    tp.paint(canvas, pos);
  }

  static void drawHandwritingOverlay({
    required Canvas canvas,
    required List<_HandStroke> strokes,
    required Offset pos,
    required double handScale,
    required bool showBg,
    required Color bgColor,
    required double bgRadius,
    required double canvasScale,
    bool softShadow = true,
  }) {
    final raw = _StoryEditorCardState._computeStrokesRawBounds(strokes);
    if (raw == null) return;

    final padX = 8.0 * canvasScale;
    final padY = 6.0 * canvasScale;
    final boxW = raw.width * handScale + padX * 2;
    final boxH = raw.height * handScale + padY * 2;

    if (showBg) {
      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(pos.dx - padX, pos.dy - padY, boxW, boxH),
        Radius.circular(max(0.0, bgRadius)),
      );
      canvas.drawRRect(
        rrect,
        Paint()..color = bgColor.withValues(alpha: 0.88),
      );
    }

    final origin = pos - Offset(raw.left * handScale, raw.top * handScale);
    final shadowOff = Offset(
      max(0.8, 1.5 * canvasScale),
      max(0.8, 1.5 * canvasScale),
    );

    for (final st in strokes) {
      final sw = max(1.0, st.strokeWidth * handScale);
      if (softShadow) {
        final shadowPaint = Paint()
          ..color = Colors.black.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = sw
          ..isAntiAlias = true;
        _drawSmoothStrokePath(
          canvas,
          st.points,
          shadowPaint,
          translate: origin + shadowOff,
          scale: handScale,
        );
      }

      final inkPaint = Paint()
        ..color = st.color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = sw
        ..isAntiAlias = true;
      _drawSmoothStrokePath(
        canvas,
        st.points,
        inkPaint,
        translate: origin,
        scale: handScale,
      );
    }
  }

  static void _drawCornerBracket(
    Canvas canvas, {
    required Offset vertex,
    required double dxSign,
    required double dySign,
    required double armLen,
    required bool active,
  }) {
    final path = Path()
      ..moveTo(vertex.dx + dxSign * armLen, vertex.dy)
      ..lineTo(vertex.dx, vertex.dy)
      ..lineTo(vertex.dx, vertex.dy + dySign * armLen);

    // Viền nền tối tạo độ tương phản rõ trên ảnh trắng/Polaroid
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF090B10).withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = active ? 8.5 : 7.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    if (active) {
      canvas.drawCircle(
        vertex,
        14,
        Paint()..color = const Color(0xFF00E5FF).withValues(alpha: 0.25),
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = active ? const Color(0xFF7CE7FF) : const Color(0xFF00C2FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = active ? 5.5 : 4.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / virtualSize;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF090B10),
    );

    // 1. Ảnh gốc + bộ lọc màu nhanh
    drawTransformedPhoto(
      canvas: canvas,
      image: image,
      rotationQuarter: rotationQuarter,
      viewScale: viewScale,
      viewTranslate: viewTranslate,
      virtualSize: virtualSize,
      originOffset: Offset.zero,
      scaleFactor: k,
      colorPreset: colorPreset,
    );

    final sRect = Rect.fromLTWH(
      sel.left * k,
      sel.top * k,
      sel.width * k,
      sel.height * k,
    );

    // 2. Viền giấy Polaroid trắng kem bên trong vùng cắt (nếu bật)
    if (polaroid) {
      final sidePad = sRect.width * (PolaroidMetrics.padSide / 240.0);
      final topPad = sRect.height * (PolaroidMetrics.padTop / 240.0);
      final botPad = sRect.height * (PolaroidMetrics.padBottom / 240.0);
      final inner = Rect.fromLTRB(
        sRect.left + sidePad,
        sRect.top + topPad,
        sRect.right - sidePad,
        sRect.bottom - botPad,
      );
      final paperPaint = Paint()..color = const Color(0xFFFAF7F0);
      canvas.drawRect(
        Rect.fromLTRB(sRect.left, sRect.top, sRect.right, inner.top),
        paperPaint,
      );
      canvas.drawRect(
        Rect.fromLTRB(sRect.left, inner.top, inner.left, inner.bottom),
        paperPaint,
      );
      canvas.drawRect(
        Rect.fromLTRB(inner.right, inner.top, sRect.right, inner.bottom),
        paperPaint,
      );
      canvas.drawRect(
        Rect.fromLTRB(sRect.left, inner.bottom, sRect.right, sRect.bottom),
        paperPaint,
      );
      canvas.drawRect(
        inner,
        Paint()
          ..color = const Color(0xFFD8D3C8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    // 3. Lớp phủ tối bên ngoài vùng cắt vuông
    final maskPaint = Paint()..color = Colors.black.withValues(alpha: 0.58);
    canvas.drawRect(Rect.fromLTRB(0, 0, size.width, sRect.top), maskPaint);
    canvas.drawRect(
      Rect.fromLTRB(0, sRect.top, sRect.left, sRect.bottom),
      maskPaint,
    );
    canvas.drawRect(
      Rect.fromLTRB(sRect.right, sRect.top, size.width, sRect.bottom),
      maskPaint,
    );
    canvas.drawRect(
      Rect.fromLTRB(0, sRect.bottom, size.width, size.height),
      maskPaint,
    );

    // 4. Chữ kỷ niệm hoặc nét viết tay (nếu đang bật Polaroid thì cắt gọn trong viền Polaroid)
    if (polaroid) {
      canvas.save();
      canvas.clipRect(sRect);
    }
    if (isHandwriteMode && handStrokes.isNotEmpty) {
      drawHandwritingOverlay(
        canvas: canvas,
        strokes: handStrokes,
        pos: textPos * k,
        handScale: handScale * k,
        showBg: textBg,
        bgColor: textBgColor,
        bgRadius: textBgRadius * k,
        canvasScale: overlayScaleFactor * k,
        softShadow: !polaroid,
      );
    } else if (!isHandwriteMode && text.trim().isNotEmpty) {
      drawStoryText(
        canvas: canvas,
        text: text,
        pos: textPos * k,
        fontSize: fontSize * k,
        fontStyle: fontStyle,
        textColor: textColor,
        showBg: textBg,
        bgColor: textBgColor,
        bgRadius: textBgRadius * k,
        scaleFactor: overlayScaleFactor * k,
        softShadow: !polaroid,
      );
    }
    if (polaroid) {
      canvas.restore();
    }

    // Viền gợi ý vùng kéo chữ khi đang ở tab Chữ hoặc đang kéo chữ
    if (!overlayHighlightBox.isEmpty) {
      final hb = Rect.fromLTWH(
        overlayHighlightBox.left * k,
        overlayHighlightBox.top * k,
        overlayHighlightBox.width * k,
        overlayHighlightBox.height * k,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(hb, const Radius.circular(6)),
        Paint()
          ..color = const Color(0xFF00E5FF).withValues(
            alpha: activeDragTarget == _DragTarget.overlay ? 0.85 : 0.45,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }

    // 5. Lưới bố cục 1/3 khi đang kéo
    if (showGrid) {
      final gridPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.28)
        ..strokeWidth = 1;
      for (int i = 1; i <= 2; i++) {
        final gx = sRect.left + sRect.width * (i / 3.0);
        final gy = sRect.top + sRect.height * (i / 3.0);
        canvas.drawLine(
          Offset(gx, sRect.top),
          Offset(gx, sRect.bottom),
          gridPaint,
        );
        canvas.drawLine(
          Offset(sRect.left, gy),
          Offset(sRect.right, gy),
          gridPaint,
        );
      }
    }

    // 6. Viền khung cắt + 4 tay nắm góc chữ L lớn dễ kéo
    canvas.drawRect(
      sRect,
      Paint()
        ..color = const Color(0xFF00C2FF).withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    final armLen = min(22.0, sRect.width * 0.22);
    _drawCornerBracket(
      canvas,
      vertex: sRect.topLeft,
      dxSign: 1,
      dySign: 1,
      armLen: armLen,
      active: activeDragTarget == _DragTarget.tl,
    );
    _drawCornerBracket(
      canvas,
      vertex: sRect.topRight,
      dxSign: -1,
      dySign: 1,
      armLen: armLen,
      active: activeDragTarget == _DragTarget.tr,
    );
    _drawCornerBracket(
      canvas,
      vertex: sRect.bottomLeft,
      dxSign: 1,
      dySign: -1,
      armLen: armLen,
      active: activeDragTarget == _DragTarget.bl,
    );
    _drawCornerBracket(
      canvas,
      vertex: sRect.bottomRight,
      dxSign: -1,
      dySign: -1,
      armLen: armLen,
      active: activeDragTarget == _DragTarget.br,
    );
  }

  @override
  bool shouldRepaint(covariant _StoryCanvasPainter old) => true;
}

class _HsvColorPickerDialog extends StatefulWidget {
  final AppStrings s;
  final Color initialColor;

  const _HsvColorPickerDialog({
    required this.s,
    required this.initialColor,
  });

  @override
  State<_HsvColorPickerDialog> createState() => _HsvColorPickerDialogState();
}

class _HsvColorPickerDialogState extends State<_HsvColorPickerDialog> {
  late HSVColor _hsv;
  late TextEditingController _hexCtrl;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor);
    _hexCtrl = TextEditingController(text: _colorToHex(widget.initialColor));
  }

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  static String _colorToHex(Color c) {
    final rgb = c.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  void _updateHsv(HSVColor next) {
    setState(() {
      _hsv = next;
      _hexCtrl.text = _colorToHex(next.toColor());
    });
  }

  void _onHexChanged(String raw) {
    final cleaned = raw.trim().replaceAll('#', '');
    if (cleaned.length == 6) {
      final val = int.tryParse(cleaned, radix: 16);
      if (val != null) {
        setState(() {
          _hsv = HSVColor.fromColor(Color(0xFF000000 | val));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final curColor = _hsv.toColor();
    final pureHueColor = HSVColor.fromAHSV(1.0, _hsv.hue, 1.0, 1.0).toColor();

    return AlertDialog(
      backgroundColor: const Color(0xFF131721),
      title: Text(
        widget.s.customColorTitle,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 170,
              width: double.infinity,
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final w = constraints.maxWidth;
                  final h = constraints.maxHeight;

                  void handleTouch(Offset local) {
                    final sat = (local.dx / w).clamp(0.0, 1.0);
                    final val = (1.0 - local.dy / h).clamp(0.0, 1.0);
                    _updateHsv(_hsv.withSaturation(sat).withValue(val));
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanDown: (d) => handleTouch(d.localPosition),
                    onPanUpdate: (d) => handleTouch(d.localPosition),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Colors.white, pureHueColor],
                              ),
                            ),
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black],
                              ),
                            ),
                          ),
                          Positioned(
                            left: (_hsv.saturation * w - 9).clamp(0.0, w - 18),
                            top: ((1.0 - _hsv.value) * h - 9).clamp(
                              0.0,
                              h - 18,
                            ),
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: curColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2.5,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black54,
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            Container(
              height: 22,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFFF0000),
                    Color(0xFFFFFF00),
                    Color(0xFF00FF00),
                    Color(0xFF00FFFF),
                    Color(0xFF0000FF),
                    Color(0xFFFF00FF),
                    Color(0xFFFF0000),
                  ],
                ),
              ),
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 22,
                  activeTrackColor: Colors.transparent,
                  inactiveTrackColor: Colors.transparent,
                  thumbColor: Colors.white,
                  overlayShape: SliderComponentShape.noOverlay,
                ),
                child: Slider(
                  value: _hsv.hue.clamp(0.0, 360.0),
                  min: 0.0,
                  max: 360.0,
                  onChanged: (h) => _updateHsv(_hsv.withHue(h)),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: curColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white24),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _hexCtrl,
                    maxLength: 7,
                    onChanged: _onHexChanged,
                    decoration: InputDecoration(
                      labelText: widget.s.hexLabel,
                      counterText: '',
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.s.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, curColor),
          child: Text(widget.s.applyColorBtn),
        ),
      ],
    );
  }
}
