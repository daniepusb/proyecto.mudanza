import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mudanza/data/local_store.dart';
import 'package:mudanza/domain/inventory.dart';
import 'package:mudanza/domain/measurement.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  late Directory supportDirectory;
  setUp(() async {
    final testRoot = Directory(
      Platform.environment['MUDANZA_TEST_TMP'] ?? Directory.systemTemp.path,
    );
    supportDirectory = await testRoot.createTemp('mudanza-store-');
  });
  tearDown(() async {
    if (await supportDirectory.exists()) {
      await supportDirectory.delete(recursive: true);
    }
  });

  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGO4o2P+HwAFZgI/JZr13gAAAABJRU5ErkJggg==',
  );

  final jpeg = base64Decode(
    '/9j/4AAQSkZJRgABAgAAAQABAAD//gAQTGF2YzU5LjIxLjEwMAD/2wBDAAgEBAQEBAUFBQUFBQYGBgYGBgYGBgYGBgYHBwcICAgHBwcGBgcHCAgICAkJCQgICAgJCQoKCgwMCwsODg4RERT/xABMAAEBAAAAAAAAAAAAAAAAAAAABgEBAQAAAAAAAAAAAAAAAAAABgcQAQAAAAAAAAAAAAAAAAAAAAARAQAAAAAAAAAAAAAAAAAAAAD/wAARCAACAAIDASIAAhEAAxEA/9oADAMBAAIRAxEAPwCLAFF/f//Z',
  );

  test(
    'stores a PNG in private support storage with the same pixels',
    () async {
      final source = File('${supportDirectory.path}/source.jpg');
      await source.writeAsBytes(png);
      final store = LocalStore(supportDirectory: () async => supportDirectory);

      final savedPath = await store.saveImage(XFile(source.path));

      expect(
        savedPath,
        startsWith('${supportDirectory.path}/furniture_images/'),
      );
      expect(savedPath, endsWith('.png'));
      expect(
        await _rgbaPixels(await File(savedPath).readAsBytes()),
        await _rgbaPixels(png),
      );
      expect(await source.readAsBytes(), png);
    },
  );

  test(
    'decodes JPEG regardless of source extension and stores PNG pixels',
    () async {
      final source = File('${supportDirectory.path}/photo.png');
      await source.writeAsBytes(jpeg);
      final store = LocalStore(supportDirectory: () async => supportDirectory);

      final savedPath = await store.saveImage(XFile(source.path));

      expect(savedPath, endsWith('.png'));
      expect(
        await _rgbaPixels(await File(savedPath).readAsBytes()),
        await _rgbaPixels(jpeg),
      );
      expect(await source.readAsBytes(), jpeg);
    },
  );

  test('removes EXIF GPS data from selected JPEGs', () async {
    // APP1 Exif/TIFF with a GPSLatitude IFD (37°46′22″).
    final gpsExif = base64Decode(
      '/+EATEV4aWYAAElJKgAIAAAAAQAliAQAAQAAABoAAAAAAAAAAQACAAUAAwAAACwAAAAAAAAAJQAAAAEAAAAuAAAAAQAAABYAAAABAAAA',
    );
    final withGps = Uint8List.fromList([
      ...jpeg.sublist(0, 2),
      ...gpsExif,
      ...jpeg.sublist(2),
    ]);
    final source = File('${supportDirectory.path}/with-gps.jpg');
    await source.writeAsBytes(withGps);
    final store = LocalStore(supportDirectory: () async => supportDirectory);

    final savedPath = await store.saveImage(XFile(source.path));
    final stored = await File(savedPath).readAsBytes();

    expect(savedPath, endsWith('.png'));
    expect(stored.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
    expect(latin1.decode(stored).contains('Exif'), isFalse);
    expect(await _rgbaPixels(stored), await _rgbaPixels(withGps));
    expect(await source.readAsBytes(), withGps);
  });

  test('rejects marker-only JPEGs before creating a stored image', () async {
    final source = File('${supportDirectory.path}/fake.jpg');
    await source.writeAsBytes([0xff, 0xd8, 0xff, 0xe0, 0, 0xff, 0xd9]);
    final store = LocalStore(supportDirectory: () async => supportDirectory);

    await expectLater(
      store.saveImage(XFile(source.path)),
      throwsFormatException,
    );
    expect(
      await Directory('${supportDirectory.path}/furniture_images').exists(),
      isFalse,
    );
  });

  test(
    'rejects a truncated PNG header despite a correct magic prefix',
    () async {
      final source = File('${supportDirectory.path}/truncated.png');
      await source.writeAsBytes(png.sublist(0, 24));
      final store = LocalStore(supportDirectory: () async => supportDirectory);

      await expectLater(
        store.saveImage(XFile(source.path)),
        throwsFormatException,
      );
      expect(
        await Directory('${supportDirectory.path}/furniture_images').exists(),
        isFalse,
      );
    },
  );

  test(
    'rejects compressed PNGs above sixteen megapixels before decoding',
    () async {
      final bomb = Uint8List.fromList(png);
      final header = ByteData.sublistView(bomb);
      header.setUint32(16, 4097); // width, height: just above 16 MP
      header.setUint32(20, 4097);
      var crc = 0xffffffff;
      for (var index = 12; index < 29; index++) {
        crc ^= bomb[index];
        for (var bit = 0; bit < 8; bit++) {
          crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
        }
      }
      header.setUint32(29, crc ^ 0xffffffff);
      final source = File('${supportDirectory.path}/bomb.png');
      await source.writeAsBytes(bomb);
      final store = LocalStore(supportDirectory: () async => supportDirectory);

      await expectLater(
        store.saveImage(XFile(source.path)),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('16 megapixels'),
          ),
        ),
      );
      expect(await source.length(), lessThan(5_000_000));
      expect(
        await Directory('${supportDirectory.path}/furniture_images').exists(),
        isFalse,
      );
    },
  );

  test('refuses images larger than five MiB before persisting them', () async {
    final source = File('${supportDirectory.path}/large.png');
    final bytes = [
      ...png.sublist(0, png.length - 12),
      ...List<int>.filled(5 * 1024 * 1024, 0),
      ...png.sublist(png.length - 12),
    ];
    await source.writeAsBytes(bytes);
    final store = LocalStore(supportDirectory: () async => supportDirectory);

    await expectLater(
      store.saveImage(XFile(source.path)),
      throwsFormatException,
    );
    expect(
      await Directory('${supportDirectory.path}/furniture_images').exists(),
      isFalse,
    );
    expect(await source.length(), bytes.length);
  });

  test('enforces a five-million-byte photo limit', () async {
    final source = File('${supportDirectory.path}/almost-five-mib.png');
    final bytes = [
      ...png.sublist(0, png.length - 12),
      ...List<int>.filled(5_000_001 - png.length, 0),
      ...png.sublist(png.length - 12),
    ];
    await source.writeAsBytes(bytes);
    final store = LocalStore(supportDirectory: () async => supportDirectory);

    await expectLater(
      store.saveImage(XFile(source.path)),
      throwsFormatException,
    );
    expect(
      await Directory('${supportDirectory.path}/furniture_images').exists(),
      isFalse,
    );
  });

  test('deletes only its stored copy and leaves the picked original', () async {
    final source = File('${supportDirectory.path}/original.png');
    await source.writeAsBytes(png);
    final store = LocalStore(supportDirectory: () async => supportDirectory);
    final savedPath = await store.saveImage(XFile(source.path));

    await store.deleteImage(savedPath);

    expect(await File(savedPath).exists(), isFalse);
    expect(await source.readAsBytes(), png);
  });

  test(
    'refuses outside and traversing paths even when the file exists',
    () async {
      final outside = File('${supportDirectory.path}/original.png');
      await outside.writeAsBytes(png);
      await Directory('${supportDirectory.path}/furniture_images').create();
      final store = LocalStore(supportDirectory: () async => supportDirectory);
      for (final path in [
        outside.path,
        '${supportDirectory.path}/furniture_images/../original.png',
      ]) {
        await expectLater(
          store.deleteImage(path),
          throwsArgumentError,
          reason: path,
        );
        expect(await outside.readAsBytes(), png);
      }
    },
  );

  test('refuses deletion through a symlinked image directory', () async {
    final outside = File('${supportDirectory.path}/outside.png');
    await outside.writeAsBytes(png);
    await Link('${supportDirectory.path}/furniture_images')
        .create(supportDirectory.path);
    final store = LocalStore(supportDirectory: () async => supportDirectory);

    await expectLater(
      store.deleteImage(
        '${supportDirectory.path}/furniture_images/outside.png',
      ),
      throwsArgumentError,
    );
    expect(await outside.readAsBytes(), png);
  });

  test(
    'refuses to write an image through a symlinked storage directory',
    () async {
      final outside = await Directory('${supportDirectory.path}/outside')
          .create();
      final link = Link('${supportDirectory.path}/furniture_images');
      await link.create(outside.path);
      final source = File('${supportDirectory.path}/photo.png');
      await source.writeAsBytes(png);
      final store = LocalStore(supportDirectory: () async => supportDirectory);

      await expectLater(
        store.saveImage(XFile(source.path)),
        throwsA(isA<FileSystemException>()),
      );
      expect(await outside.list().toList(), isEmpty);
    },
  );

  test(
    'legacy URL-origin local copy opens without any download path',
    () async {
      final directory = await Directory(
        '${supportDirectory.path}/furniture_images',
      ).create();
      final historical = File('${directory.path}/historical.png');
      await historical.writeAsBytes(png);
      SharedPreferences.setMockInitialValues({
        'furniture_items': jsonEncode([
          {
            'id': 'old',
            'name': 'Armario',
            'widthCm': 100.0,
            'heightCm': 180.0,
            'depthCm': 60.0,
            'imagePath': historical.path,
            'isEstimated': false,
          },
        ]),
      });
      final store = LocalStore(supportDirectory: () async => supportDirectory);
      final loaded = await store.loadItems();
      expect(loaded.single.imagePath, historical.path);
      expect(await File(loaded.single.imagePath!).readAsBytes(), png);
      await store.saveItems(loaded);
      expect((await store.loadItems()).single.imagePath, historical.path);
    },
  );

  test('remembers the last chosen reference across store instances', () async {
    final store = LocalStore();
    expect(await store.loadReference(), ReferenceKind.a4);
    for (final reference in ReferenceKind.values) {
      await store.saveReference(reference);
      expect(await LocalStore().loadReference(), reference);
    }
  });

  test(
    'saves and restores all furniture fields, including missing dimensions',
    () async {
      final store = LocalStore();
      final items = [
        FurnitureItem(
          id: 'sofa-1',
          name: 'Sofá',
          widthCm: 200,
          heightCm: 80,
          depthCm: 90,
          imagePath: '/private/sofa.jpg',
          isEstimated: true,
          referenceId: 'a4',
        ),
        FurnitureItem(id: 'mesa-1', name: 'Mesa', widthCm: 120),
      ];

      await store.saveItems(items);
      final restored = await LocalStore().loadItems();

      expect(
        restored.map((item) => item.toJson()).toList(),
        items.map((item) => item.toJson()).toList(),
      );
    },
  );
}

Future<Uint8List> _rgbaPixels(Uint8List encoded) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(encoded);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final codec = await descriptor.instantiateCodec();
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = (await frame.image.toByteData())!;
          return Uint8List.fromList(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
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
  } finally {
    buffer.dispose();
  }
}
