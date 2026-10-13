import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'glyph_mask.dart';

/// How well a trace matches the letters (D63). Scores shape, not stroke
/// order: there's no stroke-order data for Tibetan, so none is invented.
class TraceScore {
  const TraceScore({
    required this.coverage,
    required this.precision,
    required this.stars,
    this.largestGap = 0,
    this.largestStray = 0,
    this.missed = const [],
  });

  /// Share of the letters' center line the ink reached (0–1).
  final double coverage;

  /// Share of the ink that's on the letters or close to them (0–1).
  final double precision;

  /// 1–3. Two or more counts as a good trace.
  final int stars;

  /// The longest part of the letters left untraced, in stroke widths.
  final double largestGap;

  /// The longest run of ink away from the letters, in stroke widths.
  final double largestStray;

  /// Logical-px points on the parts not traced yet, spaced for a soft
  /// dotted guide.
  final List<Offset> missed;

  double get score => coverage * precision;

  TraceScore withStars(int stars) => TraceScore(
        coverage: coverage,
        precision: precision,
        stars: stars,
        largestGap: largestGap,
        largestStray: largestStray,
        missed: missed,
      );
  bool get passed => stars >= 2;

  @override
  String toString() =>
      'TraceScore(coverage ${coverage.toStringAsFixed(2)}, '
      'precision ${precision.toStringAsFixed(2)}, '
      'gap ${largestGap.toStringAsFixed(1)}, '
      'stray ${largestStray.toStringAsFixed(1)}, $stars stars)';
}

abstract final class TraceScorer {
  /// A center-line point counts as traced when the ink's center passes
  /// within this many stroke widths of it (the wider of the letter's
  /// stroke and the ink).
  static const reach = 0.9;

  /// Ink counts as precise when its center is inside the letters, or
  /// within half an ink width plus this share of a letter stroke outside.
  static const band = 0.3;

  /// Without this much coverage a trace is never "great", however neat:
  /// a few careful marks don't count as tracing the word.
  static const minCoverage = 0.7;
  static const minPrecision = 0.6;
  static const threeStarCoverage = 0.9;
  static const threeStarPrecision = 0.85;

  /// Longest untraced part, and longest run of ink off the letters, in
  /// stroke widths. Tuned on 16 letters (test/trace_score_test.dart): a
  /// wobble of 0.6 stroke widths still passes; a whole missing or extra
  /// part doesn't.
  static const maxGap = 1.0;
  static const maxStray = 1.5;
  static const threeStarGap = 0.5;
  static const threeStarStray = 1.0;

  /// Ink width (logical px) for tracing [mask]: a little under the
  /// letters' own stroke, so a careful trace sits inside the ghost.
  static double inkWidthFor(GlyphMask mask) =>
      (mask.strokeWidth / mask.resolution * 0.85).clamp(10.0, 28.0);

  /// Scores [strokes] (logical px, in the pad's frame) drawn with ink
  /// [inkWidth] px wide against [mask].
  static TraceScore score(
    GlyphMask mask,
    List<List<Offset>> strokes, {
    required double inkWidth,
    double reach = reach,
    double band = band,
  }) {
    final res = mask.resolution;
    final w = mask.width, h = mask.height;

    // Ink center line on the grid, one sample per grid px, per stroke.
    final perStroke = <List<Offset>>[];
    for (final s in strokes) {
      if (s.isEmpty) continue;
      final line = [s.first * res];
      for (var i = 1; i < s.length; i++) {
        final a = s[i - 1] * res, b = s[i] * res;
        final steps = math.max(1, (b - a).distance.ceil());
        for (var k = 1; k <= steps; k++) {
          line.add(Offset.lerp(a, b, k / steps)!);
        }
      }
      perStroke.add(line);
    }
    final total = perStroke.fold<int>(0, (n, l) => n + l.length);
    if (total == 0 || mask.isEmpty) {
      return TraceScore(
        coverage: 0,
        precision: 0,
        stars: 1,
        largestGap: double.infinity,
        missed: _spaced(mask, mask.skeleton),
      );
    }
    final sw = mask.strokeWidth;

    // Coverage: center-line points the ink passed close to.
    final ink = Uint8List(w * h);
    for (final line in perStroke) {
      for (final p in line) {
        final x = p.dx.round(), y = p.dy.round();
        if (x >= 0 && y >= 0 && x < w && y < h) ink[y * w + x] = 1;
      }
    }
    final toInk = distanceField(ink, w, h);
    final inkGrid = inkWidth * res;
    final reachPx = reach * math.max(sw, inkGrid);
    final missed = <int>[];
    for (final p in mask.skeleton) {
      if (toInk[p] > reachPx) missed.add(p);
    }
    final coverage = 1 - missed.length / mask.skeleton.length;

    // Precision: ink on the letters or just beside them.
    final bandPx = inkGrid / 2 + band * sw;
    var near = 0, stray = 0, run = 0;
    for (final line in perStroke) {
      run = 0;
      for (final p in line) {
        if (mask.distanceToGlyph(p.dx, p.dy) <= bandPx) {
          near++;
          run = 0;
        } else {
          stray = math.max(stray, ++run);
        }
      }
    }
    final precision = near / total;

    final score = TraceScore(
      coverage: coverage,
      precision: precision,
      stars: 1,
      largestGap: _largestRun(mask, missed) / sw,
      largestStray: stray / sw,
      missed: _spaced(mask, missed),
    );
    return score.withStars(rate(score));
  }

  /// Stars for a trace's measurements. Averages alone aren't enough:
  /// similar letters share most of their shape, so a whole missing part
  /// ([TraceScore.largestGap]) or a whole extra one
  /// ([TraceScore.largestStray]) also holds the stars back.
  static int rate(TraceScore s) {
    if (s.coverage >= threeStarCoverage &&
        s.precision >= threeStarPrecision &&
        s.largestGap <= threeStarGap &&
        s.largestStray <= threeStarStray) {
      return 3;
    }
    if (s.coverage >= minCoverage &&
        s.precision >= minPrecision &&
        s.largestGap <= maxGap &&
        s.largestStray <= maxStray) {
      return 2;
    }
    return 1;
  }

  /// Length (grid px) of the longest connected run of [points] on the
  /// skeleton.
  static int _largestRun(GlyphMask mask, List<int> points) {
    final left = <int>{...points};
    var best = 0;
    while (left.isNotEmpty) {
      final queue = [left.first];
      left.remove(queue.first);
      var size = 0;
      while (queue.isNotEmpty) {
        final p = queue.removeLast();
        size++;
        final x = p % mask.width, y = p ~/ mask.width;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final n = (y + dy) * mask.width + (x + dx);
            if (left.remove(n)) queue.add(n);
          }
        }
      }
      best = math.max(best, size);
    }
    return best;
  }

  /// Every few px along [points], for the dotted guide.
  static List<Offset> _spaced(GlyphMask mask, List<int> points) {
    final gap = math.max(3.0, mask.strokeWidth * 0.9);
    final kept = <Offset>[];
    for (final i in points) {
      final x = (i % mask.width).toDouble(), y = (i ~/ mask.width).toDouble();
      final p = Offset(x, y);
      if (kept.any((k) => (k - p).distance < gap)) continue;
      kept.add(p);
    }
    return [for (final p in kept) (p + const Offset(0.5, 0.5)) / mask.resolution];
  }
}
