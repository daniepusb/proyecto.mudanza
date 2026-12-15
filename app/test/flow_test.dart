import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mudanza/data/local_store.dart';
import 'package:mudanza/domain/calibration.dart';

import 'package:mudanza/domain/inventory.dart';
import 'package:mudanza/domain/measurement.dart';
import 'package:mudanza/main.dart';

class FakeCamera implements CameraSession {
  bool initialized = false;
  bool disposed = false;
  final flashes = <bool>[];
  @override
  Future<void> initialize() async {
    initialized = true;
    if (failInitialize) throw StateError('Permission denied');
  }

  @override
  Widget preview() =>
      const ColoredBox(color: Color(0xff3d4c47), child: Text('Vista en vivo'));
  @override
  double get aspectRatio => 1;
  @override
  Future<void> setTorch(bool on) async {
    flashes.add(on);
    if (failTorch) throw StateError('No flashlight hardware');
  }

  bool failTorch = false;
  bool failInitialize = false;
  @override
  Future<XFile> capture() async => XFile(FlowStore.testPhoto);
  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class FlowStore extends LocalStore {
  static late String testPhoto;
  List<FurnitureItem> items = [];
  ReferenceKind reference = ReferenceKind.a4;
  String? photo;
  final deleted = <String>[];
  Completer<void>? saveGate;
  @override
  Future<List<FurnitureItem>> loadItems() async => List.of(items);
  @override
  Future<void> saveItems(List<FurnitureItem> value) async {
    if (saveGate != null) await saveGate!.future;
    items = List.of(value);
  }

  @override
  Future<ReferenceKind> loadReference() async => reference;
  @override
  Future<void> saveReference(ReferenceKind kind) async => reference = kind;
  @override
  Future<String> saveImage(XFile file) async => photo!;
  @override
  Future<void> deleteImage(String path) async => deleted.add(path);
}

void main() {
  late Directory directory;
  late String photo;
  late String replacement;
  setUpAll(() async {
    directory = await Directory(
      '${Platform.environment['HOME']}/.hermes/cache/scratch',
    ).createTemp('mudanza-flow-');
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 560, 400),
      ui.Paint()..color = const ui.Color(0xff336699),
    );
    final image = await recorder.endRecording().toImage(560, 400);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    photo = '${directory.path}/photo.png';
    await File(photo).writeAsBytes(bytes!.buffer.asUint8List());
    FlowStore.testPhoto = photo;
    replacement = '${directory.path}/replacement.png';
    await File(photo).copy(replacement);
    final done = Completer<void>();
    final stream = FileImage(File(photo)).resolve(ImageConfiguration.empty);
    late ImageStreamListener listener;
    listener = ImageStreamListener(
      (_, _) => done.complete(),
      onError: (e, _) => done.completeError(e),
    );
    stream.addListener(listener);
    await done.future;
    stream.removeListener(listener);
  });
  tearDownAll(() => directory.delete(recursive: true));

  testWidgets(
    'manual route uses independent data, dimensions and review screens',
    (tester) async {
      final store = FlowStore();
      await tester.pumpWidget(MainApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Añadir mueble'));
      await tester.pumpAndSettle();
      expect(find.text('Datos y fuente'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('name')), 'Sofá');
      await tester.tap(find.text('Medidas manuales'));
      await tester.pumpAndSettle();
      expect(find.text('Medidas manuales'), findsOneWidget);
      for (final (key, value) in [
        ('width', '100'),
        ('height', '200'),
        ('depth', '50'),
      ]) {
        await tester.enterText(find.byKey(Key(key)), value);
      }
      await tester.tap(find.text('Revisar medidas'));
      await tester.pumpAndSettle();
      expect(find.text('Revisar y guardar'), findsOneWidget);
      expect(find.textContaining('Manual'), findsWidgets);
      await tester.tap(find.text('Guardar mueble'));
      await tester.pumpAndSettle();
      expect(store.items.single.volumeM3, 1);
      expect(store.items.single.axes['width']!.source, AxisSource.manual);
    },
  );

  testWidgets('gallery photo enters a separate reference calibration screen', (
    tester,
  ) async {
    final store = FlowStore()..photo = photo;
    ImageSource? source;
    await tester.pumpWidget(
      MainApp(
        store: store,
        pickImage: (choice) async {
          source = choice;
          return XFile(photo);
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Mesa');
    expect(find.text('Importar URL'), findsNothing);
    expect(find.byKey(const Key('image-url')), findsNothing);
    await tester.tap(find.text('Galería'));
    await tester.pumpAndSettle();
    expect(source, ImageSource.gallery);
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    expect(find.text('Referencia'), findsOneWidget);
    expect(find.byKey(const Key('reference-photo')), findsOneWidget);
    expect(find.byKey(const Key('reference')), findsOneWidget);
    expect(find.textContaining('mismo plano'), findsWidgets);
  });

  testWidgets('calibrate once then mark only two visible endpoints per axis', (
    tester,
  ) async {
    final store = FlowStore()..photo = photo;
    await tester.pumpWidget(
      MainApp(store: store, pickImage: (_) async => XFile(photo)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Mesa');
    await tester.tap(find.text('Galería'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reference')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CD (diámetro)').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reference-length')), '20');
    await tapPhoto(tester, 'reference-photo', 100, 100);
    await tapPhoto(tester, 'reference-photo', 200, 100);
    await tester.tap(find.text('Confirmar referencia'));
    await tester.pumpAndSettle();
    expect(find.text('Dimensiones por eje'), findsOneWidget);
    expect(find.text('Puntos de ancho: 0/2'), findsOneWidget);
    await tapPhoto(tester, 'axis-photo', 100, 160);
    await tapPhoto(tester, 'axis-photo', 250, 160);
    await tester.scrollUntilVisible(
      find.text('Puntos de ancho: 2/2'),
      -100,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Puntos de ancho: 2/2'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('confirm-plane')),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.byKey(const Key('confirm-plane')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Aplicar eje'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Aplicar eje'));
    await tester.pumpAndSettle();
    expect(find.textContaining('30.0 cm'), findsWidgets);
    await tester.tap(find.byKey(const Key('axis-height')));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.text('Puntos de alto: 0/2'), findsOneWidget);
    expect(find.byKey(const Key('reference-photo')), findsNothing);
    await tester.tap(find.text('Revisar medidas'));
    await tester.pumpAndSettle();
    expect(find.text('Revisar y guardar'), findsOneWidget);
    await tester.tap(find.text('Guardar mueble'));
    await tester.pumpAndSettle();
    expect(store.items.single.widthCm, closeTo(30, .1));
    expect(store.items.single.heightCm, isNull);
    expect(store.items.single.axes['width']!.source, AxisSource.assisted);
    expect(store.items.single.volumeM3, isNull);
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    expect(find.text('Puntos de referencia: 2/2'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('reference-length')))
          .controller
          ?.text,
      '20.0',
    );
    await tester.scrollUntilVisible(
      find.text('Continuar con referencia guardada'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(find.text('Continuar con referencia guardada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con referencia guardada'));
    await tester.pumpAndSettle();
    expect(find.text('Dimensiones por eje'), findsOneWidget);
    await tester.tap(find.byKey(const Key('axis-height')));
    await tester.pumpAndSettle();
    expect(find.text('Puntos de alto: 0/2'), findsOneWidget);
  });
  testWidgets(
    'replacement warns first, cancellation leaves photo and values untouched',
    (tester) async {
      final store = FlowStore()
        ..photo = replacement
        ..items = [
          FurnitureItem(
            id: 'm',
            name: 'Mesa',
            imagePath: photo,
            widthCm: 40,
            heightCm: 50,
            axes: const {
              'width': AxisInfo(
                AxisSource.automatic,
                referenceId: 'a4',
                planeConfirmed: true,
              ),
              'height': AxisInfo(AxisSource.manual),
            },
            isEstimated: true,
            referenceId: 'a4',
          ),
        ];
      var calls = 0;
      await tester.pumpWidget(
        MainApp(
          store: store,
          pickImage: (_) async {
            calls++;
            return XFile(replacement);
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mesa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Galería'));
      await tester.pumpAndSettle();
      expect(find.text('Reemplazar foto'), findsOneWidget);
      expect(calls, 0);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      await tester.tap(find.text('Medidas manuales'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revisar medidas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar mueble'));
      await tester.pumpAndSettle();
      expect(store.items.single.imagePath, photo);
      expect(store.items.single.axes['width']!.source, AxisSource.automatic);
      expect(store.deleted, isEmpty);
    },
  );

  testWidgets(
    'confirmed replacement flags photo axis while retaining manual axis',
    (tester) async {
      final store = FlowStore()
        ..photo = replacement
        ..items = [
          FurnitureItem(
            id: 'm',
            name: 'Mesa',
            imagePath: photo,
            widthCm: 40,
            heightCm: 50,
            axes: const {
              'width': AxisInfo(
                AxisSource.automatic,
                referenceId: 'a4',
                planeConfirmed: true,
              ),
              'height': AxisInfo(AxisSource.manual),
            },
            isEstimated: true,
            referenceId: 'a4',
            photoCalibration: SavedPhotoCalibration.create(
              imagePath: photo,
              kind: ReferenceKind.a4,
              width: 560,
              height: 400,
              points: const [
                Point(100, 100),
                Point(300, 100),
                Point(300, 200),
                Point(100, 200),
              ],
              firstEdgeLong: true,
            ),
          ),
        ];
      await tester.pumpWidget(
        MainApp(store: store, pickImage: (_) async => XFile(replacement)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mesa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Galería'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reemplazar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Medidas manuales'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revisar medidas'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisar medida'), findsWidgets);
      await tester.tap(find.text('Guardar mueble'));
      await tester.pumpAndSettle();
      final item = store.items.single;
      expect(item.imagePath, replacement);
      expect(item.widthCm, 40);
      expect(item.axes['width']!.source, AxisSource.review);
      expect(item.axes['height']!.source, AxisSource.manual);
      expect(item.referenceId, isNull);
      expect(item.photoCalibration, isNull);
      expect(store.deleted, [photo]);
    },
  );

  testWidgets(
    'root back asks to discard and removes unsaved photo only after confirmation',
    (tester) async {
      final store = FlowStore()..photo = photo;
      await tester.pumpWidget(
        MainApp(store: store, pickImage: (_) async => XFile(photo)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Añadir mueble'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('name')), 'Mesa');
      await tester.tap(find.text('Galería'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar cambios'), findsOneWidget);
      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(store.deleted, isEmpty);
      expect(find.text('Datos y fuente'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(store.items, isEmpty);
      expect(store.deleted, [photo]);
    },
  );

  testWidgets(
    'pending save blocks navigation and photo deletion until it completes',
    (tester) async {
      final store = FlowStore()
        ..photo = photo
        ..saveGate = Completer<void>();
      await tester.pumpWidget(
        MainApp(store: store, pickImage: (_) async => XFile(photo)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Añadir mueble'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('name')), 'Sofá');
      await tester.tap(find.text('Galería'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Medidas manuales'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revisar medidas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar mueble'));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Guardar mueble'),
            )
            .onPressed,
        isNull,
      );
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Revisar y guardar'), findsOneWidget);
      expect(store.deleted, isEmpty);
      store.saveGate!.complete();
      await tester.pumpAndSettle();
      expect(store.items.single.imagePath, photo);
      expect(store.deleted, isEmpty);
    },
  );
  testWidgets(
    'camera owns preview, grid, torch and capture without image-picker camera',
    (tester) async {
      final camera = FakeCamera();
      final store = FlowStore()..photo = photo;
      await tester.pumpWidget(
        MainApp(
          store: store,
          cameraFactory: () => camera,
          pickImage: (source) async {
            expect(source, ImageSource.gallery);
            return XFile(photo);
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Añadir mueble'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cámara'));
      await tester.pumpAndSettle();
      expect(camera.initialized, isTrue);
      expect(find.text('Vista en vivo'), findsOneWidget);
      expect(find.byKey(const Key('camera-grid')), findsOneWidget);
      await tester.tap(find.byKey(const Key('grid-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('camera-grid')), findsNothing);
      await tester.tap(find.byKey(const Key('torch-toggle')));
      await tester.pumpAndSettle();
      expect(camera.flashes, [true]);
      await tester.tap(find.byKey(const Key('capture')));
      await tester.pumpAndSettle();
      expect(camera.disposed, isTrue);
      expect(find.text('Datos y fuente'), findsOneWidget);
      expect(find.text('Continuar con la foto'), findsOneWidget);
    },
  );
  testWidgets('theme selector persists dark mode and help explains limits', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = FlowStore();
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.system,
    );
    await tester.tap(find.byTooltip('Tema'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(
      (await SharedPreferences.getInstance()).getString('theme_mode'),
      'dark',
    );
    await tester.tap(find.byTooltip('Ayuda'));
    await tester.pumpAndSettle();
    expect(find.textContaining('fondo oculto'), findsWidgets);
    expect(find.textContaining('sin foto'), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ayuda'));
    await tester.pumpAndSettle();
    expect(find.textContaining('mismo plano'), findsWidgets);
  });
  testWidgets('review computes only complete volume and labels partial total', (
    tester,
  ) async {
    await tester.pumpWidget(MainApp(store: FlowStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Caja');
    await tester.tap(find.text('Medidas manuales'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('width')), '100');
    await tester.enterText(find.byKey(const Key('height')), '100');
    await tester.tap(find.text('Revisar medidas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Volumen no disponible'), findsOneWidget);
    expect(find.textContaining('total parcial'), findsWidgets);
    await tester.enterText(find.byKey(const Key('depth')), '100');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    expect(find.text('Volumen estimado de ocupación: 1.00 m³'), findsOneWidget);
  });
  testWidgets(
    'camera permission failure offers gallery and unsupported torch disables itself',
    (tester) async {
      final denied = FakeCamera()..failInitialize = true;
      await tester.pumpWidget(
        MainApp(
          store: FlowStore()..photo = photo,
          cameraFactory: () => denied,
          pickImage: (_) async => XFile(photo),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Añadir mueble'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cámara'));
      await tester.pumpAndSettle();
      expect(find.textContaining('sin permiso'), findsOneWidget);
      expect(
        tester.widget<IconButton>(find.byKey(const Key('capture'))).onPressed,
        isNull,
      );
      await tester.tap(find.text('Usar galería'));
      await tester.pumpAndSettle();
      expect(find.text('Continuar con la foto'), findsOneWidget);
      final noTorch = FakeCamera()..failTorch = true;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(
        MainApp(store: FlowStore(), cameraFactory: () => noTorch),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Añadir mueble'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cámara'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('torch-toggle')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('linterna no está disponible'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('torch-toggle')))
            .onPressed,
        isNull,
      );
      expect(
        tester.widget<IconButton>(find.byKey(const Key('capture'))).onPressed,
        isNotNull,
      );
    },
  );
}

Future<void> tapPhoto(
  WidgetTester tester,
  String key,
  double x,
  double y,
) async {
  final target = find.byKey(Key(key));
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  final size = tester.getSize(target);
  final fittedWidth = size.height * 560 / 400;
  final left = (size.width - fittedWidth) / 2;
  await tester.tapAt(
    tester.getTopLeft(target) +
        Offset(left + x * fittedWidth / 560, y * size.height / 400),
  );
  await tester.pumpAndSettle();
}
