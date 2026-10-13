import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'trace_target.dart';

/// The shape a child traces, as a pixel grid (D63).
///
/// Built by painting the same [TraceTarget] the screen shows into an
/// offscreen image, so the score always matches the ghost letters exactly.
/// The grid is [resolution] × the pad's logical size (half size by default:
/// plenty for a finger, and fast to score).
///
/// Precomputed once per target:
/// - [inside]: glyph pixels;
/// - distance to the glyph (0 inside), for precision;
/// - the glyph's skeleton (its one-pixel center line), for coverage;
/// - [strokeWidth], the letters' typical stroke thickness.
class GlyphMask {
  GlyphMask._(this.width, this.height, this.resolution, this.inside,
      this._toGlyph, this.skeleton, this.strokeWidth);

  /// [alpha] is one byte per pixel, row by row; above 127 counts as glyph.
  factory GlyphMask.fromAlpha(
    Uint8List alpha,
    int width,
    int height, {
    double resolution = 1,
  }) {
    final inside = Uint8List(width * height);
    for (var i = 0; i < inside.length; i++) {
      inside[i] = alpha[i] > 127 ? 1 : 0;
    }
    final outside = Uint8List(inside.length);
    for (var i = 0; i < inside.length; i++) {
      outside[i] = 1 - inside[i];
    }
    final toGlyph = distanceField(inside, width, height);
    final toEdge = distanceField(outside, width, height);
    final skeleton = thin(inside, width, height);
    final thickness = <double>[
      for (final p in skeleton) 2 * toEdge[p],
    ]..sort();
    final stroke = thickness.isEmpty ? 1.0 : thickness[thickness.length ~/ 2];
    return GlyphMask._(width, height, resolution, inside, toGlyph, skeleton,
        math.max(1.0, stroke));
  }

  /// Paints [target] laid out in [box] (logical px) and builds its mask.
  static Future<GlyphMask> render(
    TraceTarget target,
    Size box, {
    double resolution = 0.5,
  }) async {
    final w = math.max(1, (box.width * resolution).ceil());
    final h = math.max(1, (box.height * resolution).ceil());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(resolution);
    target.paint(canvas, box, const Color(0xFF000000));
    final picture = recorder.endRecording();
    final image = await picture.toImage(w, h);
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    final rgba = data!.buffer.asUint8List();
    final alpha = Uint8List(w * h);
    for (var i = 0; i < alpha.length; i++) {
      alpha[i] = rgba[i * 4 + 3];
    }
    return GlyphMask.fromAlpha(alpha, w, h, resolution: resolution);
  }

  final int width;
  final int height;

  /// Grid px per logical px.
  final double resolution;
  final Uint8List inside;
  final Float64List _toGlyph;

  /// Grid indices (`y * width + x`) of the glyph's center line.
  final List<int> skeleton;

  /// Median stroke thickness of the letters, in grid px.
  final double strokeWidth;

  bool get isEmpty => skeleton.isEmpty;

  /// Distance in grid px from grid point ([x], [y]) to the nearest glyph
  /// pixel. Points off the grid count as far away.
  double distanceToGlyph(double x, double y) {
    final ix = x.round(), iy = y.round();
    if (ix < 0 || iy < 0 || ix >= width || iy >= height) return double.infinity;
    return _toGlyph[iy * width + ix];
  }

  /// Logical-px position of grid index [i].
  Offset pointOf(int i) =>
      Offset((i % width + 0.5) / resolution, (i ~/ width + 0.5) / resolution);

  /// The skeleton as ordered polylines in logical px: a stand-in for a
  /// perfect trace (tests), and a way to draw guides. Not stroke order:
  /// there is no stroke-order data for Tibetan (D63).
  List<List<Offset>> skeletonPaths() {
    final on = <int>{...skeleton};
    final seen = <int>{};
    int degree(int p) => _neighbors(p).where(on.contains).length;
    final starts = [
      ...skeleton.where((p) => degree(p) <= 1),
      ...skeleton,
    ];
    final paths = <List<Offset>>[];
    for (final start in starts) {
      if (seen.contains(start)) continue;
      final path = <Offset>[];
      var p = start;
      while (true) {
        seen.add(p);
        path.add(pointOf(p));
        final next = _neighbors(p)
            .where((n) => on.contains(n) && !seen.contains(n))
            .toList();
        if (next.isEmpty) break;
        // Prefer straight (4-connected) steps, so paths don't zigzag.
        next.sort((a, b) => _diagonal(p, a).compareTo(_diagonal(p, b)));
        p = next.first;
      }
      paths.add(path);
    }
    return paths;
  }

  int _diagonal(int p, int q) => (p % width != q % width && p ~/ width != q ~/ width) ? 1 : 0;

  Iterable<int> _neighbors(int p) sync* {
    final x = p % width, y = p ~/ width;
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        if (dx == 0 && dy == 0) continue;
        final nx = x + dx, ny = y + dy;
        if (nx >= 0 && ny >= 0 && nx < width && ny < height) yield ny * width + nx;
      }
    }
  }
}

const _far = 1e20;

/// Exact Euclidean distance from every pixel to the nearest pixel where
/// [feature] is 1 (Felzenszwalb and Huttenlocher's linear-time transform).
Float64List distanceField(Uint8List feature, int width, int height) {
  final d = Float64List(width * height);
  for (var i = 0; i < d.length; i++) {
    d[i] = feature[i] == 1 ? 0 : _far;
  }
  final n = math.max(width, height);
  final f = Float64List(n), out = Float64List(n);
  final v = Int32List(n), z = Float64List(n + 1);
  for (var x = 0; x < width; x++) {
    for (var y = 0; y < height; y++) {
      f[y] = d[y * width + x];
    }
    _edt1d(f, height, out, v, z);
    for (var y = 0; y < height; y++) {
      d[y * width + x] = out[y];
    }
  }
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      f[x] = d[y * width + x];
    }
    _edt1d(f, width, out, v, z);
    for (var x = 0; x < width; x++) {
      d[y * width + x] = math.sqrt(out[x]);
    }
  }
  return d;
}

/// One-dimensional squared distance transform (lower envelope of parabolas).
void _edt1d(Float64List f, int n, Float64List out, Int32List v, Float64List z) {
  var k = 0;
  v[0] = 0;
  z[0] = -double.infinity;
  z[1] = double.infinity;
  double meet(int q, int p) =>
      ((f[q] + q * q) - (f[p] + p * p)) / (2 * q - 2 * p);
  for (var q = 1; q < n; q++) {
    var s = meet(q, v[k]);
    // z[0] is -infinity, so this stops at k = 0.
    while (s <= z[k]) {
      k--;
      s = meet(q, v[k]);
    }
    k++;
    v[k] = q;
    z[k] = s;
    z[k + 1] = double.infinity;
  }
  k = 0;
  for (var q = 0; q < n; q++) {
    while (z[k + 1] < q) {
      k++;
    }
    final p = v[k];
    out[q] = (q - p) * (q - p) + f[p];
  }
}

/// Zhang–Suen thinning: the one-pixel center line of [mask]. Returns grid
/// indices.
List<int> thin(Uint8List mask, int width, int height) {
  final m = Uint8List.fromList(mask);
  int at(int x, int y) =>
      (x < 0 || y < 0 || x >= width || y >= height) ? 0 : m[y * width + x];
  final remove = <int>[];
  var changed = true;
  while (changed) {
    changed = false;
    for (final pass in [0, 1]) {
      remove.clear();
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          if (m[y * width + x] == 0) continue;
          // P2..P9, clockwise from north.
          final p = [
            at(x, y - 1), at(x + 1, y - 1), at(x + 1, y), at(x + 1, y + 1),
            at(x, y + 1), at(x - 1, y + 1), at(x - 1, y), at(x - 1, y - 1),
          ];
          final b = p.fold<int>(0, (s, e) => s + e);
          if (b < 2 || b > 6) continue;
          var a = 0;
          for (var i = 0; i < 8; i++) {
            if (p[i] == 0 && p[(i + 1) % 8] == 1) a++;
          }
          if (a != 1) continue;
          if (pass == 0) {
            if (p[0] * p[2] * p[4] != 0 || p[2] * p[4] * p[6] != 0) continue;
          } else {
            if (p[0] * p[2] * p[6] != 0 || p[0] * p[4] * p[6] != 0) continue;
          }
          remove.add(y * width + x);
        }
      }
      for (final i in remove) {
        m[i] = 0;
      }
      if (remove.isNotEmpty) changed = true;
    }
  }
  return [for (var i = 0; i < m.length; i++) if (m[i] == 1) i];
}
