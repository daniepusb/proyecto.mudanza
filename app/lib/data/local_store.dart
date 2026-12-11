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
  LocalStore({
    Future<Directory> Function()? supportDirectory,
    Future<List<InternetAddress>> Function(String)? lookup,
    HttpClient Function()? httpClient,
  }) : _supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
       _lookup = lookup ?? InternetAddress.lookup,
       _httpClient = httpClient ?? HttpClient.new;

  final Future<Directory> Function() _supportDirectory;
  final Future<List<InternetAddress>> Function(String) _lookup;
  final HttpClient Function() _httpClient;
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

  /// Only explicitly requested public HTTPS images are downloaded. Both
  /// selected and downloaded images are stored as metadata-free PNG pixels.
  /// Visible sensitive details remain visible.
  Future<String> downloadImage(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        !uri.host.contains('.') ||
        uri.userInfo.isNotEmpty ||
        uri.authority.contains('@') ||
        uri.hasFragment ||
        InternetAddress.tryParse(uri.host) != null ||
        !RegExp(r'^[a-zA-Z0-9.-]+$').hasMatch(uri.host)) {
      throw ArgumentError.value(
        url,
        'url',
        'A public HTTPS image URL is required',
      );
    }
    final addresses = await _lookup(uri.host)
        .timeout(const Duration(seconds: 5));
    if (addresses.isEmpty || !addresses.every(_isPublicAddress)) {
      throw ArgumentError.value(url, 'url', 'Destination is not public');
    }
    final client = _httpClient();
    client.findProxy = (_) => 'DIRECT';
    client.autoUncompress = false;
    client.connectionTimeout = const Duration(seconds: 10);
    // Pin the validated numeric address on the actual TCP connection. TLS
    // still uses the original hostname for SNI and certificate verification.
    client.connectionFactory = (target, proxyHost, proxyPort) async {
      if (proxyHost != null ||
          target.host != uri.host ||
          target.scheme != 'https') {
        throw StateError('Unexpected connection destination');
      }
      final task = await Socket.startConnect(addresses.first, target.port);
      final secureSocket = task.socket.then((raw) async {
        try {
          return await SecureSocket.secure(raw, host: uri.host);
        } catch (_) {
          raw.destroy();
          rethrow;
        }
      });
      return ConnectionTask.fromSocket<Socket>(secureSocket, task.cancel);
    };
    try {
      final bytes = await _fetchImage(
        client,
        uri,
      ).timeout(const Duration(seconds: 20));
      return await _persistImage(bytes);
    } finally {
      client.close(force: true);
    }
  }

  static Future<Uint8List> _fetchImage(HttpClient client, Uri uri) async {
    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 10));
    request.followRedirects = false;
    request.maxRedirects = 0;
    final response = await request.close().timeout(const Duration(seconds: 10));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Image request failed: HTTP ${response.statusCode}',
        uri: uri,
      );
    }
    final mime = response.headers
        .value(HttpHeaders.contentTypeHeader)
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    final expected = switch (mime) {
      'image/png' => 'png',
      'image/jpeg' => 'jpg',
      _ => throw const FormatException('Expected a direct PNG/JPEG response'),
    };
    if (response.contentLength > _maxImageBytes) {
      throw const FormatException('Image exceeds 5 MB');
    }
    final bytes = await _readBounded(
      response.timeout(const Duration(seconds: 10)),
    );
    if (_imageExtension(bytes) != expected) {
      throw const FormatException(
        'Image type differs from response content type',
      );
    }
    return bytes;
  }

  static bool _isPublicAddress(InternetAddress address) {
    final b = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) {
      final a = b[0], second = b[1], third = b[2];
      return a != 0 &&
          a != 10 &&
          a != 127 &&
          a < 224 &&
          !(a == 100 && second >= 64 && second <= 127) &&
          !(a == 169 && second == 254) &&
          !(a == 172 && second >= 16 && second <= 31) &&
          !(a == 192 && second == 168) &&
          !(a == 192 && second == 0 && (third == 0 || third == 2)) &&
          !(a == 192 && second == 31 && third == 196) &&
          !(a == 192 && second == 52 && third == 193) &&
          !(a == 192 && second == 175 && third == 48) &&
          !(a == 192 && second == 88 && third == 99) &&
          !(a == 198 &&
              (second == 18 || second == 19 || second == 51 && third == 100)) &&
          !(a == 203 && second == 0 && third == 113);
    }
    // Fail closed on IETF allocations, documentation, and transition ranges.
    return address.type == InternetAddressType.IPv6 &&
        b[0] >= 0x20 &&
        b[0] <= 0x3f &&
        !(b[0] == 0x20 && b[1] == 0x02) && // 6to4
        !(b[0] == 0x20 && b[1] == 0x01 && b[2] < 0x02) &&
        !(b[0] == 0x20 && b[1] == 0x01 && b[2] == 0x0d && b[3] == 0xb8) &&
        !(b[0] == 0x26 &&
            b[1] == 0x20 &&
            b[2] == 0x00 &&
            b[3] == 0x4f &&
            b[4] == 0x80 &&
            b[5] == 0x00) && // AS112-v6 direct delegation
        !(b[0] == 0x3f && b[1] == 0xff && b[2] < 0x10);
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
