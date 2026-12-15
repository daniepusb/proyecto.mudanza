import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mudanza/domain/inventory.dart';

FurnitureItem roundTrip(FurnitureItem item) => FurnitureItem.fromJson(
  jsonDecode(jsonEncode(item.toJson())) as Map<String, dynamic>,
);

void main() {
  test(
    'legacy records retain global flags without inventing axis evidence',
    () {
      for (final estimated in [false, true]) {
        final old = {
          'id': 'sofa-1',
          'name': 'Sofá',
          'widthCm': 190.5,
          'heightCm': 82,
          'depthCm': null,
          'imagePath': null,
          'isEstimated': estimated,
          'referenceId': 'a4',
        };
        final item = roundTrip(FurnitureItem.fromJson(old));
        final encoded = item.toJson();
        final legacy = {
          'source': 'legacy',
          'referenceId': null,
          'planeConfirmed': false,
        };
        expect(encoded.remove('axes'), {
          'width': legacy,
          'height': legacy,
          'depth': {
            'source': 'missing',
            'referenceId': null,
            'planeConfirmed': false,
          },
        });
        expect(encoded, old);
      }
    },
  );

  test('mixed measurements keep their own origin and evidence in JSON', () {
    final json = {
      'id': 'mesa-1',
      'name': 'Mesa',
      'widthCm': 110,
      'heightCm': 85.5,
      'depthCm': 50,
      'imagePath': '/private/photos/mesa.png',
      'isEstimated': true,
      'referenceId': 'a4',
      'axes': {
        'width': {
          'source': 'automatic',
          'referenceId': 'a4',
          'planeConfirmed': true,
        },
        'height': {
          'source': 'manual',
          'referenceId': null,
          'planeConfirmed': false,
        },
        'depth': {
          'source': 'assisted',
          'referenceId': 'cd',
          'planeConfirmed': false,
        },
      },
    };
    final restored = roundTrip(FurnitureItem.fromJson(json));
    expect(restored.axes['width']!.source, AxisSource.automatic);
    expect(restored.axes['width']!.planeConfirmed, isTrue);
    expect(restored.axes['height']!.source, AxisSource.manual);
    expect(restored.axes['depth']!.referenceId, 'cd');
    expect(restored.toJson(), json);
  });

  test(
    'each uncertain measured axis counts as estimated even when incomplete',
    () {
      for (final source in [
        AxisSource.assisted,
        AxisSource.automatic,
        AxisSource.review,
      ]) {
        final item = FurnitureItem(
          id: 'silla',
          name: 'Silla',
          widthCm: 45,
          heightCm: 88,
          isEstimated: false,
          axes: {'height': AxisInfo(source, referenceId: 'a4')},
        );
        expect(item.isEstimated, isTrue, reason: source.name);
        expect(item.toJson()['isEstimated'], isTrue);
        final restored = roundTrip(item);
        expect(restored.axes['width']!.source, AxisSource.legacy);
        expect(restored.axes['height']!.source, source);
        expect(restored.axes['depth']!.source, AxisSource.missing);
        final summary = InventorySummary.fromItems([restored]);
        expect(summary.estimatedCount, 1);
        expect(summary.missingCount, 1);
        expect(summary.knownVolumeM3, 0);
        expect(summary.recommendedTruck, isNull);
      }
    },
  );

  test(
    'a number marked missing needs review; an absent axis has no evidence',
    () {
      final item = FurnitureItem(
        id: 'mesa',
        name: 'Mesa',
        widthCm: 120,
        heightCm: 75,
        axes: const {
          'width': AxisInfo(AxisSource.missing),
          'height': AxisInfo(AxisSource.manual),
          'depth': AxisInfo(
            AxisSource.automatic,
            referenceId: 'a4',
            planeConfirmed: true,
          ),
        },
      );
      expect(item.axes['width']!.source, AxisSource.review);
      expect(item.isEstimated, isTrue);
      final restored = roundTrip(item);
      expect(restored.widthCm, 120);
      expect(restored.axes['width']!.source, AxisSource.review);
      expect(restored.axes['height']!.source, AxisSource.manual);
      expect(restored.axes['depth']!.source, AxisSource.missing);
      expect(restored.axes['depth']!.referenceId, isNull);
      expect(restored.axes['depth']!.planeConfirmed, isFalse);
      expect(restored.volumeM3, isNull);
    },
  );

  test('bad axis metadata flags only the affected measurement for review', () {
    for (final invalid in [
      {'source': 'legacy', 'planeConfirmed': true},
      {'source': 'unknown', 'referenceId': 'a4', 'planeConfirmed': true},
      {'source': 3},
      {'source': 'automatic', 'referenceId': 4},
      {'source': 'manual', 'planeConfirmed': 'true'},
      <String, dynamic>{},
      'manual',
    ]) {
      final item = roundTrip(
        FurnitureItem.fromJson({
          'id': 'cama',
          'name': 'Cama',
          'widthCm': 150,
          'heightCm': 48,
          'depthCm': 200,
          'axes': {
            'width': invalid,
            'height': {'source': 'manual'},
          },
        }),
      );
      final width = item.axes['width']!;
      expect(width.source, AxisSource.review, reason: '$invalid');
      expect(width.planeConfirmed, isFalse);
      expect(width.referenceId, isNull);
      expect(item.axes['height']!.source, AxisSource.manual);
      expect(item.axes['depth']!.source, AxisSource.legacy);
      expect(item.widthCm, 150);
      expect(item.volumeM3, closeTo(1.44, 1e-12));
      expect(item.isEstimated, isTrue);
    }
  });

  test('an unreadable axes container does not discard an old item', () {
    final restored = roundTrip(
      FurnitureItem.fromJson({
        'id': 'mesa-2',
        'name': 'Mesa',
        'depthCm': 60,
        'referenceId': 'a4',
        'axes': ['manual'],
      }),
    );
    expect(restored.depthCm, 60);
    expect(restored.referenceId, 'a4');
    expect(restored.axes['depth']!.source, AxisSource.review);
    expect(restored.axes['width']!.source, AxisSource.missing);
    expect(restored.axes['height']!.source, AxisSource.missing);
    expect(restored.isEstimated, isTrue);
  });
}
