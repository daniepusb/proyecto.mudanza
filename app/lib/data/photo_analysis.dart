import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../domain/measurement.dart';
import '../domain/planar.dart';
import '../domain/quad_detector.dart';

/// A candidate, not an independently proven identity or coplanar surface.
class PlaneProposal {
  PlaneProposal({
    required this.marker,
    required this.face,
    required this.width,
    required this.height,
    required this.firstEdgeLong,
  });

  final List<Point<double>> marker;
  final List<Point<double>> face;
  final int width;
  final int height;
  final bool firstEdgeLong;
}

/// Decodes the already-sanitized private photo and scans at bounded resolution.
/// No HTTP request, OCR, SDK, model download, or external image processing.
Future<PlaneProposal?> analyzeLocalPhoto(
  String path,
  ReferenceKind kind,
) async {
  if (kind != ReferenceKind.a4 && kind != ReferenceKind.id1) return null;
  final file = File(path);
  final size = await file.length();
  if (size <= 0 || size > 70 * 1024 * 1024) return null;
  final bytes = await file.readAsBytes();
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: 640,
    allowUpscaling: false,
  );
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      if (image.width < 64 ||
          image.height < 64 ||
          image.width > 1280 ||
          image.height > 1280) {
        return null;
      }
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (pixels == null) return null;
      final pair = await compute(_detect, (
        pixels: pixels.buffer.asUint8List(
          pixels.offsetInBytes,
          pixels.lengthInBytes,
        ),
        width: image.width,
        height: image.height,
        kind: kind.index,
      ));
      if (pair == null) return null;
      final marker = pair.marker;
      final face = pair.face;
      final first =
          marker[0].distanceTo(marker[1]) >= marker[1].distanceTo(marker[2]);
      final measure = measurePlane(
        marker: marker,
        face: face,
        width: image.width,
        height: image.height,
        kind: kind,
        firstEdgeLong: first,
      );
      final reversed = measure == null
          ? measurePlane(
              marker: marker,
              face: face,
              width: image.width,
              height: image.height,
              kind: kind,
              firstEdgeLong: !first,
            )
          : null;
      if (measure == null && reversed == null) return null;
      return PlaneProposal(
        marker: List.unmodifiable(marker),
        face: List.unmodifiable(face),
        width: image.width,
        height: image.height,
        firstEdgeLong: measure == null ? !first : first,
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

QuadPair? _detect(
  ({Uint8List pixels, int width, int height, int kind}) frame,
) => detectQuads(
  frame.pixels,
  frame.width,
  frame.height,
  ReferenceKind.values[frame.kind],
);
