import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../theme/text.dart';

/// What the child traces: a verified word or a single letter, set in
/// Jomolhari and fitted to the pad. The ghost on screen and the scoring
/// mask ([GlyphMask.render]) are both painted by [paint], so they can
/// never disagree.
class TraceTarget {
  const TraceTarget(this.text);

  final String text;

  /// Share of the pad the letters may fill.
  static const fill = 0.86;
  static const maxFontSize = 240.0;

  TextPainter layout(Size box, Color color) {
    TextPainter make(double size) => TextPainter(
          text: TextSpan(text: text, style: YText.tibetan(size, color: color)),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
          maxLines: 1,
        )..layout();
    const probe = 100.0;
    final measured = make(probe);
    final scale = math.min(
      box.width * fill / math.max(1, measured.width),
      box.height * fill / math.max(1, measured.height),
    );
    measured.dispose();
    return make(math.min(maxFontSize, probe * scale));
  }

  /// Paints the letters centered in [box].
  void paint(Canvas canvas, Size box, Color color) {
    final tp = layout(box, color);
    tp.paint(canvas, Offset((box.width - tp.width) / 2, (box.height - tp.height) / 2));
    tp.dispose();
  }
}
