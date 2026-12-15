import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/inventory.dart';
import '../domain/measurement.dart';

/// Local inventory and image storage. Imported photos are decoded to PNG
/// pixels without source metadata; visible sensitive details remain visible.
class LocalStore {
  LocalStore({Future<Directory> Function()? supportDirectory})
    : _supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _supportDirectory;
  static const _maxImageBytes = 5_000_000;
  // Lossless, metadata-free PNG can be much larger than the JPEG supplied
  // by a phone. Keep a separate bounded limit for the private stored copy.
  static const _maxStoredImageBytes = 70_000_000;
  static const _maxDecodedPixels = 16_000_000;
  static const _imageFolder = 'furniture_images';

  static Future<Uint8List> _readBounded(Stream<List<int>> stream) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (chunk.length > _maxImageBytes - builder.length) {
        throw const FormatException('Image exceeds 5 MB');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  /// Decodes and re-encodes the selected photo as a metadata-free PNG.
  /// Visible sensitive content in the pixels is not removed. The saved PNG
  /// can be larger than its JPEG source (up to 70 MB per image).
  Future<String> saveImage(XFile image) async {
    if (await image.length() > _maxImageBytes) {
      throw const FormatException('Image exceeds 5 MB');
    }
    return _persistImage(await _readBounded(image.openRead()));
  }

  static String _imageExtension(Uint8List bytes) {
    const pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];
    final isPng =
        bytes.length >= 45 &&
        List.generate(
          pngSignature.length,
          (i) => i,
        ).every((i) => bytes[i] == pngSignature[i]) &&
        bytes[8] == 0 &&
        bytes[9] == 0 &&
        bytes[10] == 0 &&
        bytes[11] == 13 && // IHDR length
        bytes[12] == 73 &&
        bytes[13] == 72 &&
        bytes[14] == 68 &&
        bytes[15] == 82 && // IHDR
        bytes[bytes.length - 8] == 73 &&
        bytes[bytes.length - 7] == 69 &&
        bytes[bytes.length - 6] == 78 &&
        bytes[bytes.length - 5] == 68; // IEND
    final isJpeg =
        bytes.length >= 5 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff &&
        bytes[bytes.length - 2] == 0xff &&
        bytes.last == 0xd9;
    if (!isPng && !isJpeg) {
      throw const FormatException('Only PNG/JPEG images are supported');
    }
    return isPng ? 'png' : 'jpg';
  }

  Future<String> _persistImage(Uint8List bytes) async {
    _imageExtension(bytes);
    Uint8List sanitized;
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          // Inspect the native codec header before allocating decoded pixels.
          if (descriptor.height < 1 ||
              descriptor.width < 1 ||
              descriptor.width > _maxDecodedPixels ~/ descriptor.height) {
            throw const FormatException('Image exceeds 16 megapixels');
          }
          final codec = await descriptor.instantiateCodec();
          try {
            final frame = await codec.getNextFrame();
            try {
              if (frame.image.height < 1 ||
                  frame.image.width < 1 ||
                  frame.image.width > _maxDecodedPixels ~/ frame.image.height) {
                throw const FormatException('Image exceeds 16 megapixels');
              }
              // Re-encode pixels, never forward source EXIF/GPS or PNG chunks.
              final png = await frame.image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              if (png == null) {
                throw const FormatException('Image cannot be encoded');
              }
              sanitized = png.buffer.asUint8List(
                png.offsetInBytes,
                png.lengthInBytes,
              );
            } finally {
              frame.image.dispose();
            }
          } finally {
            codec.dispose();
          }
        } finally {
          descriptor.dispose();
        }
      } on FormatException {
        rethrow;
      } on Exception {
        throw const FormatException('Image cannot be decoded');
      }
    } finally {
      buffer.dispose();
    }
    if (sanitized.length > _maxStoredImageBytes) {
      throw const FormatException('Image exceeds 70 MB after encoding');
    }
    final root = await _supportDirectory();
    final folder = Directory('${root.path}/$_imageFolder');
    if (await FileSystemEntity.type(folder.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw FileSystemException('Image directory is a link', folder.path);
    }
    await folder.create(recursive: true);
    if (await FileSystemEntity.type(folder.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw FileSystemException('Invalid image directory', folder.path);
    }
    final random = Random.secure();
    final name = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final target = File('${folder.path}/$name.png');
    await target.create(exclusive: true);
    try {
      await target.writeAsBytes(sanitized, flush: true);
    } catch (_) {
      await target.delete();
      rethrow;
    }
    return target.path;
  }

  Future<void> deleteImage(String path) async {
    final root = await _supportDirectory();
    final folder = Directory('${root.path}/$_imageFolder');
    final file = File(path).absolute;
    if (file.parent.path != folder.absolute.path ||
        await FileSystemEntity.type(folder.path, followLinks: false) !=
            FileSystemEntityType.directory) {
      throw ArgumentError.value(path, 'path', 'Not an app-owned image');
    }
    await file.delete();
  }

  static const _itemsKey = 'furniture_items';
  static const _referenceKey = 'last_reference';

  Future<ReferenceKind> loadReference() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_referenceKey);
    for (final reference in ReferenceKind.values) {
      if (reference.name == saved) return reference;
    }
    return ReferenceKind.a4;
  }

  Future<void> saveReference(ReferenceKind reference) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_referenceKey, reference.name)) {
      throw StateError('Could not save reference');
    }
  }

  Future<List<FurnitureItem>> loadItems() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_itemsKey);
    if (json == null) return [];
    return (jsonDecode(json) as List<dynamic>)
        .map((item) => FurnitureItem.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveItems(List<FurnitureItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(
      _itemsKey,
      jsonEncode(items.map((item) => item.toJson()).toList()),
    )) {
      throw StateError('Could not save furniture items');
    }
  }
}
