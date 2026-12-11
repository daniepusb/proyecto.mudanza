import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mudanza/data/local_store.dart';
import 'package:mudanza/domain/inventory.dart';
import 'package:mudanza/domain/measurement.dart';
import 'package:mudanza/main.dart';

class FakeLocalStore extends LocalStore {
  List<FurnitureItem> items = [];
  ReferenceKind reference = ReferenceKind.a4;
  String? downloadedUrl;
  String? fixturePath;
  final deletedPaths = <String>[];

  @override
  Future<List<FurnitureItem>> loadItems() async => List.of(items);

  @override
  Future<void> saveItems(List<FurnitureItem> value) async {
    items = List.of(value);
  }

  @override
  Future<ReferenceKind> loadReference() async => reference;

  @override
  Future<void> saveReference(ReferenceKind value) async {
    reference = value;
  }

  @override
  Future<String> saveImage(XFile file) async =>
      fixturePath ?? '/fake/photo.jpg';

  @override
  Future<String> downloadImage(String url) async {
    downloadedUrl = url;
    return '/fake/download.jpg';
  }

  @override
  Future<void> deleteImage(String path) async {
    deletedPaths.add(path);
  }
}

class SlowSaveStore extends FakeLocalStore {
  final releaseSave = Completer<void>();

  @override
  Future<void> saveItems(List<FurnitureItem> items) async {
    await releaseSave.future;
    await super.saveItems(items);
  }
}

class GateFirstSaveStore extends FakeLocalStore {
  final releaseFirstSave = Completer<void>();
  int saveCalls = 0;

  @override
  Future<void> saveItems(List<FurnitureItem> items) async {
    saveCalls++;
    if (saveCalls == 1) await releaseFirstSave.future;
    await super.saveItems(items);
  }
}

class SlowDownloadStore extends FakeLocalStore {
  final releaseDownload = Completer<String>();

  @override
  Future<String> downloadImage(String url) => releaseDownload.future;
}

void main() {
  late Directory fixtureDirectory;
  late String fixturePhotoPath;
  late String replacementPhotoPath;
  setUpAll(() async {
    final scratch = Directory(
      '${Platform.environment['HOME']}/.hermes/cache/scratch',
    );
    fixtureDirectory =
        await (await scratch.exists()
                ? scratch
                : Directory(
                    Platform.environment['TMPDIR'] ?? Directory.systemTemp.path,
                  ))
            .createTemp('mudanza-widget-');
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      const ui.Rect.fromLTWH(0, 0, 100, 100),
      ui.Paint()..color = const ui.Color(0xff336699),
    );
    final image = await recorder.endRecording().toImage(100, 100);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    fixturePhotoPath = '${fixtureDirectory.path}/photo.png';
    replacementPhotoPath = '${fixtureDirectory.path}/replacement.png';
    await File(fixturePhotoPath).writeAsBytes(png!.buffer.asUint8List());
    await File(fixturePhotoPath).copy(replacementPhotoPath);
    // Decode outside testWidgets' fake async zone, as real FileImage does.
    for (final path in [fixturePhotoPath, replacementPhotoPath]) {
      final decoded = Completer<void>();
      final stream = FileImage(File(path)).resolve(ImageConfiguration.empty);
      late ImageStreamListener listener;
      listener = ImageStreamListener(
        (_, _) => decoded.complete(),
        onError: (error, _) => decoded.completeError(error),
      );
      stream.addListener(listener);
      await decoded.future;
      stream.removeListener(listener);
    }
  });
  tearDownAll(() async => fixtureDirectory.delete(recursive: true));

  testWidgets('inventory offers a manual add entry point', (tester) async {
    await tester.pumpWidget(MainApp(store: FakeLocalStore()));
    await tester.pumpAndSettle();

    expect(find.text('Añadir mueble'), findsOneWidget);
  });

  testWidgets('manual dimensions are blank and usable without a photo', (
    tester,
  ) async {
    await tester.pumpWidget(MainApp(store: FakeLocalStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('name')), findsOneWidget);
    expect(find.byKey(const Key('width')), findsOneWidget);
    expect(find.byKey(const Key('height')), findsOneWidget);
    expect(find.byKey(const Key('depth')), findsOneWidget);
    for (final name in ['width', 'height', 'depth']) {
      expect(
        tester.widget<TextField>(find.byKey(Key(name))).controller!.text,
        isEmpty,
      );
    }
  });

  testWidgets('saving manual dimensions persists item and shows known total', (
    tester,
  ) async {
    final store = FakeLocalStore();
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Sofá');
    await tester.enterText(find.byKey(const Key('width')), '100');
    await tester.enterText(find.byKey(const Key('height')), '200');
    await tester.enterText(find.byKey(const Key('depth')), '50');
    await tester.ensureVisible(find.text('Guardar mueble'));
    await tester.tap(find.text('Guardar mueble'));
    await tester.pumpAndSettle();

    expect(store.items, hasLength(1));
    expect(store.items.single.volumeM3, 1);
    expect(store.items.single.isEstimated, isFalse);
    expect(find.text('Sofá'), findsOneWidget);
    expect(find.text('Total conocido: 1.00 m³'), findsOneWidget);
  });

  testWidgets(
    'incomplete inventory warns total is partial and gives no truck',
    (tester) async {
      final store = FakeLocalStore()
        ..items = [
          FurnitureItem(
            id: 'a',
            name: 'Sofá',
            widthCm: 100,
            heightCm: 200,
            depthCm: 50,
          ),
          FurnitureItem(id: 'b', name: 'Mesa'),
        ];
      await tester.pumpWidget(MainApp(store: store));
      await tester.pumpAndSettle();

      expect(find.text('Total conocido: 1.00 m³'), findsOneWidget);
      expect(
        find.textContaining('Total parcial: 1 mueble sin medidas'),
        findsOneWidget,
      );
      expect(find.textContaining('Camión recomendado'), findsNothing);
      expect(find.textContaining('10 m³'), findsOneWidget);
      expect(find.textContaining('10 m³: no concluyente'), findsOneWidget);
      expect(find.textContaining('12 m³'), findsOneWidget);
      expect(find.textContaining('20 m³'), findsOneWidget);
    },
  );

  testWidgets('removing an item updates persisted inventory and total', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'a',
          name: 'Sofá',
          widthCm: 100,
          heightCm: 200,
          depthCm: 50,
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();

    expect(store.items, isEmpty);
    expect(find.text('Sofá'), findsNothing);
    expect(find.text('Total conocido: 0.00 m³'), findsOneWidget);
  });

  testWidgets('a pending deletion cannot race a second deletion', (
    tester,
  ) async {
    final store = GateFirstSaveStore()
      ..items = [
        FurnitureItem(id: 'a', name: 'Sofá'),
        FurnitureItem(id: 'b', name: 'Mesa'),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pump();

    expect(store.saveCalls, 1);
    expect(
      tester.widget<IconButton>(find.byKey(const Key('delete-b'))).onPressed,
      isNull,
    );
    store.releaseFirstSave.complete();
    await tester.pumpAndSettle();
    expect(store.items.map((item) => item.id), ['b']);
    await tester.tap(find.byKey(const Key('delete-b')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(store.saveCalls, 2);
    expect(store.items, isEmpty);
    expect(find.text('Sofá'), findsNothing);
    expect(find.text('Mesa'), findsNothing);
  });

  testWidgets('editing an item retains identity and updates its measurements', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'a',
          name: 'Sofá',
          widthCm: 100,
          heightCm: 200,
          depthCm: 50,
          isEstimated: true,
          referenceId: 'cd',
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sofá'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('width'))).controller!.text,
      '100.0',
    );
    await tester.enterText(find.byKey(const Key('width')), '150');
    await tester.ensureVisible(find.text('Guardar mueble'));
    await tester.tap(find.text('Guardar mueble'));
    await tester.pumpAndSettle();

    expect(store.items, hasLength(1));
    expect(store.items.single.id, 'a');
    expect(store.items.single.widthCm, 150);
    expect(store.items.single.isEstimated, isTrue);
    expect(store.items.single.referenceId, isNull);
    expect(find.text('Total conocido: 1.50 m³'), findsOneWidget);
  });

  testWidgets(
    'a legacy estimate without a photo cannot keep a photo reference',
    (tester) async {
      final store = FakeLocalStore()
        ..items = [
          FurnitureItem(
            id: 'legacy',
            name: 'Sofá',
            widthCm: 100,
            isEstimated: true,
            referenceId: 'cd',
          ),
        ];
      await tester.pumpWidget(MainApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sofá'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sin foto'), findsOneWidget);
      await tester.tap(find.text('Guardar mueble'));
      await tester.pumpAndSettle();
      expect(store.items.single.widthCm, 100);
      expect(store.items.single.isEstimated, isTrue);
      expect(store.items.single.referenceId, isNull);
    },
  );

  testWidgets('numeric estimates count in known volume and are labeled', (
    tester,
  ) async {
    final store = FakeLocalStore();
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Armario');
    await tester.enterText(find.byKey(const Key('width')), '100');
    await tester.enterText(find.byKey(const Key('height')), '100');
    await tester.enterText(find.byKey(const Key('depth')), '100');
    await tester.ensureVisible(find.byKey(const Key('estimated')));
    await tester.tap(find.byKey(const Key('estimated')));
    await tester.ensureVisible(find.text('Guardar mueble'));
    await tester.tap(find.text('Guardar mueble'));
    await tester.pumpAndSettle();

    expect(store.items.single.isEstimated, isTrue);
    expect(find.text('Total conocido: 1.00 m³'), findsOneWidget);
    expect(find.textContaining('1 estimado'), findsOneWidget);
  });

  testWidgets('reference choice is persisted for the next measurement', (
    tester,
  ) async {
    final store = FakeLocalStore();
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('reference')));
    await tester.tap(find.byKey(const Key('reference')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CD (diámetro)').last);
    await tester.pumpAndSettle();
    expect(store.reference, ReferenceKind.cd);
    expect(
      find.text(
        'Tapa los datos personales antes de fotografiar una referencia.',
      ),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    expect(find.text('CD (diámetro)'), findsOneWidget);
  });

  testWidgets(
    'gallery photo is copied to local inventory without native plugins',
    (tester) async {
      final store = FakeLocalStore();
      ImageSource? source;
      await tester.pumpWidget(
        MainApp(
          store: store,
          pickImage: (choice) async {
            source = choice;
            return XFile.fromData(
              Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
              name: 'photo.jpg',
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Añadir mueble'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('name')), 'Mesa');
      await tester.scrollUntilVisible(
        find.text('Galería'),
        120,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Galería'));
      await tester.pumpAndSettle();
      expect(source, ImageSource.gallery);
      await tester.scrollUntilVisible(
        find.byKey(const Key('photo-preview')),
        120,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.byKey(const Key('photo-preview')), findsOneWidget);
      await tester.tap(find.text('Guardar mueble'));
      await tester.pumpAndSettle();
      expect(store.items.single.imagePath, '/fake/photo.jpg');
    },
  );

  testWidgets('URL import rejects HTTP and downloads HTTPS locally', (
    tester,
  ) async {
    final store = FakeLocalStore();
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Lámpara');
    await tester.scrollUntilVisible(
      find.byKey(const Key('image-url')),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(
      find.byKey(const Key('image-url')),
      'http://example.com/photo.png',
    );
    await tester.tap(find.text('Importar URL'));
    await tester.pumpAndSettle();
    expect(store.downloadedUrl, isNull);
    expect(find.textContaining('HTTPS'), findsWidgets);

    await tester.enterText(
      find.byKey(const Key('image-url')),
      'https://example.com/photo.png',
    );
    await tester.tap(find.text('Importar URL'));
    await tester.pumpAndSettle();
    expect(store.downloadedUrl, 'https://example.com/photo.png');
    await tester.scrollUntilVisible(
      find.text('Guardar mueble'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Guardar mueble'));
    await tester.pumpAndSettle();
    expect(store.items.single.imagePath, '/fake/download.jpg');
  });

  testWidgets('a missing local photo cannot produce a measured value', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'missing',
          name: 'Mesa',
          imagePath: '/fake/missing.jpg',
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    final photo = find.byKey(const Key('measurement-photo'));
    await tester.scrollUntilVisible(
      photo,
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(photo);
    await tester.pumpAndSettle();
    for (final offset in [
      const Offset(20, 40),
      const Offset(120, 40),
      const Offset(20, 100),
      const Offset(220, 100),
    ]) {
      await tester.tapAt(tester.getTopLeft(photo) + offset);
      await tester.pump();
    }
    await tester.scrollUntilVisible(
      find.byKey(const Key('width')),
      -120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(
      tester.widget<TextField>(find.byKey(const Key('width'))).controller!.text,
      isEmpty,
    );
    expect(store.items.single.widthCm, isNull);
    await tester.enterText(find.byKey(const Key('width')), '50');
    await tester.tap(find.text('Guardar mueble'));
    await tester.pumpAndSettle();
    expect(store.items.single.widthCm, 50);
    expect(store.items.single.isEstimated, isFalse);
    expect(store.items.single.referenceId, isNull);
  });

  testWidgets('letterbox taps are not counted as points on the photo', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(id: 'a', name: 'Mesa', imagePath: fixturePhotoPath),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    final photo = find.byKey(const Key('measurement-photo'));
    final scroller = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(photo, 120, scrollable: scroller);
    await tester.ensureVisible(photo);
    await tester.pumpAndSettle();
    expect((tester.getSize(photo).width - 280) / 2, greaterThan(120));
    for (final offset in [
      const Offset(10, 40),
      const Offset(60, 40),
      const Offset(10, 100),
      const Offset(110, 100),
    ]) {
      await tester.tapAt(tester.getTopLeft(photo) + offset);
      await tester.pump();
    }
    await tester.scrollUntilVisible(
      find.byKey(const Key('width')),
      -120,
      scrollable: scroller,
    );
    expect(
      tester.widget<TextField>(find.byKey(const Key('width'))).controller!.text,
      isEmpty,
    );
  });

  testWidgets('four taps estimate the selected dimension from a photo', (
    tester,
  ) async {
    final store = FakeLocalStore()..fixturePath = fixturePhotoPath;
    await tester.pumpWidget(
      MainApp(
        store: store,
        pickImage: (_) async => XFile.fromData(
          Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
          name: 'photo.jpg',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Estantería');
    await tester.scrollUntilVisible(
      find.text('Galería'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Galería'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('measurement-photo')),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.textContaining('mismo plano'), findsOneWidget);
    expect(find.textContaining('no corrige perspectiva'), findsOneWidget);
    final photo = find.byKey(const Key('measurement-photo'));
    await tester.ensureVisible(photo);
    await tester.pumpAndSettle();
    final left = (tester.getSize(photo).width - 280) / 2;
    for (final offset in [
      Offset(left + 20, 40),
      Offset(left + 120, 40),
      Offset(left + 20, 100),
      Offset(left + 220, 100),
    ]) {
      await tester.tapAt(tester.getTopLeft(photo) + offset);
      await tester.pump();
    }
    await tester.scrollUntilVisible(
      find.byKey(const Key('width')),
      -120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(
      tester.widget<TextField>(find.byKey(const Key('width'))).controller!.text,
      startsWith('59.4'),
    );
    await tester.tap(find.text('Guardar mueble'));
    await tester.pumpAndSettle();
    expect(store.items.single.widthCm, closeTo(59.4, 0.01));
    expect(store.items.single.heightCm, isNull);
    expect(store.items.single.isEstimated, isTrue);
    expect(store.items.single.referenceId, 'a4');
  });

  testWidgets(
    'invalid scale offers a retry and leaves manual entry available',
    (tester) async {
      final store = FakeLocalStore()
        ..items = [
          FurnitureItem(id: 'a', name: 'Mesa', imagePath: fixturePhotoPath),
        ];
      await tester.pumpWidget(MainApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mesa'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('measurement-photo')),
        120,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final photo = find.byKey(const Key('measurement-photo'));
      await tester.ensureVisible(photo);
      await tester.pumpAndSettle();
      for (final offset in [
        Offset((tester.getSize(photo).width - 280) / 2 + 20, 40),
        Offset((tester.getSize(photo).width - 280) / 2 + 20, 40),
        Offset((tester.getSize(photo).width - 280) / 2 + 30, 80),
        Offset((tester.getSize(photo).width - 280) / 2 + 130, 80),
      ]) {
        await tester.tapAt(tester.getTopLeft(photo) + offset);
        await tester.pump();
      }
      expect(find.textContaining('No hay escala válida'), findsOneWidget);
      expect(
        find.textContaining('Reintenta separando los puntos'),
        findsOneWidget,
      );
      expect(find.textContaining('Punto 1/4'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('width')),
        -120,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('width')))
            .controller!
            .text,
        isEmpty,
      );
      await tester.enterText(find.byKey(const Key('width')), '50');
      await tester.tap(find.text('Guardar mueble'));
      await tester.pumpAndSettle();
      expect(store.items.single.widthCm, 50);
      expect(store.items.single.isEstimated, isFalse);
    },
  );

  testWidgets('deleting furniture also removes its owned local photo', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(id: 'a', name: 'Sofá', imagePath: '/fake/photo.jpg'),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();

    expect(store.items, isEmpty);
    expect(store.deletedPaths, ['/fake/photo.jpg']);
  });

  testWidgets('removing a photo on edit persists only after saving', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(id: 'a', name: 'Mesa', imagePath: '/fake/photo.jpg'),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Quitar foto'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar foto'));
    await tester.pumpAndSettle();
    expect(store.deletedPaths, isEmpty);
    await tester.tap(find.text('Guardar mueble'));
    await tester.pumpAndSettle();
    expect(store.items.single.imagePath, isNull);
    expect(store.deletedPaths, ['/fake/photo.jpg']);
  });

  testWidgets(
    'removing an estimated photo retains values without false attribution',
    (tester) async {
      final store = FakeLocalStore()
        ..items = [
          FurnitureItem(
            id: 'a',
            name: 'Mesa',
            widthCm: 59.4,
            heightCm: 100,
            depthCm: 50,
            imagePath: fixturePhotoPath,
            isEstimated: true,
            referenceId: 'a4',
          ),
        ];
      await tester.pumpWidget(MainApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mesa'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Quitar foto'),
        120,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(find.text('Quitar foto'));
      await tester.drag(find.byType(ListView).last, const Offset(0, -250));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quitar foto'));
      await tester.pumpAndSettle();
      expect(find.textContaining('foto anterior'), findsOneWidget);
      expect(store.items.single.imagePath, fixturePhotoPath);
      await tester.tap(find.text('Guardar mueble'));
      await tester.pumpAndSettle();
      final item = store.items.single;
      expect(item.imagePath, isNull);
      expect(item.widthCm, 59.4);
      expect(item.heightCm, 100);
      expect(item.depthCm, 50);
      expect(item.isEstimated, isTrue);
      expect(item.referenceId, isNull);
      expect(find.textContaining('sin referencia fotográfica'), findsOneWidget);
    },
  );

  testWidgets(
    'replacing a photo preserves dimensions but drops its old reference',
    (tester) async {
      final store = FakeLocalStore()
        ..fixturePath = replacementPhotoPath
        ..items = [
          FurnitureItem(
            id: 'a',
            name: 'Mesa',
            widthCm: 59.4,
            heightCm: 100,
            imagePath: fixturePhotoPath,
            isEstimated: true,
            referenceId: 'a4',
          ),
        ];
      await tester.pumpWidget(
        MainApp(
          store: store,
          pickImage: (_) async => XFile.fromData(
            Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
            name: 'replacement.png',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mesa'));
      await tester.pumpAndSettle();
      final scroller = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Galería'),
        120,
        scrollable: scroller,
      );
      await tester.ensureVisible(find.text('Galería'));
      await tester.tap(find.text('Galería'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.textContaining('foto anterior'), findsOneWidget);
      await tester.tap(find.text('Guardar mueble'));
      await tester.pumpAndSettle();
      final item = store.items.single;
      expect(item.imagePath, replacementPhotoPath);
      expect(item.widthCm, 59.4);
      expect(item.heightCm, 100);
      expect(item.isEstimated, isTrue);
      expect(item.referenceId, isNull);
      expect(store.deletedPaths, [fixturePhotoPath]);
    },
  );

  testWidgets(
    'a new measurement does not relabel old values as new-photo estimates',
    (tester) async {
      final store = FakeLocalStore()
        ..fixturePath = replacementPhotoPath
        ..items = [
          FurnitureItem(
            id: 'a',
            name: 'Mesa',
            widthCm: 40,
            heightCm: 100,
            imagePath: fixturePhotoPath,
            isEstimated: true,
            referenceId: 'cd',
          ),
        ];
      await tester.pumpWidget(
        MainApp(
          store: store,
          pickImage: (_) async => XFile.fromData(
            Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
            name: 'replacement.png',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mesa'));
      await tester.pumpAndSettle();
      final scroller = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Galería'),
        120,
        scrollable: scroller,
      );
      await tester.tap(find.text('Galería'));
      await tester.pumpAndSettle();
      final photo = find.byKey(const Key('measurement-photo'));
      await tester.scrollUntilVisible(photo, 120, scrollable: scroller);
      await tester.ensureVisible(photo);
      await tester.pumpAndSettle();
      final left = (tester.getSize(photo).width - 280) / 2;
      for (final offset in [
        Offset(left + 20, 40),
        Offset(left + 120, 40),
        Offset(left + 20, 100),
        Offset(left + 220, 100),
      ]) {
        await tester.tapAt(tester.getTopLeft(photo) + offset);
        await tester.pump();
      }
      await tester.tap(find.text('Guardar mueble'));
      await tester.pumpAndSettle();
      expect(store.items.single.widthCm, closeTo(59.4, 0.01));
      expect(store.items.single.heightCm, 100);
      expect(store.items.single.referenceId, isNull);
    },
  );

  testWidgets('a partial retained estimate remains flagged after reopening', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'a',
          name: 'Mesa',
          widthCm: 59.4,
          imagePath: replacementPhotoPath,
          isEstimated: true,
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Faltan medidas · Estimación sin referencia fotográfica',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('sin respaldo de la foto actual'),
      findsOneWidget,
    );
    expect(
      tester.widget<TextField>(find.byKey(const Key('width'))).controller!.text,
      '59.4',
    );
  });

  testWidgets('cancelling an unsaved photo removes the temporary local copy', (
    tester,
  ) async {
    final store = FakeLocalStore();
    await tester.pumpWidget(
      MainApp(
        store: store,
        pickImage: (_) async => XFile.fromData(
          Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
          name: 'photo.jpg',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Galería'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Galería'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(store.items, isEmpty);
    expect(store.deletedPaths, ['/fake/photo.jpg']);
  });

  testWidgets('assisted measurement targets depth and remains editable', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(id: 'a', name: 'Mesa', imagePath: fixturePhotoPath),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    final scroller = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('measure-dimension')),
      120,
      scrollable: scroller,
    );
    await tester.ensureVisible(find.byKey(const Key('measure-dimension')));
    await tester.tap(find.byKey(const Key('measure-dimension')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Estimar fondo').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('measurement-photo')),
      120,
      scrollable: scroller,
    );
    final photo = find.byKey(const Key('measurement-photo'));
    await tester.ensureVisible(photo);
    await tester.pumpAndSettle();
    final left = (tester.getSize(photo).width - 280) / 2;
    for (final offset in [
      Offset(left + 20, 40),
      Offset(left + 120, 40),
      Offset(left + 20, 100),
      Offset(left + 220, 100),
    ]) {
      await tester.tapAt(tester.getTopLeft(photo) + offset);
      await tester.pump();
    }
    await tester.scrollUntilVisible(
      find.byKey(const Key('depth')),
      -120,
      scrollable: scroller,
    );
    expect(
      tester.widget<TextField>(find.byKey(const Key('depth'))).controller!.text,
      startsWith('59.4'),
    );
    await tester.enterText(find.byKey(const Key('depth')), '64');
    await tester.tap(find.text('Guardar mueble'));
    await tester.pumpAndSettle();
    expect(store.items.single.depthCm, 64);
    expect(store.items.single.widthCm, isNull);
    expect(store.items.single.isEstimated, isTrue);
  });

  testWidgets('depth measurement warns it cannot infer hidden depth', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(id: 'a', name: 'Mesa', imagePath: fixturePhotoPath),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('measure-dimension')),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.byKey(const Key('measure-dimension')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Estimar fondo').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('fondo oculto'), findsOneWidget);
    expect(find.textContaining('tramo visible'), findsWidgets);
  });

  testWidgets('back navigation cannot discard a photo during pending save', (
    tester,
  ) async {
    final store = SlowSaveStore();
    await tester.pumpWidget(
      MainApp(
        store: store,
        pickImage: (_) async => XFile.fromData(
          Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
          name: 'photo.jpg',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Sofá');
    await tester.scrollUntilVisible(
      find.text('Galería'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Galería'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar mueble'));
    await tester.pump();
    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Guardar mueble'), findsOneWidget);
    expect(store.deletedPaths, isEmpty);

    store.releaseSave.complete();
    await tester.pumpAndSettle();
    expect(store.items.single.imagePath, '/fake/photo.jpg');
    expect(store.deletedPaths, isEmpty);
  });

  testWidgets('save waits until a requested HTTPS photo is downloaded', (
    tester,
  ) async {
    final store = SlowDownloadStore();
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Lámpara');
    await tester.scrollUntilVisible(
      find.byKey(const Key('image-url')),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(
      find.byKey(const Key('image-url')),
      'https://example.com/photo.png',
    );
    await tester.ensureVisible(find.text('Importar URL'));
    await tester.tap(find.text('Importar URL'));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardar mueble'),
          )
          .onPressed,
      isNull,
    );

    store.releaseDownload.complete('/fake/download.jpg');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardar mueble'),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('Guardar mueble'));
    await tester.pumpAndSettle();
    expect(store.items.single.imagePath, '/fake/download.jpg');
  });
}
