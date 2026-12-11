import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mudanza/domain/inventory.dart';

void main() {
  group('FurnitureItem', () {
    test(
      'calculates envelope volume from manual dimensions without a photo',
      () {
        final item = FurnitureItem(
          id: 'silla-1',
          name: 'Silla',
          widthCm: 120,
          heightCm: 80,
          depthCm: 60,
        );

        expect(item.volumeM3, closeTo(0.576, 1e-12));
        expect(item.imagePath, isNull);
        expect(item.isEstimated, isFalse);
      },
    );

    test('has no volume when any dimension is absent', () {
      final items = [
        FurnitureItem(id: 'silla', name: 'Silla'),
        FurnitureItem(id: 'sofa', name: 'Sofá', heightCm: 80, depthCm: 60),
        FurnitureItem(id: 'mesa', name: 'Mesa', widthCm: 120, depthCm: 60),
        FurnitureItem(id: 'cama', name: 'Cama', widthCm: 120, heightCm: 80),
      ];

      for (final item in items) {
        expect(item.volumeM3, isNull, reason: item.name);
      }
    });

    test('rejects nonpositive or nonfinite supplied dimensions', () {
      for (final invalid in [
        0.0,
        -1.0,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        expect(
          () => FurnitureItem(id: '1', name: 'Silla', widthCm: invalid),
          throwsArgumentError,
        );
        expect(
          () => FurnitureItem(id: '2', name: 'Mesa', heightCm: invalid),
          throwsArgumentError,
        );
        expect(
          () => FurnitureItem(id: '3', name: 'Cama', depthCm: invalid),
          throwsArgumentError,
        );
      }
    });

    test(
      'rejects dimensions whose computed volume is not positive and finite',
      () {
        expect(
          () => FurnitureItem(
            id: 'huge',
            name: 'Sofá',
            widthCm: 1e200,
            heightCm: 1e200,
            depthCm: 1e200,
          ),
          throwsArgumentError,
        );
        expect(
          () => FurnitureItem(
            id: 'tiny',
            name: 'Mesa',
            widthCm: 1e-200,
            heightCm: 1e-200,
            depthCm: 1e-200,
          ),
          throwsArgumentError,
        );
      },
    );

    test('round-trips an estimated item with a local photo and reference', () {
      final item = FurnitureItem(
        id: 'sofa-1',
        name: 'Sofá',
        widthCm: 200,
        heightCm: 90,
        depthCm: 80,
        imagePath: '/private/photos/sofa.png',
        isEstimated: true,
        referenceId: 'a4',
      );

      final restored = FurnitureItem.fromJson(
        jsonDecode(jsonEncode(item.toJson())) as Map<String, dynamic>,
      );

      expect(restored.id, 'sofa-1');
      expect(restored.name, 'Sofá');
      expect(restored.widthCm, 200);
      expect(restored.heightCm, 90);
      expect(restored.depthCm, 80);
      expect(restored.imagePath, '/private/photos/sofa.png');
      expect(restored.isEstimated, isTrue);
      expect(restored.referenceId, 'a4');
      expect(restored.volumeM3, closeTo(1.44, 1e-12));
    });

    test(
      'preserves unknown measurements in JSON and accepts a sparse record',
      () {
        final item = FurnitureItem(id: 'mesa-1', name: 'Mesa', widthCm: 120);
        final encoded = item.toJson();
        expect(encoded['heightCm'], isNull);
        expect(encoded['depthCm'], isNull);
        expect(encoded['imagePath'], isNull);
        expect(encoded['referenceId'], isNull);

        final decoded = FurnitureItem.fromJson(
          jsonDecode(jsonEncode(encoded)) as Map<String, dynamic>,
        );
        expect(decoded.heightCm, isNull);
        expect(decoded.depthCm, isNull);
        expect(decoded.volumeM3, isNull);

        final sparse = FurnitureItem.fromJson({
          'id': 'cama-1',
          'name': 'Cama',
          'widthCm': 120,
        });
        expect(sparse.widthCm, 120);
        expect(sparse.heightCm, isNull);
        expect(sparse.isEstimated, isFalse);
        expect(sparse.volumeM3, isNull);
      },
    );
  });

  group('InventorySummary', () {
    test('keeps only measurable volume in an incomplete inventory', () {
      final summary = InventorySummary.fromItems([
        FurnitureItem(
          id: 'silla',
          name: 'Silla',
          widthCm: 120,
          heightCm: 80,
          depthCm: 60,
        ),
        FurnitureItem(id: 'mesa', name: 'Mesa', widthCm: 120, heightCm: 80),
      ]);

      expect(summary.knownVolumeM3, closeTo(0.576, 1e-12));
      expect(summary.missingCount, 1);
      expect(summary.isComplete, isFalse);
      expect(summary.recommendedTruck, isNull);
    });

    test('includes numeric estimates in the total and counts uncertainty', () {
      final summary = InventorySummary.fromItems([
        FurnitureItem(
          id: 'silla',
          name: 'Silla',
          widthCm: 120,
          heightCm: 80,
          depthCm: 60,
        ),
        FurnitureItem(
          id: 'sofa',
          name: 'Sofá',
          widthCm: 200,
          heightCm: 90,
          depthCm: 80,
          isEstimated: true,
        ),
      ]);

      expect(summary.knownVolumeM3, closeTo(2.016, 1e-12));
      expect(summary.estimatedCount, 1);
      expect(summary.missingCount, 0);
      expect(summary.isComplete, isTrue);
    });

    test('selects the smallest truck capacity for a complete inventory', () {
      for (final (count, expectedTruck) in <(int, String?)>[
        (1, 'C1'),
        (10, 'C1'),
        (11, 'C2'),
        (12, 'C2'),
        (13, 'C3'),
        (20, 'C3'),
        (21, null),
      ]) {
        final items = List.generate(
          count,
          (index) => FurnitureItem(
            id: '$index',
            name: 'Silla',
            widthCm: 100,
            heightCm: 100,
            depthCm: 100,
          ),
        );
        final summary = InventorySummary.fromItems(items);
        expect(summary.knownVolumeM3, closeTo(count.toDouble(), 1e-12));
        expect(summary.recommendedTruck, expectedTruck, reason: '$count m³');
      }
    });

    test('does not recommend a truck for an empty inventory', () {
      final summary = InventorySummary.fromItems([]);

      expect(summary.knownVolumeM3, 0);
      expect(summary.missingCount, 0);
      expect(summary.estimatedCount, 0);
      expect(summary.isComplete, isTrue);
      expect(summary.recommendedTruck, isNull);
    });
  });
}
