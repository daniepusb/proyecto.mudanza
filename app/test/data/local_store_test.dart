import 'dart:async';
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

  test('removes EXIF GPS data from selected and downloaded JPEGs', () async {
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

    final client = _FakeHttpClient(
      status: HttpStatus.ok,
      contentType: 'image/jpeg',
      chunks: [withGps],
    );
    final downloader = LocalStore(
      supportDirectory: () async => supportDirectory,
      lookup: (_) async => [InternetAddress('8.8.8.8')],
      httpClient: () => client,
    );
    final downloadedPath = await downloader.downloadImage(
      'https://images.example.com/photo.jpg',
    );
    final downloaded = await File(downloadedPath).readAsBytes();
    expect(downloadedPath, endsWith('.png'));
    expect(latin1.decode(downloaded).contains('Exif'), isFalse);
    expect(await _rgbaPixels(downloaded), await _rgbaPixels(withGps));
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

  test('rejects non-HTTPS, credentials, and IP-literal image URLs', () async {
    final store = LocalStore(supportDirectory: () async => supportDirectory);
    for (final url in [
      'http://example.com/photo.png',
      'file:///etc/passwd',
      'https://user:pass@example.com/photo.png',
      'https://93.184.216.34/photo.png',
      'https://127.0.0.1/photo.png',
      'https://[::1]/photo.png',
      'https://localhost/photo.png',
    ]) {
      await expectLater(
        store.downloadImage(url),
        throwsArgumentError,
        reason: url,
      );
    }
  });

  test('rejects DNS answers containing any private or LAN address', () async {
    for (final blocked in [
      '127.0.0.1',
      '10.2.3.4',
      '172.16.0.9',
      '192.168.1.1',
      '169.254.169.254',
      '100.64.1.1',
      '::1',
      'fc00::1',
      'fe80::1',
      '::ffff:127.0.0.1',
    ]) {
      final store = LocalStore(
        supportDirectory: () async => supportDirectory,
        lookup: (_) async => [
          InternetAddress('8.8.8.8'),
          InternetAddress(blocked),
        ],
      );
      await expectLater(
        store.downloadImage('https://images.example.com/photo.png'),
        throwsArgumentError,
        reason: blocked,
      );
    }
  });

  test('rejects special-purpose DNS answers before opening a client', () async {
    for (final blocked in [
      '2001:2::1', // IPv6 benchmarking (within IETF reservations)
      '2001:20::1', // ORCHIDv2
      '3fff::1', // IPv6 documentation
      '192.0.0.1', // IETF protocol assignments
      '192.0.0.9', // conservative: deny the whole assigned block
      '192.31.196.1', // AS112 anycast
      '192.52.193.1', // AMT anycast
      '192.175.48.1', // AS112 anycast
    ]) {
      final store = LocalStore(
        supportDirectory: () async => supportDirectory,
        lookup: (_) async => [
          InternetAddress('8.8.8.8'),
          InternetAddress(blocked),
        ],
        httpClient: () => throw StateError('Blocked DNS must not connect'),
      );
      await expectLater(
        store.downloadImage('https://images.example.com/photo.png'),
        throwsArgumentError,
        reason: blocked,
      );
    }
  });

  test('rejects AS112-v6 special-purpose DNS answers', () async {
    final store = LocalStore(
      supportDirectory: () async => supportDirectory,
      lookup: (_) async => [
        InternetAddress('8.8.8.8'),
        InternetAddress('2620:4f:8000::1'),
      ],
      httpClient: () => throw StateError('Blocked DNS must not connect'),
    );
    await expectLater(
      store.downloadImage('https://images.example.com/photo.png'),
      throwsArgumentError,
    );
  });

  test('downloads direct HTTPS PNG with the same pixels', () async {
    final client = _FakeHttpClient(
      status: HttpStatus.ok,
      contentType: 'image/png',
      chunks: [png.sublist(0, 20), png.sublist(20)],
    );
    final store = LocalStore(
      supportDirectory: () async => supportDirectory,
      lookup: (_) async => [InternetAddress('8.8.8.8')],
      httpClient: () => client,
    );

    final savedPath = await store.downloadImage(
      'https://images.example.com/photo?token=abc',
    );

    expect(client.requested?.host, 'images.example.com');
    expect(savedPath, endsWith('.png'));
    expect(
      await _rgbaPixels(await File(savedPath).readAsBytes()),
      await _rgbaPixels(png),
    );
  });

  test(
    'refuses redirects and HTTP errors even when body resembles an image',
    () async {
      for (final status in [301, 302, 307, 308, 404, 500]) {
        final client = _FakeHttpClient(
          status: status,
          contentType: 'image/png',
          chunks: [png],
        );
        final store = LocalStore(
          supportDirectory: () async => supportDirectory,
          lookup: (_) async => [InternetAddress('8.8.8.8')],
          httpClient: () => client,
        );
        await expectLater(
          store.downloadImage('https://images.example.com/photo.png'),
          throwsA(isA<HttpException>()),
          reason: '$status',
        );
        expect(
          await Directory('${supportDirectory.path}/furniture_images').exists(),
          isFalse,
        );
      }
    },
  );

  test(
    'refuses web pages and image MIME that disagrees with image bytes',
    () async {
      for (final contentType in ['text/html', 'image/jpeg']) {
        final client = _FakeHttpClient(
          status: HttpStatus.ok,
          contentType: contentType,
          chunks: [png],
        );
        final store = LocalStore(
          supportDirectory: () async => supportDirectory,
          lookup: (_) async => [InternetAddress('8.8.8.8')],
          httpClient: () => client,
        );

        await expectLater(
          store.downloadImage('https://images.example.com/photo.png'),
          throwsFormatException,
          reason: contentType,
        );
        expect(
          await Directory('${supportDirectory.path}/furniture_images').exists(),
          isFalse,
        );
      }
    },
  );

  test(
    'refuses oversized advertised downloads before reading the body',
    () async {
      final client = _FakeHttpClient(
        status: HttpStatus.ok,
        contentType: 'image/png',
        declaredLength: 5 * 1024 * 1024 + 1,
        chunks: [png],
      );
      final store = LocalStore(
        supportDirectory: () async => supportDirectory,
        lookup: (_) async => [InternetAddress('8.8.8.8')],
        httpClient: () => client,
      );

      await expectLater(
        store.downloadImage('https://images.example.com/photo.png'),
        throwsFormatException,
      );
      expect(
        await Directory('${supportDirectory.path}/furniture_images').exists(),
        isFalse,
      );
    },
  );

  test('bounds a streamed download without Content-Length', () async {
    final oversized = [
      ...png.sublist(0, png.length - 12),
      ...List<int>.filled(5 * 1024 * 1024, 0),
      ...png.sublist(png.length - 12),
    ];
    final client = _FakeHttpClient(
      status: HttpStatus.ok,
      contentType: 'image/png',
      chunks: [oversized.sublist(0, 40), oversized.sublist(40)],
    );
    final store = LocalStore(
      supportDirectory: () async => supportDirectory,
      lookup: (_) async => [InternetAddress('8.8.8.8')],
      httpClient: () => client,
    );

    await expectLater(
      store.downloadImage('https://images.example.com/photo.png'),
      throwsFormatException,
    );
    expect(
      await Directory('${supportDirectory.path}/furniture_images').exists(),
      isFalse,
    );
  });

  test(
    'pins the public DNS answer at socket connection and disables proxies',
    () async {
      final client = _FakeHttpClient(
        status: HttpStatus.ok,
        contentType: 'image/png',
        chunks: [png],
      );
      final store = LocalStore(
        supportDirectory: () async => supportDirectory,
        lookup: (_) async => [InternetAddress('8.8.8.8')],
        httpClient: () => client,
      );
      final uri = Uri.parse('https://images.example.com/photo.png');
      await store.downloadImage(uri.toString());

      expect(client.findProxy!(uri), 'DIRECT');
      expect(client.autoUncompress, isFalse);
      expect(client.lastRequest!.followRedirects, isFalse);
      expect(client.lastRequest!.maxRedirects, 0);
      expect(client.connectionFactory, isNotNull);
      final factory = client.connectionFactory!;
      await expectLater(factory(uri, 'proxy.local', 8080), throwsStateError);
      await expectLater(
        factory(Uri.parse('https://other.example.com/photo.png'), null, null),
        throwsStateError,
      );
      InternetAddress? connectedAddress;
      await IOOverrides.runZoned<Future<void>>(
        () async {
          await expectLater(factory(uri, null, null), throwsStateError);
        },
        socketStartConnect:
            (host, port, {sourceAddress, sourcePort = 0}) async {
              connectedAddress = host as InternetAddress;
              expect(port, 443);
              throw StateError('Test intercepted the socket before connecting');
            },
      );
      expect(connectedAddress?.address, '8.8.8.8');
    },
  );

  testWidgets('times out a stalled HTTPS request', (tester) async {
    final client = _FakeHttpClient(
      status: HttpStatus.ok,
      contentType: 'image/png',
      chunks: [png],
      hangOnGet: true,
    );
    final store = LocalStore(
      supportDirectory: () async => supportDirectory,
      lookup: (_) async => [InternetAddress('8.8.8.8')],
      httpClient: () => client,
    );
    Object? failure;
    store
        .downloadImage('https://images.example.com/photo.png')
        .then<void>(
          (_) {},
          onError: (Object error) {
            failure = error;
          },
        );

    await tester.pump();
    await tester.pump(const Duration(seconds: 11));
    expect(failure, isA<TimeoutException>());
  });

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

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient({
    required this.status,
    required this.contentType,
    required this.chunks,
    this.declaredLength = -1,
    this.hangOnGet = false,
  });

  final int status;
  final String contentType;
  final List<List<int>> chunks;
  final int declaredLength;
  final bool hangOnGet;
  Uri? requested;
  _FakeRequest? lastRequest;

  @override
  String Function(Uri)? findProxy;
  @override
  bool autoUncompress = true;
  @override
  Duration? connectionTimeout;
  @override
  Future<ConnectionTask<Socket>> Function(Uri, String?, int?)?
  connectionFactory;
  @override
  void close({bool force = false}) {}

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    requested = url;
    if (hangOnGet) return Completer<HttpClientRequest>().future;
    lastRequest = _FakeRequest(
      _FakeResponse(status, contentType, chunks, contentLength: declaredLength),
    );
    return lastRequest!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest implements HttpClientRequest {
  _FakeRequest(this.response);
  final HttpClientResponse response;

  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;

  @override
  Future<HttpClientResponse> close() async => response;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeResponse implements HttpClientResponse {
  _FakeResponse(
    this.statusCode,
    String contentType,
    this.chunks, {
    this.contentLength = -1,
  }) : headers = _FakeHeaders(contentType);

  @override
  final int statusCode;
  @override
  final int contentLength;
  @override
  final HttpHeaders headers;
  final List<List<int>> chunks;

  @override
  Stream<List<int>> timeout(
    Duration timeLimit, {
    void Function(EventSink<List<int>>)? onTimeout,
  }) =>
      Stream<List<int>>.fromIterable(chunks)
          .timeout(timeLimit, onTimeout: onTimeout);

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.fromIterable(chunks).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHeaders implements HttpHeaders {
  _FakeHeaders(this.mime);
  final String mime;

  @override
  String? value(String name) =>
      name.toLowerCase() == HttpHeaders.contentTypeHeader ? mime : null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
