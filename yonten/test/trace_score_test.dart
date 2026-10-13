import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yonten/features/trace/glyph_mask.dart';
import 'package:yonten/features/trace/trace_score.dart';
import 'package:yonten/features/trace/trace_target.dart';

/// Tracing accuracy (D63), with real Jomolhari glyphs rendered the same way
/// the trace screen renders them, and synthetic strokes standing in for a
/// child's finger.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pad = Size(360, 300);

  setUpAll(() async {
    final bytes = File('assets/fonts/Jomolhari-Regular.ttf').readAsBytesSync();
    await (FontLoader('Jomolhari')
          ..addFont(Future.value(ByteData.sublistView(Uint8List.fromList(bytes)))))
        .load();
  });

  final masks = <String, GlyphMask>{};
  Future<GlyphMask> maskOf(String text) async =>
      masks[text] ??= await GlyphMask.render(TraceTarget(text), pad);

  /// A perfect trace: along the letters' own center line.
  Future<List<List<Offset>>> perfect(String text) async =>
      (await maskOf(text)).skeletonPaths();

  TraceScore score(GlyphMask mask, List<List<Offset>> strokes) =>
      TraceScorer.score(mask, strokes, inkWidth: TraceScorer.inkWidthFor(mask));

  /// Wobbles every point by up to [amount] stroke widths, smoothly, like
  /// an unsteady but honest hand.
  List<List<Offset>> sloppy(GlyphMask mask, List<List<Offset>> strokes,
      {double amount = 0.6, int seed = 7}) {
    final r = math.Random(seed);
    final stroke = mask.strokeWidth / mask.resolution;
    return [
      for (final s in strokes)
        () {
          final fx = r.nextDouble() * 6, fy = r.nextDouble() * 6;
          return [
            for (final (i, p) in s.indexed)
              p +
                  Offset(math.sin(i / 9 + fx), math.cos(i / 11 + fy)) *
                      (amount * stroke),
          ];
        }(),
    ];
  }

  /// Back-and-forth lines over the whole pad.
  List<List<Offset>> scribble({double gap = 14}) => [
        [
          for (var y = 10.0, i = 0; y < pad.height - 10; y += gap, i++) ...[
            Offset(i.isEven ? 10 : pad.width - 10, y),
            Offset(i.isEven ? pad.width - 10 : 10, y + gap / 2),
          ],
        ],
      ];

  /// The first [share] of every stroke, by length.
  List<List<Offset>> partial(List<List<Offset>> strokes, double share) {
    final total = strokes.fold<int>(0, (n, s) => n + s.length);
    var left = (total * share).round();
    final out = <List<Offset>>[];
    for (final s in strokes) {
      if (left <= 0) break;
      out.add(s.take(left).toList());
      left -= s.length;
    }
    return out;
  }

  final cases = ['ཀ', 'ཁ', 'ག', 'ང', 'ཀུ་ཤུ', 'ཆུ'];

  for (final text in cases) {
    group(text, () {
      test('a careful trace along the letters gets 3 stars', () async {
        final m = await maskOf(text);
        final s = score(m, await perfect(text));
        expect(s.stars, 3, reason: '$s');
        expect(s.coverage, greaterThan(0.95));
        expect(s.precision, greaterThan(0.95));
        expect(s.missed, isEmpty);
      });

      test('a sloppy but honest trace still passes', () async {
        final m = await maskOf(text);
        final s = score(m, sloppy(m, await perfect(text)));
        expect(s.passed, isTrue, reason: '$s');
      });

      test('half a trace does not pass, and shows what is left', () async {
        final m = await maskOf(text);
        final s = score(m, partial(await perfect(text), 0.5));
        expect(s.stars, 1, reason: '$s');
        expect(s.missed, isNotEmpty);
      });

      test('a scribble over the whole pad scores low', () async {
        final m = await maskOf(text);
        final s = score(m, scribble());
        expect(s.stars, 1, reason: '$s');
        expect(s.score, lessThan(0.5), reason: '$s');
      });
    });
  }

  group('a different letter scores low', () {
    for (final (target, drawn) in [
      ('ཀ', 'ཁ'), ('ཁ', 'ཀ'), ('ཀ', 'ང'), ('ག', 'ཀ'), ('ང', 'ག'),
      ('ཀུ་ཤུ', 'ཆུ'), ('ཆུ', 'ཀུ་ཤུ'),
    ]) {
      test('$drawn traced over $target', () async {
        // Similar letters share most of their shape, so the averages can
        // look good; the missing (or extra) part is what gives it away.
        final m = await maskOf(target);
        final wrong = score(m, await perfect(drawn));
        expect(wrong.stars, 1, reason: '$wrong');
        expect(wrong.missed, isNotEmpty);
      });
    }
  });

  test('a careful trace is scored the same on a bigger pad', () async {
    const big = Size(420, 380);
    final m = await GlyphMask.render(const TraceTarget('ཀ'), big);
    expect(score(m, m.skeletonPaths()).stars, 3);
    expect(score(m, sloppy(m, m.skeletonPaths())).passed, isTrue);
  });

  test('a stray mark beside a perfect trace keeps the stars high', () async {
    final m = await maskOf('ཀ');
    final s = score(m, [...await perfect('ཀ'), [const Offset(12, 12), const Offset(18, 14)]]);
    expect(s.passed, isTrue, reason: '$s');
  });

  test('no ink scores nothing and shows the whole guide', () async {
    final m = await maskOf('ཀ');
    final s = score(m, const []);
    expect(s.stars, 1);
    expect(s.coverage, 0);
    expect(s.missed, isNotEmpty);
  });

  test('the mask matches the painted letters', () async {
    final m = await maskOf('ཀ');
    // Every skeleton point is on the glyph, and the glyph sits inside the
    // pad's fitted box, centered.
    for (final p in m.skeleton) {
      expect(m.inside[p], 1);
    }
    final xs = [for (final p in m.skeleton) m.pointOf(p).dx];
    final ys = [for (final p in m.skeleton) m.pointOf(p).dy];
    final cx = (xs.reduce(math.min) + xs.reduce(math.max)) / 2;
    final cy = (ys.reduce(math.min) + ys.reduce(math.max)) / 2;
    expect((cx - pad.width / 2).abs(), lessThan(pad.width * 0.1));
    expect((cy - pad.height / 2).abs(), lessThan(pad.height * 0.2));
  });

  group('distance field', () {
    test('is exact Euclidean distance', () {
      const w = 9, h = 7;
      final f = Uint8List(w * h)..[3 * w + 4] = 1;
      final d = distanceField(f, w, h);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final want = math.sqrt(math.pow(x - 4, 2) + math.pow(y - 3, 2));
          expect(d[y * w + x], closeTo(want, 1e-9));
        }
      }
    });

    test('thinning leaves a one-pixel line through a thick bar', () {
      const w = 30, h = 12;
      final bar = Uint8List(w * h);
      for (var y = 3; y < 9; y++) {
        for (var x = 3; x < 27; x++) {
          bar[y * w + x] = 1;
        }
      }
      final skel = thin(bar, w, h);
      expect(skel, isNotEmpty);
      final rows = {for (final p in skel) p ~/ w};
      expect(rows.length, lessThanOrEqualTo(3));
    });
  });
}

