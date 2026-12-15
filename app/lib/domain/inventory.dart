import 'calibration.dart';

/// Legacy measurements have no recorded origin; review flags uncertain data.
enum AxisSource { manual, assisted, automatic, legacy, review, missing }

class AxisInfo {
  const AxisInfo(this.source, {this.referenceId, this.planeConfirmed = false});

  static final _sources = AxisSource.values.asNameMap();

  factory AxisInfo._fromJson(Object? json) {
    if (json is! Map) return const AxisInfo(AxisSource.review);
    final source = _sources[json['source']];
    final referenceId = json['referenceId'];
    final planeConfirmed = json['planeConfirmed'];
    if (source == null || referenceId is! String? || planeConfirmed is! bool?) {
      return const AxisInfo(AxisSource.review);
    }
    return AxisInfo(
      source,
      referenceId: referenceId,
      planeConfirmed: planeConfirmed ?? false,
    );
  }

  final AxisSource source;
  final String? referenceId;
  final bool planeConfirmed;

  Map<String, dynamic> toJson() => {
    'source': source.name,
    'referenceId': referenceId,
    'planeConfirmed': planeConfirmed,
  };
}

/// A furniture entry, with dimensions in centimetres when available.
class FurnitureItem {
  FurnitureItem({
    required this.id,
    required this.name,
    this.widthCm,
    this.heightCm,
    this.depthCm,
    this.imagePath,
    this.photoCalibration,
    bool isEstimated = false,
    this.referenceId,
    Map<String, AxisInfo>? axes,
  }) : _reportedEstimated = isEstimated,
       axes = Map.unmodifiable({
         'width': _axis(widthCm, axes?['width']),
         'height': _axis(heightCm, axes?['height']),
         'depth': _axis(depthCm, axes?['depth']),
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

  // The number determines availability. A global flag or reference cannot
  // establish which axis was estimated, nor confirm its plane.
  static AxisInfo _axis(double? value, AxisInfo? info) {
    if (value == null) return const AxisInfo(AxisSource.missing);
    if (info == null) return const AxisInfo(AxisSource.legacy);
    if (info.source == AxisSource.missing ||
        (info.source == AxisSource.legacy && info.planeConfirmed)) {
      return const AxisInfo(AxisSource.review);
    }
    return info;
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
  final SavedPhotoCalibration? photoCalibration;
  final bool _reportedEstimated;
  final String? referenceId;
  final Map<String, AxisInfo> axes;

  bool get isEstimated =>
      _reportedEstimated ||
      axes.values.any(
        (axis) =>
            axis.source == AxisSource.assisted ||
            axis.source == AxisSource.automatic ||
            axis.source == AxisSource.review,
      );

  /// JSON keeps nullable fields so an unknown dimension never becomes zero.
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'widthCm': widthCm,
    'heightCm': heightCm,
    'depthCm': depthCm,
    'imagePath': imagePath,
    if (photoCalibration != null)
      'photoCalibration': photoCalibration!.toJson(),
    'isEstimated': isEstimated,
    'referenceId': referenceId,
    'axes': axes.map((key, info) => MapEntry(key, info.toJson())),
  };

  factory FurnitureItem.fromJson(Map<String, dynamic> json) => FurnitureItem(
    id: json['id'] as String,
    name: json['name'] as String,
    widthCm: (json['widthCm'] as num?)?.toDouble(),
    heightCm: (json['heightCm'] as num?)?.toDouble(),
    depthCm: (json['depthCm'] as num?)?.toDouble(),
    imagePath: json['imagePath'] as String?,
    photoCalibration: SavedPhotoCalibration.fromJson(json['photoCalibration']),
    isEstimated: json['isEstimated'] as bool? ?? false,
    referenceId: json['referenceId'] as String?,
    axes: _readAxes(json['axes']),
  );

  static Map<String, AxisInfo>? _readAxes(Object? json) {
    if (json == null) return null;
    const keys = ['width', 'height', 'depth'];
    if (json is! Map) {
      return {for (final key in keys) key: const AxisInfo(AxisSource.review)};
    }
    return {
      for (final key in keys)
        if (json.containsKey(key)) key: AxisInfo._fromJson(json[key]),
    };
  }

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
