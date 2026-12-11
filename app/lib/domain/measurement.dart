import 'dart:math';

/// The physical edge/diameter that the selected points must mark.
enum ReferenceKind { a4, cd, id1, ruler30, tape100 }

extension ReferenceKindDetails on ReferenceKind {
  String get label => switch (this) {
    ReferenceKind.a4 => 'Hoja A4 (lado largo)',
    ReferenceKind.cd => 'CD (diámetro)',
    ReferenceKind.id1 => 'Tarjeta ID-1 (lado largo)',
    ReferenceKind.ruler30 => 'Regla de 30 cm',
    ReferenceKind.tape100 => 'Cinta métrica (tramo de 100 cm)',
  };

  double get defaultReferenceLengthCm => switch (this) {
    ReferenceKind.a4 => 29.7,
    ReferenceKind.cd => 12.0,
    ReferenceKind.id1 => 8.56,
    ReferenceKind.ruler30 => 30.0,
    ReferenceKind.tape100 => 100.0,
  };
}

/// Estimates the visible object segment using a known reference in the same
/// plane of a single photo. This ratio does not correct perspective or infer 3D.
/// Returns null if the result is invalid or longer than 10 m (a PoC safety cap).
double? estimateVisibleSegmentCm({
  required Point<double> referenceA,
  required Point<double> referenceB,
  required Point<double> objectA,
  required Point<double> objectB,
  required double referenceLengthCm,
}) {
  if (!referenceLengthCm.isFinite || referenceLengthCm <= 0) return null;
  for (final point in [referenceA, referenceB, objectA, objectB]) {
    if (!point.x.isFinite || !point.y.isFinite) return null;
  }
  final referencePixels = referenceA.distanceTo(referenceB);
  if (!referencePixels.isFinite || referencePixels == 0) return null;
  final objectPixels = objectA.distanceTo(objectB);
  if (!objectPixels.isFinite || objectPixels == 0) return null;
  final estimate = (referenceLengthCm / referencePixels) * objectPixels;
  return estimate.isFinite && estimate > 0 && estimate <= 1000
      ? estimate
      : null;
}
