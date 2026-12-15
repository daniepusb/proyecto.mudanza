import 'dart:math';

import 'measurement.dart';

/// Geometry for one active photo only. User-confirmed coplanarity is required
/// by the caller before any of these estimates may be used.
class PhotoCalibration {
  PhotoCalibration._(
    this.kind,
    this.width,
    this.height,
    this._map,
    this.approximate,
  );

  final ReferenceKind kind;
  final int width;
  final int height;
  final Point<double>? Function(Point<double>) _map;

  /// A two-point scale does not correct perspective.
  final bool approximate;

  static bool _inside(Point<double> p, int w, int h) =>
      p.x.isFinite &&
      p.y.isFinite &&
      w > 0 &&
      h > 0 &&
      p.x >= 2 &&
      p.y >= 2 &&
      p.x <= w - 3 &&
      p.y <= h - 3;

  static PhotoCalibration? segment({
    required ReferenceKind kind,
    required int width,
    required int height,
    required Point<double> first,
    required Point<double> second,
    required double lengthCm,
  }) {
    if (!_inside(first, width, height) ||
        !_inside(second, width, height) ||
        !lengthCm.isFinite ||
        lengthCm <= 0 ||
        first.distanceTo(second) < 8) {
      return null;
    }
    final scale = lengthCm / first.distanceTo(second);
    if (!scale.isFinite) return null;
    return PhotoCalibration._(
      kind,
      width,
      height,
      (p) => Point(p.x * scale, p.y * scale),
      true,
    );
  }

  static PhotoCalibration? quad({
    required ReferenceKind kind,
    required int width,
    required int height,
    required List<Point<double>> corners,
    required bool firstEdgeLong,
  }) {
    final short = switch (kind) {
      ReferenceKind.a4 => 21.0,
      ReferenceKind.id1 => 5.398,
      _ => null,
    };
    if (short == null ||
        corners.length != 4 ||
        corners.any((p) => !_inside(p, width, height))) {
      return null;
    }
    final edges = [
      for (var i = 0; i < 4; i++) corners[(i + 1) % 4] - corners[i],
    ];
    for (var i = 0; i < 4; i++) {
      final e = edges[i], next = edges[(i + 1) % 4];
      if (e.magnitude < 32 ||
          _cross(e, next) < 32 * max(e.magnitude, next.magnitude)) {
        return null;
      }
    }
    if (corners[0].x + corners[3].x >= corners[1].x + corners[2].x ||
        corners[0].y + corners[1].y >= corners[2].y + corners[3].y) {
      return null;
    }
    final long = kind.defaultReferenceLengthCm;
    final x = firstEdgeLong ? long : short;
    final y = firstEdgeLong ? short : long;
    final basisX = corners[1] - corners[0], basisY = corners[3] - corners[0];
    final det = _cross(basisX, basisY);
    if (det.abs() < 1e-6) return null;
    final basisRatio =
        (basisX.magnitude * basisX.magnitude / (x * x) +
            basisY.magnitude * basisY.magnitude / (y * y)) /
        (_cross(basisX, basisY).abs() / (x * y));
    if (!basisRatio.isFinite || basisRatio > 4.25) return null;
    Point<double> normalize(Point<double> p) {
      final delta = p - corners[0];
      return Point(_cross(delta, basisY) / det, _cross(basisX, delta) / det);
    }

    final q = normalize(corners[2]);
    if (q.x <= .1 || q.y <= .1) return null;
    final a = (q.x + q.y - 1) / q.x;
    final b = (q.x + q.y - 1) / q.y;
    if (!a.isFinite || !b.isFinite || a <= 0 || b <= 0) return null;
    Point<double>? mapping(Point<double> p) {
      final n = normalize(p);
      final w = 1 + (a - 1) * n.x + (b - 1) * n.y;
      if (!w.isFinite || w <= 0) return null;
      final mapped = Point<double>(x * a * n.x / w, y * b * n.y / w);
      return mapped.x.isFinite && mapped.y.isFinite ? mapped : null;
    }

    final mapped = corners.map(mapping).toList();
    if (mapped.any((p) => p == null)) return null;
    return PhotoCalibration._(kind, width, height, mapping, false);
  }

  double? measure(Point<double> first, Point<double> second) {
    if (!_inside(first, width, height) ||
        !_inside(second, width, height) ||
        first.distanceTo(second) < 8) {
      return null;
    }
    final a = _map(first), b = _map(second);
    if (a == null || b == null) return null;
    final value = a.distanceTo(b);
    return value.isFinite && value > 0 && value <= 1000 ? value : null;
  }
}

double _cross(Point<double> a, Point<double> b) => a.x * b.y - a.y * b.x;

/// Validated reference geometry tied to one app-owned photo. Old inventories
/// simply omit this field and may still be measured after a fresh calibration.
class SavedPhotoCalibration {
  SavedPhotoCalibration._({
    required this.imagePath,
    required this.kind,
    required this.width,
    required this.height,
    required this.points,
    required this.firstEdgeLong,
    required this.lengthCm,
  });

  final String imagePath;
  final ReferenceKind kind;
  final int width, height;
  final List<Point<double>> points;
  final bool firstEdgeLong;
  final double? lengthCm;

  static SavedPhotoCalibration? create({
    required String imagePath,
    required ReferenceKind kind,
    required int width,
    required int height,
    required List<Point<double>> points,
    required bool firstEdgeLong,
    double? lengthCm,
  }) {
    if (imagePath.isEmpty ||
        (kind == ReferenceKind.a4 || kind == ReferenceKind.id1
                ? PhotoCalibration.quad(
                    kind: kind,
                    width: width,
                    height: height,
                    corners: points,
                    firstEdgeLong: firstEdgeLong,
                  )
                : points.length == 2 && lengthCm != null
                ? PhotoCalibration.segment(
                    kind: kind,
                    width: width,
                    height: height,
                    first: points[0],
                    second: points[1],
                    lengthCm: lengthCm,
                  )
                : null) ==
            null) {
      return null;
    }
    return SavedPhotoCalibration._(
      imagePath: imagePath,
      kind: kind,
      width: width,
      height: height,
      points: List.unmodifiable(points),
      firstEdgeLong: firstEdgeLong,
      lengthCm: lengthCm,
    );
  }

  PhotoCalibration? restore(String currentImagePath) {
    if (imagePath != currentImagePath) return null;
    return kind == ReferenceKind.a4 || kind == ReferenceKind.id1
        ? PhotoCalibration.quad(
            kind: kind,
            width: width,
            height: height,
            corners: points,
            firstEdgeLong: firstEdgeLong,
          )
        : PhotoCalibration.segment(
            kind: kind,
            width: width,
            height: height,
            first: points[0],
            second: points[1],
            lengthCm: lengthCm!,
          );
  }

  Map<String, Object?> toJson() => {
    'imagePath': imagePath,
    'kind': kind.name,
    'width': width,
    'height': height,
    'points': [
      for (final p in points) {'x': p.x, 'y': p.y},
    ],
    'firstEdgeLong': firstEdgeLong,
    'lengthCm': lengthCm,
  };

  static SavedPhotoCalibration? fromJson(Object? json) {
    if (json is! Map ||
        json['imagePath'] is! String ||
        json['kind'] is! String ||
        json['width'] is! int ||
        json['height'] is! int ||
        json['firstEdgeLong'] is! bool ||
        json['points'] is! List) {
      return null;
    }
    ReferenceKind? kind;
    for (final value in ReferenceKind.values) {
      if (value.name == json['kind']) kind = value;
    }
    if (kind == null) return null;
    final rawPoints = json['points'] as List;
    if (rawPoints.length != 2 && rawPoints.length != 4) return null;
    final points = <Point<double>>[];
    for (final point in rawPoints) {
      if (point is! Map || point['x'] is! num || point['y'] is! num) {
        return null;
      }
      points.add(
        Point((point['x'] as num).toDouble(), (point['y'] as num).toDouble()),
      );
    }
    final rawLength = json['lengthCm'];
    if (rawLength != null && rawLength is! num) return null;
    return create(
      imagePath: json['imagePath'] as String,
      kind: kind,
      width: json['width'] as int,
      height: json['height'] as int,
      points: points,
      firstEdgeLong: json['firstEdgeLong'] as bool,
      lengthCm: (rawLength as num?)?.toDouble(),
    );
  }
}
