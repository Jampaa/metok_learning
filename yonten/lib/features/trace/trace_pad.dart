import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../theme/colors.dart';
import 'trace_target.dart';

/// One line of ink: resampled points and the pen width at each.
class InkStroke {
  InkStroke();

  final points = <Offset>[];
  final widths = <double>[];
}

/// The child's strokes on a [TracePad]. Undo drops the last stroke.
class TraceController extends ChangeNotifier {
  final _strokes = <InkStroke>[];

  List<InkStroke> get strokes => List.unmodifiable(_strokes);
  bool get isEmpty => _strokes.isEmpty;

  /// The ink's center lines, for scoring.
  List<List<Offset>> get centerlines => [for (final s in _strokes) s.points];

  void _start(InkStroke s) {
    _strokes.add(s);
    notifyListeners();
  }

  void _changed() => notifyListeners();

  void undo() {
    if (_strokes.isEmpty) return;
    _strokes.removeLast();
    notifyListeners();
  }

  void clear() {
    if (_strokes.isEmpty) return;
    _strokes.clear();
    notifyListeners();
  }
}

/// Where the child traces (D63): the target as a light ghost, the ink on
/// top, and, after a check, soft dots along the parts not traced yet.
///
/// Input: one finger or stylus at a time. A second touch while drawing is
/// ignored, and so is a touch with a palm-sized contact. Once a stylus has
/// been used, plain touches are treated as a resting hand and ignored.
class TracePad extends StatefulWidget {
  const TracePad({
    super.key,
    required this.target,
    required this.controller,
    required this.inkWidth,
    this.missed = const [],
    this.onStrokeStart,
    this.onSize,
  });

  final TraceTarget target;
  final TraceController controller;

  /// Base pen width in logical px; fast lines draw a little thinner.
  final double inkWidth;
  final List<Offset> missed;
  final VoidCallback? onStrokeStart;

  /// Told the pad's size whenever it changes, so the scoring mask can be
  /// built for exactly this layout.
  final ValueChanged<Size>? onSize;

  /// Spacing of resampled points, logical px.
  static const spacing = 2.5;

  /// Touch contacts larger than this (radius, logical px) count as a palm.
  static const palmRadius = 28.0;

  @override
  State<TracePad> createState() => _TracePadState();
}

class _TracePadState extends State<TracePad> {
  int? _pointer;
  bool _sawStylus = false;
  InkStroke? _stroke;
  Offset _smooth = Offset.zero;
  Offset _lastRaw = Offset.zero;
  Duration _lastTime = Duration.zero;
  double _width = 0;
  Size? _size;

  bool _isPalm(PointerEvent e) =>
      e.radiusMajor > TracePad.palmRadius ||
      (_sawStylus && e.kind == PointerDeviceKind.touch);

  void _down(PointerDownEvent e) {
    if (_pointer != null) return; // a second touch: ignore it
    if (e.kind == PointerDeviceKind.stylus ||
        e.kind == PointerDeviceKind.invertedStylus) {
      _sawStylus = true;
    } else if (_isPalm(e)) {
      return;
    }
    _pointer = e.pointer;
    _smooth = e.localPosition;
    _lastRaw = e.localPosition;
    _lastTime = e.timeStamp;
    _width = widget.inkWidth;
    final s = InkStroke()
      ..points.add(e.localPosition)
      ..widths.add(_width);
    _stroke = s;
    widget.onStrokeStart?.call();
    widget.controller._start(s);
  }

  void _move(PointerMoveEvent e) {
    final s = _stroke;
    if (e.pointer != _pointer || s == null) return;
    // Light smoothing takes out finger jitter without visible lag.
    _smooth = Offset.lerp(_smooth, e.localPosition, 0.55)!;

    // Faster lines are a little thinner, like a brush.
    final dt = math.max(1, (e.timeStamp - _lastTime).inMilliseconds);
    final speed = (e.localPosition - _lastRaw).distance / dt;
    _lastRaw = e.localPosition;
    _lastTime = e.timeStamp;
    final target = widget.inkWidth * (1.15 - 0.35 * (speed / 1.8).clamp(0.0, 1.0));
    _width += (target - _width) * 0.25;

    if (_resampleTo(s, _smooth)) widget.controller._changed();
  }

  /// Adds evenly spaced points from the stroke's end towards [p].
  bool _resampleTo(InkStroke s, Offset p) {
    var added = false;
    var last = s.points.last;
    var d = (p - last).distance;
    while (d >= TracePad.spacing) {
      last = last + (p - last) * (TracePad.spacing / d);
      s.points.add(last);
      s.widths.add(_width);
      d = (p - last).distance;
      added = true;
    }
    return added;
  }

  void _end(PointerEvent e) {
    final s = _stroke;
    if (e.pointer != _pointer || s == null) return;
    if ((e.localPosition - s.points.last).distance > 0.5) {
      _resampleTo(s, e.localPosition);
      s.points.add(e.localPosition);
      s.widths.add(_width);
    }
    _pointer = null;
    _stroke = null;
    widget.controller._changed();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final size = c.biggest;
      if (size != _size) {
        _size = size;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onSize?.call(size);
        });
      }
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _end,
        onPointerCancel: _end,
        child: RepaintBoundary(
          child: CustomPaint(
            size: size,
            painter: _TracePainter(
              target: widget.target,
              controller: widget.controller,
              missed: widget.missed,
              dot: widget.inkWidth * 0.22,
            ),
          ),
        ),
      );
    });
  }
}

class _TracePainter extends CustomPainter {
  _TracePainter({
    required this.target,
    required this.controller,
    required this.missed,
    required this.dot,
  }) : super(repaint: controller);

  final TraceTarget target;
  final TraceController controller;
  final List<Offset> missed;
  final double dot;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    target.paint(canvas, size, YColors.skyTint);

    final guide = Paint()..color = YColors.sky;
    for (final p in missed) {
      canvas.drawCircle(p, math.max(2.5, dot), guide);
    }

    final ink = Paint()
      ..color = YColors.ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = YColors.ink;
    for (final s in controller.strokes) {
      final pts = s.points;
      if (pts.length == 1) {
        canvas.drawCircle(pts.first, s.widths.first / 2, fill);
        continue;
      }
      for (var i = 1; i < pts.length; i++) {
        ink.strokeWidth = (s.widths[i - 1] + s.widths[i]) / 2;
        canvas.drawLine(pts[i - 1], pts[i], ink);
      }
    }
  }

  @override
  bool shouldRepaint(_TracePainter old) =>
      old.target.text != target.text ||
      old.missed != missed ||
      old.dot != dot ||
      old.controller != controller;
}
