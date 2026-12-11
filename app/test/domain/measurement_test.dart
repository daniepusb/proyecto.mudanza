import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mudanza/domain/measurement.dart';

void main() {
  test('labels each supported reference in Spanish with the measured edge', () {
    expect(ReferenceKind.values, [
      ReferenceKind.a4,
      ReferenceKind.cd,
      ReferenceKind.id1,
      ReferenceKind.ruler30,
      ReferenceKind.tape100,
    ]);
    expect(ReferenceKind.a4.label, 'Hoja A4 (lado largo)');
    expect(ReferenceKind.cd.label, 'CD (diámetro)');
    expect(ReferenceKind.id1.label, 'Tarjeta ID-1 (lado largo)');
    expect(ReferenceKind.ruler30.label, 'Regla de 30 cm');
    expect(ReferenceKind.tape100.label, 'Cinta métrica (tramo de 100 cm)');
  });

  test('uses the marked edge or diameter as the default length in cm', () {
    expect(ReferenceKind.a4.defaultReferenceLengthCm, 29.7);
    expect(ReferenceKind.cd.defaultReferenceLengthCm, 12.0);
    expect(ReferenceKind.id1.defaultReferenceLengthCm, 8.56);
    expect(ReferenceKind.ruler30.defaultReferenceLengthCm, 30.0);
    expect(ReferenceKind.tape100.defaultReferenceLengthCm, 100.0);
  });

  test('rejects coincident reference endpoints', () {
    expect(
      estimateVisibleSegmentCm(
        referenceA: const Point<double>(2, 3),
        referenceB: const Point<double>(2, 3),
        objectA: const Point<double>(0, 0),
        objectB: const Point<double>(20, 0),
        referenceLengthCm: 12,
      ),
      isNull,
    );
  });

  test('rejects coincident object endpoints', () {
    expect(
      estimateVisibleSegmentCm(
        referenceA: const Point<double>(0, 0),
        referenceB: const Point<double>(100, 0),
        objectA: const Point<double>(4, 5),
        objectB: const Point<double>(4, 5),
        referenceLengthCm: 12,
      ),
      isNull,
    );
  });

  test('rejects nonpositive and nonfinite reference lengths', () {
    for (final referenceLengthCm in [
      0.0,
      -5.0,
      double.nan,
      double.infinity,
      double.negativeInfinity,
    ]) {
      expect(
        estimateVisibleSegmentCm(
          referenceA: const Point<double>(0, 0),
          referenceB: const Point<double>(100, 0),
          objectA: const Point<double>(0, 0),
          objectB: const Point<double>(50, 0),
          referenceLengthCm: referenceLengthCm,
        ),
        isNull,
        reason: 'Invalid reference length: $referenceLengthCm',
      );
    }
  });

  test('rejects nonfinite coordinates at any selected endpoint', () {
    const referenceA = Point<double>(0, 0);
    const referenceB = Point<double>(100, 0);
    const objectA = Point<double>(0, 0);
    const objectB = Point<double>(50, 0);
    for (final invalidPoint in [
      const Point<double>(double.nan, 0),
      const Point<double>(double.infinity, 0),
      const Point<double>(0, double.negativeInfinity),
    ]) {
      for (var index = 0; index < 4; index++) {
        final points = [referenceA, referenceB, objectA, objectB];
        points[index] = invalidPoint;
        expect(
          estimateVisibleSegmentCm(
            referenceA: points[0],
            referenceB: points[1],
            objectA: points[2],
            objectB: points[3],
            referenceLengthCm: 12,
          ),
          isNull,
          reason: 'Endpoint $index with $invalidPoint',
        );
      }
    }
  });

  test('rejects distances that overflow from finite endpoints', () {
    expect(
      estimateVisibleSegmentCm(
        referenceA: const Point<double>(0, 0),
        referenceB: const Point<double>(1e308, 1e308),
        objectA: const Point<double>(0, 0),
        objectB: const Point<double>(50, 0),
        referenceLengthCm: 12,
      ),
      isNull,
    );
    expect(
      estimateVisibleSegmentCm(
        referenceA: const Point<double>(0, 0),
        referenceB: const Point<double>(100, 0),
        objectA: const Point<double>(0, 0),
        objectB: const Point<double>(1e308, 1e308),
        referenceLengthCm: 12,
      ),
      isNull,
    );
  });

  test('does not report an implausibly large visible segment', () {
    expect(
      estimateVisibleSegmentCm(
        referenceA: const Point<double>(0, 0),
        referenceB: const Point<double>(0.000001, 0),
        objectA: const Point<double>(0, 0),
        objectB: const Point<double>(100, 0),
        referenceLengthCm: 30,
      ),
      isNull,
    );
    expect(
      estimateVisibleSegmentCm(
        referenceA: const Point<double>(0, 0),
        referenceB: const Point<double>(30, 0),
        objectA: const Point<double>(0, 0),
        objectB: const Point<double>(1000, 0),
        referenceLengthCm: 30,
      ),
      closeTo(1000, 1e-10),
    );
  });

  test('scales a visible segment by a known same-plane reference', () {
    final length = estimateVisibleSegmentCm(
      referenceA: const Point<double>(10, 20),
      referenceB: const Point<double>(110, 20),
      objectA: const Point<double>(30, 40),
      objectB: const Point<double>(30, 290),
      referenceLengthCm: 20,
    );

    expect(length, closeTo(50, 1e-10));
  });
}
