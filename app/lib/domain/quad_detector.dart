import 'dart:math';
import 'dart:typed_data';

import 'measurement.dart' show ReferenceKind;

typedef QuadPair = ({List<Point<double>> marker, List<Point<double>> face});

/// Proposes nested outlines in image pixels, clockwise from near top left.
/// Neither physical size, reference identity nor coplanarity is established.
QuadPair? detectQuads(
  Uint8List rgba,
  int width,
  int height,
  ReferenceKind kind,
) {
  if (kind != ReferenceKind.a4 && kind != ReferenceKind.id1) return null;
  if (width < 64 ||
      height < 64 ||
      width > 1280 ||
      height > 1280 ||
      rgba.length != width * height * 4) {
    return null;
  }
  final n = width * height;
  final gray = Uint8List(n);
  for (int i = 0; i < n; i++) {
    final j = i * 4;
    gray[i] = (77 * rgba[j] + 150 * rgba[j + 1] + 29 * rgba[j + 2]) >> 8;
  }
  // Suppress high-frequency noise before comparing opposite sides of a
  // four-pixel window. Gradients survive changes in ambient illumination.
  final smooth = Uint8List(n);
  for (var i = width + 1; i < n - width - 1; i++) {
    smooth[i] =
        (gray[i - width - 1] +
            gray[i - width] +
            gray[i - width + 1] +
            gray[i - 1] +
            gray[i] +
            gray[i + 1] +
            gray[i + width - 1] +
            gray[i + width] +
            gray[i + width + 1]) ~/
        9;
  }
  final gradient = Uint8List(n);
  final histogram = Uint32List(256);
  for (var y = 3; y < height - 3; y++) {
    for (var x = 3; x < width - 3; x++) {
      final i = y * width + x;
      final dx = (smooth[i + 2] - smooth[i - 2]).abs();
      final dy = (smooth[i + 2 * width] - smooth[i - 2 * width]).abs();
      final strength = max(dx, dy);
      gradient[i] = strength;
      histogram[strength]++;
    }
  }
  // Start above much of the texture, then recover softer boundaries.
  var p90 = 255, remaining = n ~/ 10;
  while (p90 > 0 && (remaining -= histogram[p90]) > 0) {
    p90--;
  }
  final queue = Int32List(n);
  final outlines = <_Quad>[];
  // Reuse the luminance buffer for each binary map.
  for (final threshold in [(p90 * 1.5).round().clamp(50, 95), 30, 15]) {
    for (var i = 0; i < n; i++) {
      gray[i] = gradient[i] >= threshold ? 1 : 0;
    }
    for (final quad in _contours(gray, width, height, queue)) {
      if (_supported(quad, smooth, rgba, width) &&
          !outlines.any((q) => _sameOutline(q, quad))) {
        outlines.add(quad);
      }
    }
  }
  QuadPair? result;
  for (final face in outlines) {
    final faceArea = _area(face);
    if (faceArea < n * .08) continue;
    for (final marker in outlines) {
      final fraction = _area(marker) / faceArea;
      if (fraction < 1 / 300 ||
          fraction > .55 ||
          !_matchesMarker(marker, kind) ||
          !_contains(face, marker)) {
        continue;
      }
      if (result != null) return null; // More than one credible pair.
      result = (marker: marker, face: face);
    }
  }
  return result;
}

typedef _Quad = List<Point<double>>;

double _area(_Quad q) => .5 * _cross(q[2] - q[0], q[3] - q[1]);

// Perspective can change the visible aspect; use it only as a loose filter.
bool _matchesMarker(_Quad q, ReferenceKind kind) {
  final expected = kind == ReferenceKind.a4 ? 297 / 210 : 85.60 / 53.98;
  final a = q[0].distanceTo(q[1]) + q[2].distanceTo(q[3]);
  final b = q[1].distanceTo(q[2]) + q[3].distanceTo(q[0]);
  final ratio = max(a, b) / min(a, b);
  return ratio > expected / 1.3 && ratio < expected * 1.3;
}

bool _contains(_Quad face, _Quad marker) {
  for (var i = 0; i < 4; i++) {
    final side = face[(i + 1) % 4] - face[i];
    final margin = 4 * side.magnitude;
    for (final corner in marker) {
      if (_cross(side, corner - face[i]) < margin) return false;
    }
  }
  return true;
}

bool _sameOutline(_Quad a, _Quad b) {
  final tolerance = max(4.0, .025 * sqrt(_area(a)));
  for (var offset = 0; offset < 4; offset++) {
    var i = 0;
    while (i < 4 && a[i].distanceTo(b[(offset + i) % 4]) <= tolerance) {
      i++;
    }
    if (i == 4) return true;
  }
  return false;
}

List<_Quad> _contours(Uint8List edges, int w, int h, Int32List queue) {
  final outlines = <_Quad>[];
  final offsets = [-w - 1, -w, -w + 1, -1, 1, w - 1, w, w + 1];
  for (var start = w; start < edges.length - w; start++) {
    if (edges[start] == 0) continue;
    edges[start] = 0;
    queue[0] = start;
    var count = 1;
    var left = w, right = 0, top = h, bottom = 0;
    for (var k = 0; k < count; k++) {
      final i = queue[k];
      final x = i % w, y = i ~/ w;
      left = min(left, x);
      right = max(right, x);
      top = min(top, y);
      bottom = max(bottom, y);
      for (final offset in offsets) {
        final j = i + offset;
        if (edges[j] != 0) {
          edges[j] = 0;
          queue[count++] = j;
        }
      }
    }
    if (count < 80 || right - left < 16 || bottom - top < 16) continue;
    final center = Point((left + right) / 2, (top + bottom) / 2);
    final quad = _corners(queue, count, w, center);
    if (quad == null) continue;
    final fitted = _fit(quad, queue, count, w);
    if (fitted != null && _resolved(fitted, w, h)) outlines.add(fitted);
  }
  return outlines;
}

bool _resolved(_Quad q, int w, int h) {
  for (var i = 0; i < 4; i++) {
    final p = q[i];
    if (!p.x.isFinite ||
        !p.y.isFinite ||
        p.x < 4 ||
        p.y < 4 ||
        p.x > w - 5 ||
        p.y > h - 5) {
      return false;
    }
    final side = q[(i + 1) % 4] - p;
    final next = q[(i + 2) % 4] - q[(i + 1) % 4];
    final opposite = q[(i + 3) % 4] - q[(i + 2) % 4];
    final length = side.magnitude;
    // Consistent clockwise turns, with neither acute slivers nor strong taper.
    if (length < 32 ||
        length > opposite.magnitude * 1.65 ||
        _cross(side, next) < .68 * length * next.magnitude) {
      return false;
    }
  }
  return true;
}

// Recheck independent samples across each fitted line. A contour can
// surround a notch or a curved object even when the four extremes fit.
bool _supported(_Quad q, Uint8List smooth, Uint8List rgba, int w) {
  int index(Point<double> p) => p.y.round() * w + p.x.round();
  for (var i = 0; i < 4; i++) {
    final side = q[(i + 1) % 4] - q[i];
    final normal = Point(-side.y, side.x) * (3 / side.magnitude);
    var hits = 0, gap = 0, polarity = 0, reversals = 0;
    for (var j = 0; j < 40; j++) {
      final p = q[i] + side * ((j + .5) / 40);
      final inside = index(p + normal), outside = index(p - normal);
      if (rgba[4 * inside + 3] != 255 || rgba[4 * outside + 3] != 255) {
        return false;
      }
      final contrast = smooth[inside] - smooth[outside];
      if (contrast.abs() < 15) {
        if (++gap > 5) return false;
        continue;
      }
      gap = 0;
      hits++;
      // A background seam may reverse contrast; random texture does it often.
      if (contrast * polarity < 0 && ++reversals > 5) return false;
      polarity = contrast.sign;
    }
    if (hits < 32) return false;
  }
  return true;
}

// Estimate a diagonal by two farthest-point sweeps, then split the
// contour at its largest deviation on each side of the diagonal.
_Quad? _corners(Int32List pixels, int count, int w, Point<double> center) {
  Point<double> farthest(Point<double> p) {
    var best = -1.0, x = 0.0, y = 0.0;
    for (var k = 0; k < count; k++) {
      final i = pixels[k], dx = i % w - p.x, dy = i ~/ w - p.y;
      final d = dx * dx + dy * dy;
      if (d > best) {
        best = d;
        x = (i % w).toDouble();
        y = (i ~/ w).toDouble();
      }
    }
    return Point(x, y);
  }

  final a = farthest(center), c = farthest(a);
  var low = 0.0, high = 0.0;
  Point<double>? b, d;
  for (var k = 0; k < count; k++) {
    final i = pixels[k], x = (i % w).toDouble(), y = (i ~/ w).toDouble();
    final cross = (c.x - a.x) * (y - a.y) - (c.y - a.y) * (x - a.x);
    if (cross < low) {
      low = cross;
      b = Point(x, y);
    }
    if (cross > high) {
      high = cross;
      d = Point(x, y);
    }
  }
  if (b == null || d == null) return null;
  final q = [a, b, c, d];
  var first = 0;
  for (var i = 1; i < 4; i++) {
    if (q[i].x + q[i].y < q[first].x + q[first].y) first = i;
  }
  return List.generate(4, (i) => q[(i + first) % 4]);
}

double _cross(Point<double> a, Point<double> b) => a.x * b.y - a.y * b.x;

// Fit the offset normal to each coarse side by least squares. Ignore the
// ends: extrapolating the lines works for rounded ID-1 corners too.
_Quad? _fit(_Quad q, Int32List pixels, int count, int w) {
  final lines = <({Point<double> p, Point<double> v})>[];
  for (var side = 0; side < 4; side++) {
    final a = q[side], b = q[(side + 1) % 4];
    final length = a.distanceTo(b);
    final v = (b - a) * (1 / length), normal = Point(-v.y, v.x);
    final band = (length * .075).clamp(6.0, 10.0);
    var n = 0;
    var st = 0.0, sd = 0.0, stt = 0.0, std = 0.0;
    for (var k = 0; k < count; k++) {
      final x = pixels[k] % w - a.x, y = pixels[k] ~/ w - a.y;
      final t = x * v.x + y * v.y;
      final d = x * normal.x + y * normal.y;
      if (t < length * .09 || t > length * .91 || d.abs() > band) continue;
      n++;
      st += t;
      sd += d;
      stt += t * t;
      std += t * d;
    }
    final det = n * stt - st * st;
    if (det < 1e-6) return null;
    final slope = (n * std - st * sd) / det;
    lines.add((p: a + normal * ((sd - slope * st) / n), v: v + normal * slope));
  }
  final result = <Point<double>>[];
  for (var i = 0; i < 4; i++) {
    final a = lines[(i + 3) % 4], b = lines[i];
    final det = _cross(a.v, b.v);
    if (det.abs() < 1e-6) return null;
    result.add(a.p + a.v * (_cross(b.p - a.p, b.v) / det));
  }
  return result;
}
