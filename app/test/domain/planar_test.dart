import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mudanza/domain/measurement.dart';
import 'package:mudanza/domain/planar.dart';

List<Point<double>> _rect(double x, double y, double w, double h) => [
  Point(x, y),
  Point(x + w, y),
  Point(x + w, y + h),
  Point(x, y + h),
];

void main() {
  final a4 = _rect(380, 300, 148.5, 105);
  final front = _rect(100, 100, 700, 450);

  PlaneSize? measure({
    List<Point<double>>? marker,
    List<Point<double>>? face,
    int width = 1000,
    int height = 800,
    ReferenceKind kind = ReferenceKind.a4,
    bool firstEdgeLong = true,
  }) => measurePlane(
    marker: marker ?? a4,
    face: face ?? front,
    width: width,
    height: height,
    kind: kind,
    firstEdgeLong: firstEdgeLong,
  );

  test('measures a frontal 140 × 90 cm face from A4 at 5 px/cm', () {
    final size = measure();
    expect(size, isNotNull);
    expect(size!.acrossCm, closeTo(140, 1e-8));
    expect(size.downCm, closeTo(90, 1e-8));
  });

  test('recovers 160 × 95 cm under oblique projection, not pixel ratio', () {
    // Synthetic camera projects centimetres into the same photo for both quads.
    Point<double> project(Point<double> p) {
      final z = 1 + .002 * p.x + .001 * p.y;
      return Point((6 * p.x + p.y + 90) / z, (5 * p.y + .7 * p.x + 80) / z);
    }

    final size = measure(
      marker: _rect(38, 42, 29.7, 21).map(project).toList(),
      face: _rect(0, 0, 160, 95).map(project).toList(),
    )!;
    expect(size.acrossCm, closeTo(160, 1e-8));
    expect(size.downCm, closeTo(95, 1e-8));
  });

  test('uses the second edge as long on a rotated ID-1, not the face', () {
    // Rotate the card independently of the furniture, at 10 px/cm.
    final card = _rect(0, 0, 5.398, 8.56)
        .map((p) => Point(450 + 8 * p.x - 6 * p.y, 300 + 6 * p.x + 8 * p.y))
        .toList();
    final size = measure(
      marker: card,
      kind: ReferenceKind.id1,
      firstEdgeLong: false,
    )!;
    expect(size.acrossCm, closeTo(70, 1e-8));
    expect(size.downCm, closeTo(45, 1e-8));
  });

  test('does not fabricate a rectangular scale for other references', () {
    for (final kind in [
      ReferenceKind.cd,
      ReferenceKind.ruler30,
      ReferenceKind.tape100,
    ]) {
      expect(measure(kind: kind), isNull, reason: kind.name);
    }
  });

  test('averages opposite lengths despite imperfect face corners', () {
    final noisy = [...front]..[2] = const Point(804, 547);
    final size = measure(face: noisy)!;
    expect(size.acrossCm, closeTo((700 + sqrt(704 * 704 + 3 * 3)) / 10, 1e-8));
    expect(size.downCm, closeTo((450 + sqrt(447 * 447 + 4 * 4)) / 10, 1e-8));
  });

  test('requires exactly four corners for each quadrilateral', () {
    for (final corners in [
      <Point<double>>[...a4, a4.first],
      a4.sublist(1),
      <Point<double>>[],
    ]) {
      expect(measure(marker: corners), isNull);
      expect(measure(face: corners), isNull);
    }
  });

  test('requires finite pixels with a visible margin inside the image', () {
    for (final bad in <Point<double>>[
      const Point(double.nan, 200),
      const Point(100, double.infinity),
      const Point(-1, 150),
      const Point(300, 801),
      const Point(0, 100),
    ]) {
      expect(measure(marker: [...a4]..[0] = bad), isNull);
      expect(measure(face: [...front]..[0] = bad), isNull);
    }
    expect(measure(width: 800), isNull);
    expect(measure(height: 551), isNull);
    expect(measure(width: 0), isNull);
    expect(measure(height: -1), isNull);
  });

  test('requires strictly convex clockwise TL, TR, BR, BL corners', () {
    for (final q in [a4, front]) {
      final mid = (q[0] + q[2]) * .5;
      for (final bad in [
        q.reversed.toList(),
        [q[0], q[2], q[1], q[3]],
        [q[1], q[2], q[3], q[0]],
        [q[0], q[1], q[1], q[3]],
        [q[0], q[1], mid, q[3]],
        [q[0], q[1], (q[0] + mid) * .5, q[3]],
      ]) {
        final result = q == a4 ? measure(marker: bad) : measure(face: bad);
        expect(result, isNull, reason: '$bad');
      }
    }
  });

  test(
    'requires the full marker strictly inside the face, not just its box',
    () {
      expect(measure(marker: _rect(50, 200, 148.5, 105)), isNull);
      expect(measure(marker: _rect(101, 200, 148.5, 105)), isNull);
      expect(measure(face: a4), isNull);
      final diamond = <Point<double>>[
        const Point(400, 40),
        const Point(800, 340),
        const Point(500, 740),
        const Point(100, 440),
      ];
      expect(
        measure(marker: _rect(120, 110, 148.5, 105), face: diamond),
        isNull,
      );
    },
  );

  test('rejects under-resolved and nearly collinear reference corners', () {
    expect(measure(marker: _rect(380, 300, 29.7, 21)), isNull);
    // Each edge exceeds 100 px, but the perpendicular separation is tiny.
    final flat = <Point<double>>[
      const Point(250, 300),
      const Point(410, 300),
      const Point(520, 300.0001),
      const Point(360, 300.0001),
    ];
    expect(measure(marker: flat), isNull);
  });

  test('applies the 10 m safety cap on either axis', () {
    // Use a high-resolution central marker so extrapolation is not the limit.
    for (final horizontal in [true, false]) {
      final w = horizontal ? 10200.0 : 900.0;
      final h = horizontal ? 900.0 : 10200.0;
      expect(
        measure(
          marker: _rect(w / 2, h / 2, 297, 210),
          face: _rect(100, 100, w, h),
          width: 10500,
          height: 10500,
        ),
        isNull,
      );
    }
  });

  test('rejects a face approaching or crossing the projective horizon', () {
    Point<double> project(Point<double> p) {
      final z = 1 + .03 * p.x;
      return Point(100 + 14 * p.x / z, 100 + 14 * p.y / z);
    }

    final marker = _rect(6, 8, 29.7, 21).map(project).toList();
    // Even an exact rectangle is unsafe with a 5.5:1 depth swing.
    final steep = _rect(0, 0, 150, 45).map(project).toList();
    expect(measure(marker: marker, face: steep), isNull);
    // The denominator changes sign between the left and right edges.
    expect(measure(marker: marker), isNull);
  });

  test('rejects equal opposite lengths with non-right rectified angles', () {
    final skew = <Point<double>>[
      const Point(100, 100),
      const Point(750, 100),
      const Point(930, 550),
      const Point(280, 550),
    ];
    expect(measure(face: skew), isNull);
  });

  test('rejects near-square angles with inconsistent opposite lengths', () {
    final trapezoid = <Point<double>>[
      const Point(250, 60),
      const Point(650, 60),
      const Point(710, 710),
      const Point(190, 710),
    ];
    expect(measure(face: trapezoid), isNull);
  });

  test('rejects extreme foreshortening despite long, well-separated edges', () {
    // Rectifying this marker stretches one physical direction over 8× more.
    expect(measure(marker: _rect(160, 220, 500, 40)), isNull);
  });

  test('rejects unstable extrapolation from a distant corner of the face', () {
    // The card is sharp enough locally; the far end is not constrained well.
    final smallCard = _rect(160, 160, 68.48, 43.184);
    expect(
      measure(
        marker: smallCard,
        kind: ReferenceKind.id1,
        width: 2400,
        height: 1500,
        face: _rect(100, 100, 2080, 1200),
      ),
      isNull,
    );
  });

  test('does not measure a second trace of the reference as furniture', () {
    final paperBorder = _rect(375, 295, 158.5, 115);
    expect(measure(face: paperBorder), isNull);
  });
}
