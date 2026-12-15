import 'dart:math';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mudanza/domain/calibration.dart';
import 'package:mudanza/domain/inventory.dart';
import 'package:mudanza/domain/measurement.dart';

void main() {
  const a = Point<double>(100, 100), b = Point<double>(200, 100);
  test(
    'one-photo calibration survives inventory serialization, not photo swap',
    () {
      final saved = SavedPhotoCalibration.create(
        imagePath: '/private/photo-a.png',
        kind: ReferenceKind.ruler30,
        width: 500,
        height: 300,
        points: [a, b],
        firstEdgeLong: true,
        lengthCm: 20,
      )!;
      final original = FurnitureItem(
        id: 'm',
        name: 'Mesa',
        imagePath: '/private/photo-a.png',
        photoCalibration: saved,
      );
      final restored = FurnitureItem.fromJson(
        jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
      );
      expect(restored.photoCalibration?.points, [a, b]);
      expect(restored.photoCalibration?.lengthCm, 20);
      expect(
        restored.photoCalibration
            ?.restore('/private/photo-a.png')
            ?.measure(const Point(100, 160), const Point(250, 160)),
        closeTo(30, .001),
      );
      expect(
        restored.photoCalibration?.restore('/private/photo-b.png'),
        isNull,
      );
      final corrupted = Map<String, dynamic>.from(restored.toJson())
        ..['photoCalibration'] = {'kind': 'a4', 'points': []};
      expect(FurnitureItem.fromJson(corrupted).photoCalibration, isNull);
    },
  );
  test('a calibrated visible segment scales one independently marked axis', () {
    final calibration = PhotoCalibration.segment(
      kind: ReferenceKind.ruler30,
      width: 500,
      height: 300,
      first: a,
      second: b,
      lengthCm: 20,
    );
    expect(calibration, isNotNull);
    expect(
      calibration!.measure(const Point(100, 160), const Point(250, 160)),
      closeTo(30, 0.001),
    );
    expect(
      calibration.measure(const Point(100, 160), const Point(100, 160)),
      isNull,
    );
  });

  test(
    'rejects invalid endpoints and scale instead of fabricating a length',
    () {
      expect(
        PhotoCalibration.segment(
          kind: ReferenceKind.cd,
          width: 500,
          height: 300,
          first: a,
          second: a,
          lengthCm: 12,
        ),
        isNull,
      );
      expect(
        PhotoCalibration.segment(
          kind: ReferenceKind.cd,
          width: 500,
          height: 300,
          first: const Point(0, 100),
          second: b,
          lengthCm: 12,
        ),
        isNull,
      );
      expect(
        PhotoCalibration.segment(
          kind: ReferenceKind.cd,
          width: 500,
          height: 300,
          first: a,
          second: b,
          lengthCm: 0,
        ),
        isNull,
      );
      final valid = PhotoCalibration.segment(
        kind: ReferenceKind.cd,
        width: 500,
        height: 300,
        first: a,
        second: b,
        lengthCm: 12,
      )!;
      expect(valid.measure(const Point(0, 10), const Point(200, 20)), isNull);
    },
  );

  test('four A4 corners rectify oblique same-plane endpoints', () {
    Point<double> project(Point<double> p) {
      final z = 1 + .002 * p.x + .001 * p.y;
      return Point((6 * p.x + p.y + 90) / z, (5 * p.y + .7 * p.x + 80) / z);
    }

    final marker = <Point<double>>[
      const Point(38, 42),
      const Point(67.7, 42),
      const Point(67.7, 63),
      const Point(38, 63),
    ].map(project).toList();
    final calibration = PhotoCalibration.quad(
      kind: ReferenceKind.a4,
      width: 1000,
      height: 800,
      corners: marker,
      firstEdgeLong: true,
    );
    expect(calibration, isNotNull);
    expect(
      calibration!.measure(
        project(const Point(5, 5)),
        project(const Point(125, 5)),
      ),
      closeTo(120, 0.001),
    );
    expect(
      calibration.measure(const Point(-1, 0), project(const Point(30, 30))),
      isNull,
    );
    expect(
      PhotoCalibration.quad(
        kind: ReferenceKind.a4,
        width: 1000,
        height: 800,
        corners: [marker[0], marker[1], marker[1], marker[3]],
        firstEdgeLong: true,
      ),
      isNull,
    );
  });
}
