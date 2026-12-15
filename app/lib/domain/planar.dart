import 'dart:math';

import 'measurement.dart';

/// Opposite-edge averages in the coordinate order of the face, not the marker.
typedef PlaneSize = ({double acrossCm, double downCm});

/// Measures a rectangular [face] enclosing an A4 or ID-1 [marker]. Both lists
/// must contain TL, TR, BR, BL in clockwise pixel order (y increases down).
/// [firstEdgeLong] identifies whether marker edge 0→1 is the physical long side.
///
/// Returns null for invalid, under-resolved or unstable geometry. The guards
/// below are experimental, not accuracy bounds. The caller must confirm the
/// reference and coplanarity; a homography alone cannot establish either.
PlaneSize? measurePlane({
  required List<Point<double>> marker,
  required List<Point<double>> face,
  required int width,
  required int height,
  required ReferenceKind kind,
  required bool firstEdgeLong,
}) {
  final short = switch (kind) {
    ReferenceKind.a4 => 21.0,
    ReferenceKind.id1 => 5.398,
    _ => null,
  };
  if (short == null || width <= 0 || height <= 0) return null;
  if (!_visible(marker, width, height) || !_visible(face, width, height)) {
    return null;
  }
  if (!_encloses(face, marker)) return null;

  final long = kind.defaultReferenceLengthCm;
  final across = firstEdgeLong ? long : short;
  final down = firstEdgeLong ? short : long;
  final plane = _rectify(marker, face, across, down);
  if (plane == null) return null;

  // Exclude a second contour around the paper/card itself.
  final area = _cross(plane[2] - plane[0], plane[3] - plane[1]) / 2;
  if (area < 1.5 * across * down) return null;

  // Check all four angles and both pairs of opposite sides after rectification.
  const maxLengthRatio = 1.2;
  const maxAbsCosine = .2;
  final edges = [for (var i = 0; i < 4; i++) plane[(i + 1) % 4] - plane[i]];
  final lengths = [for (final edge in edges) edge.magnitude];
  if (lengths.any((cm) => !cm.isFinite || cm <= 0 || cm > 1000)) return null;
  for (var i = 0; i < 4; i++) {
    if (lengths[i] > maxLengthRatio * lengths[(i + 2) % 4]) return null;
    final j = (i + 1) % 4;
    if (_dot(edges[i], edges[j]).abs() >
        maxAbsCosine * lengths[i] * lengths[j]) {
      return null;
    }
  }
  if (!_stable(marker, face, across, down, lengths)) return null;
  return (
    acrossCm: (lengths[0] + lengths[2]) / 2,
    downCm: (lengths[1] + lengths[3]) / 2,
  );
}

bool _stable(
  List<Point<double>> marker,
  List<Point<double>> face,
  double across,
  double down,
  List<double> lengths,
) {
  // Stress the extrapolation, even when an exact fit looks rectangular.
  // Reject if a one-pixel error at a single marker corner can move any
  // rectified length by more than a quarter. Not an accuracy guarantee.
  for (var i = 0; i < 4; i++) {
    for (final delta in const <Point<double>>[
      Point(1, 0),
      Point(-1, 0),
      Point(0, 1),
      Point(0, -1),
    ]) {
      final shifted = [...marker]..[i] = marker[i] + delta;
      final trial = _rectify(shifted, face, across, down);
      if (trial == null) return false;
      for (var j = 0; j < 4; j++) {
        final cm = trial[j].distanceTo(trial[(j + 1) % 4]);
        if (!cm.isFinite || (cm - lengths[j]).abs() > .25 * lengths[j]) {
          return false;
        }
      }
    }
  }
  return true;
}

bool _visible(List<Point<double>> quad, int width, int height) {
  if (quad.length != 4) return false;
  // Leave two pixels on every side rather than measuring a clipped outline.
  for (final p in quad) {
    if (!p.x.isFinite ||
        !p.y.isFinite ||
        p.x < 2 ||
        p.y < 2 ||
        p.x > width - 3 ||
        p.y > height - 3) {
      return false;
    }
  }
  for (var i = 0; i < 4; i++) {
    final edge = quad[(i + 1) % 4] - quad[i];
    final next = quad[(i + 2) % 4] - quad[(i + 1) % 4];
    // A positive turn alone can hide a subpixel height between long edges.
    final turn = _cross(edge, next);
    if (turn <= 0 || turn < 32 * max(edge.magnitude, next.magnitude)) {
      return false;
    }
  }
  // In image coordinates y increases downwards. Check opposite edge midpoints
  // as winding alone does not distinguish cyclic shifts of the labels.
  return quad[0].x + quad[3].x < quad[1].x + quad[2].x &&
      quad[0].y + quad[1].y < quad[2].y + quad[3].y;
}

bool _encloses(List<Point<double>> face, List<Point<double>> marker) {
  // Signed distance to each supporting line, not the axis-aligned bounds.
  for (var i = 0; i < 4; i++) {
    final edge = face[(i + 1) % 4] - face[i];
    final margin = 3 * edge.magnitude;
    for (final p in marker) {
      if (_cross(edge, p - face[i]) < margin) return false;
    }
  }
  return true;
}

double _dot(Point<double> a, Point<double> b) => a.x * b.x + a.y * b.y;

double _cross(Point<double> a, Point<double> b) => a.x * b.y - a.y * b.x;

bool _wellConditioned(List<Point<double>> marker, double across, double down) {
  // Screen local foreshortening and shear using adjacent pixels-per-cm
  // vectors. For a 2×2 basis, normF² / |det| = condition + 1/condition.
  const limit = 4.0;
  for (var i = 0; i < 4; i++) {
    final sx = i.isEven ? across : down;
    final sy = i.isEven ? down : across;
    final u = (marker[(i + 1) % 4] - marker[i]) * (1 / sx);
    final v = (marker[(i + 3) % 4] - marker[i]) * (1 / sy);
    final norm2 = _dot(u, u) + _dot(v, v);
    if (norm2 > (limit + 1 / limit) * _cross(u, v)) return false;
  }
  return true;
}

List<Point<double>>? _rectify(
  List<Point<double>> marker,
  List<Point<double>> face,
  double across,
  double down,
) {
  if (!_wellConditioned(marker, across, down)) return null;

  // Normalize in the marker's affine basis: corners 0, 1 and 3 become
  // (0,0), (1,0) and (0,1). This removes image offset, scale and shear.
  final x = marker[1] - marker[0];
  final y = marker[3] - marker[0];
  final det = _cross(x, y);
  Point<double> normalize(Point<double> p) {
    final d = p - marker[0];
    return Point(_cross(d, y) / det, _cross(x, d) / det);
  }

  // The homography fixing those three points maps (u,v) to (a*u,b*v)/w.
  // Requiring the remaining corner q to map to (1,1) determines a and b.
  final q = normalize(marker[2]);
  final a = (q.x + q.y - 1) / q.x;
  final b = (q.x + q.y - 1) / q.y;
  final result = <Point<double>>[];
  // w is affine: its extrema over the convex face occur at vertices.
  // Since w(marker[0]) = 1, every corner must stay on the positive side.
  var minW = 1.0;
  var maxW = 1.0;
  for (final p in face) {
    final n = normalize(p);
    final w = 1 + (a - 1) * n.x + (b - 1) * n.y;
    if (!w.isFinite || w <= 0) return null;
    minW = min(minW, w);
    maxW = max(maxW, w);
    if (maxW > 4 * minW) return null;
    result.add(Point(across * a * n.x / w, down * b * n.y / w));
  }
  return result;
}
