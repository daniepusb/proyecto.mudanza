/// A furniture entry, with dimensions in centimetres when available.
class FurnitureItem {
  FurnitureItem({
    required this.id,
    required this.name,
    this.widthCm,
    this.heightCm,
    this.depthCm,
    this.imagePath,
    this.isEstimated = false,
    this.referenceId,
  }) {
    _validateDimension(widthCm, 'widthCm');
    _validateDimension(heightCm, 'heightCm');
    _validateDimension(depthCm, 'depthCm');
    final volume = volumeM3;
    if (volume != null && (!volume.isFinite || volume <= 0)) {
      throw ArgumentError.value(
        volume,
        'volumeM3',
        'must be positive and finite',
      );
    }
  }

  static void _validateDimension(double? value, String field) {
    if (value != null && (!value.isFinite || value <= 0)) {
      throw ArgumentError.value(value, field, 'must be positive and finite');
    }
  }

  final String id;
  final String name;
  final double? widthCm;
  final double? heightCm;
  final double? depthCm;
  final String? imagePath;
  final bool isEstimated;
  final String? referenceId;

  /// JSON keeps nullable fields so an unknown dimension never becomes zero.
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'widthCm': widthCm,
    'heightCm': heightCm,
    'depthCm': depthCm,
    'imagePath': imagePath,
    'isEstimated': isEstimated,
    'referenceId': referenceId,
  };

  factory FurnitureItem.fromJson(Map<String, dynamic> json) => FurnitureItem(
    id: json['id'] as String,
    name: json['name'] as String,
    widthCm: (json['widthCm'] as num?)?.toDouble(),
    heightCm: (json['heightCm'] as num?)?.toDouble(),
    depthCm: (json['depthCm'] as num?)?.toDouble(),
    imagePath: json['imagePath'] as String?,
    isEstimated: json['isEstimated'] as bool? ?? false,
    referenceId: json['referenceId'] as String?,
  );

  /// Bounding-box volume in cubic metres; not the physical volume of material.
  double? get volumeM3 {
    if (widthCm == null || heightCm == null || depthCm == null) return null;
    return widthCm! * heightCm! * depthCm! / 1000000;
  }
}

/// Aggregate of volumes that can actually be computed from the inventory.
class InventorySummary {
  const InventorySummary._({
    required this.knownVolumeM3,
    required this.missingCount,
    required this.estimatedCount,
  });

  factory InventorySummary.fromItems(List<FurnitureItem> items) {
    var knownVolumeM3 = 0.0;
    var missingCount = 0;
    var estimatedCount = 0;
    for (final item in items) {
      if (item.isEstimated) estimatedCount++;
      final volume = item.volumeM3;
      if (volume == null) {
        missingCount++;
      } else {
        knownVolumeM3 += volume;
      }
    }
    return InventorySummary._(
      knownVolumeM3: knownVolumeM3,
      missingCount: missingCount,
      estimatedCount: estimatedCount,
    );
  }

  final double knownVolumeM3;
  final int missingCount;
  final int estimatedCount;
  bool get isComplete => missingCount == 0;

  /// Orientative comparison of m³ alone, never a proof of physical fit.
  /// Null when any item is unmeasured or none of the fictitious trucks suffices.
  String? get recommendedTruck {
    if (!isComplete || knownVolumeM3 == 0) return null;
    if (knownVolumeM3 <= 10) return 'C1';
    if (knownVolumeM3 <= 12) return 'C2';
    if (knownVolumeM3 <= 20) return 'C3';
    return null;
  }
}
