import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mudanza/domain/measurement.dart';
import 'package:mudanza/domain/quad_detector.dart';

typedef _Quad = List<Point<double>>;

_Quad _rect(double x, double y, double w, double h) => [
  Point(x, y),
  Point(x + w, y),
  Point(x + w, y + h),
  Point(x, y + h),
];

const _width = 560;
const _height = 400;
final _face = _rect(40, 35, 480, 320);
final _paper = _rect(183, 118, 148, 105);

Uint8List _scene(
  _Quad face,
  _Quad marker, {
  int Function(int x, int y, int value)? shade,
}) {
  final pixels = Uint8List(_width * _height * 4);
  for (var y = 0; y < _height; y++) {
    for (var x = 0; x < _width; x++) {
      var value = _inside(marker, x, y)
          ? 245
          : _inside(face, x, y)
          ? 120
          : 40;
      if (shade != null) value = shade(x, y, value).clamp(0, 255);
      final i = (y * _width + x) * 4;
      pixels[i] = pixels[i + 1] = pixels[i + 2] = value;
      pixels[i + 3] = 255;
    }
  }
  return pixels;
}

bool _inside(_Quad polygon, int x, int y) {
  for (var i = 0; i < polygon.length; i++) {
    final a = polygon[i], b = polygon[(i + 1) % polygon.length];
    if ((b.x - a.x) * (y - a.y) < (b.y - a.y) * (x - a.x)) return false;
  }
  return true;
}

void _expectCorners(_Quad actual, _Quad expected) {
  expect(actual, hasLength(4));
  for (var i = 0; i < 4; i++) {
    expect(
      actual[i].distanceTo(expected[i]),
      lessThan(2),
      reason: 'corner $i: $actual vs $expected',
    );
  }
}

void main() {
  test('rejects a face when strong external clutter obscures its outline', () {
    final face = _rect(100, 79, 363, 249);
    final pixels = _scene(
      face,
      _paper,
      shade: (x, y, v) => v == 40 && x % 68 < 29 ? 222 : v,
    );
    expect(detectQuads(pixels, _width, _height, ReferenceKind.a4), isNull);
  });

  test('follows the face boundary even when a background edge joins it', () {
    final pixels = _scene(
      _face,
      _paper,
      shade: (x, y, v) => v == 40 && x > 295 ? 217 : v,
    );
    final pair = detectQuads(pixels, _width, _height, ReferenceKind.a4);
    expect(pair, isNotNull);
    _expectCorners(pair!.marker, _paper);
    _expectCorners(pair.face, _face);
  });

  test('hidden RGB of a transparent PNG is not visible evidence', () {
    final transparent = _scene(_face, _paper);
    for (var i = 3; i < transparent.length; i += 4) {
      transparent[i] = 0;
    }
    expect(detectQuads(transparent, _width, _height, ReferenceKind.a4), isNull);
  });

  test('does not treat a printed inset as a marker on a much larger face', () {
    final bordered = _scene(_face, _rect(65, 50, 412, 292));
    final small = _scene(_rect(145, 81, 118, 94), _rect(160, 96, 76, 54));
    for (final pixels in [bordered, small]) {
      expect(detectQuads(pixels, _width, _height, ReferenceKind.a4), isNull);
    }
  });

  test('rejects extreme taper despite four strong edges', () {
    const wedge = <Point<double>>[
      Point(190, 32),
      Point(370, 32),
      Point(470, 369),
      Point(90, 369),
    ];
    final pixels = _scene(wedge, _rect(232, 150, 88, 125));
    expect(detectQuads(pixels, _width, _height, ReferenceKind.a4), isNull);
  });

  test('requires visible straight sides, not just four extreme points', () {
    final notched = _scene(
      _face,
      _paper,
      shade: (x, y, v) => x > 90 && x < 252 && y < 97 ? 40 : v,
    );
    expect(detectQuads(notched, _width, _height, ReferenceKind.a4), isNull);
  });

  test('does not extrapolate a corner clipped out of the picture', () {
    const cropped = <Point<double>>[
      Point(-9, 15),
      Point(480, 54),
      Point(517, 349),
      Point(65, 366),
    ];
    final pixels = _scene(cropped, _paper);
    expect(detectQuads(pixels, _width, _height, ReferenceKind.a4), isNull);
  });

  test('rejects a marker too small to extrapolate over the face', () {
    final tiny = _rect(318, 165, 34, 24);
    expect(
      detectQuads(_scene(_face, tiny), _width, _height, ReferenceKind.a4),
      isNull,
    );
  });

  test('returns null for blank or malformed RGBA frames', () {
    const kind = ReferenceKind.a4;
    final blank = Uint8List(_width * _height * 4)
      ..fillRange(0, _width * _height * 4, 255);
    expect(detectQuads(blank, _width, _height, kind), isNull);
    expect(detectQuads(blank, -1, _height, kind), isNull);
    expect(detectQuads(Uint8List(20), _width, _height, kind), isNull);
    expect(detectQuads(blank, 1281, _height, kind), isNull);
  });

  test('leaves nonrectangular references to assisted measurement', () {
    final pixels = _scene(_face, _paper);
    for (final kind in [
      ReferenceKind.cd,
      ReferenceKind.ruler30,
      ReferenceKind.tape100,
    ]) {
      expect(detectQuads(pixels, _width, _height, kind), isNull);
    }
  });

  test('does not choose between two plausible markers on the same face', () {
    final other = _rect(362, 148, 105, 149);
    final pixels = _scene(
      _face,
      _paper,
      shade: (x, y, v) => _inside(other, x, y) ? 230 : v,
    );
    expect(detectQuads(pixels, _width, _height, ReferenceKind.a4), isNull);
  });

  test('separates the marker from wood grain touching both outlines', () {
    final pixels = _scene(
      _face,
      _paper,
      shade: (x, y, value) {
        if (value != 120) return value;
        return 120 + (24 * sin(y * .3 + sin(.035 * x))).round();
      },
    );
    final pair = detectQuads(pixels, _width, _height, ReferenceKind.a4);
    expect(pair, isNotNull);
    _expectCorners(pair!.marker, _paper);
    _expectCorners(pair.face, _face);
  });

  test(
    'finds a portrait ID-1 on grain with a light gradient and sensor noise',
    () {
      final card = _rect(318, 83, 63, 100);
      final noise = Random(23);
      final pixels = _scene(
        _face,
        card,
        shade: (x, y, value) {
          final light = 80 * x ~/ _width + 19 * y ~/ _height;
          final grain = (9 * sin(.42 * y + sin(.1 * x))).round();
          final level = value == 40
              ? 35
              : value == 120
              ? 71 + grain
              : 152;
          return level + light + noise.nextInt(31) - 15;
        },
      );
      final pair = detectQuads(pixels, _width, _height, ReferenceKind.id1);
      expect(pair, isNotNull);
      _expectCorners(pair!.marker, card);
      _expectCorners(pair.face, _face);
    },
  );

  test(
    'recovers the straight sides of a dark ID-1 with rounded corners and print',
    () {
      final card = _rect(129, 153, 127, 80);
      final pixels = _scene(
        _face,
        card,
        shade: (x, y, value) {
          if (value != 245) return value;
          final dx = x - x.clamp(134, 251), dy = y - y.clamp(158, 228);
          if (dx * dx + dy * dy > 25) return 120;
          return (y > 167 && y < 182 && x > 137 && x < 248) ? 231 : 37;
        },
      );
      final pair = detectQuads(pixels, _width, _height, ReferenceKind.id1);
      expect(pair, isNotNull);
      _expectCorners(pair!.marker, card);
      _expectCorners(pair.face, _face);
    },
  );

  test('fits an oblique face and a rotated portrait A4 independently', () {
    // One projective view of a 100 x 60 plane; the A4 is rotated 18 degrees.
    const face = <Point<double>>[
      Point(30, 24),
      Point(449.15, 51.69),
      Point(511.83, 311.13),
      Point(87.41, 330.91),
    ];
    const paper = <Point<double>>[
      Point(204.51, 90.74),
      Point(295.79, 124.15),
      Point(286.14, 256.59),
      Point(191.44, 226.17),
    ];
    final pair = detectQuads(
      _scene(face, paper),
      _width,
      _height,
      ReferenceKind.a4,
    );
    expect(pair, isNotNull);
    _expectCorners(pair!.marker, paper);
    _expectCorners(pair.face, face);
  });

  test('finds a landscape A4 and its whole face in clockwise pixel order', () {
    final pair = detectQuads(
      _scene(_face, _paper),
      _width,
      _height,
      ReferenceKind.a4,
    );
    expect(pair, isNotNull);
    _expectCorners(pair!.marker, _paper);
    _expectCorners(pair.face, _face);
  });
}
