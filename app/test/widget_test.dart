import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mudanza/data/local_store.dart';
import 'package:mudanza/data/photo_analysis.dart';
import 'package:mudanza/domain/inventory.dart';
import 'package:mudanza/domain/measurement.dart';
import 'package:mudanza/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The previous single-screen tests are retargeted to the same storage,
// deletion, async and provenance contracts on the multi-screen v1 flow.
class FakeLocalStore extends LocalStore {
  List<FurnitureItem> items = [];
  ReferenceKind reference = ReferenceKind.a4;
  String? pickedPath;
  final deletedPaths = <String>[];
  Completer<void>? saveGate;
  Completer<void>? imageGate;
  int saveCalls = 0;
  @override
  Future<List<FurnitureItem>> loadItems() async => List.of(items);
  @override
  Future<void> saveItems(List<FurnitureItem> value) async {
    saveCalls++;
    if (saveGate != null) await saveGate!.future;
    items = List.of(value);
  }

  @override
  Future<ReferenceKind> loadReference() async => reference;
  @override
  Future<void> saveReference(ReferenceKind value) async => reference = value;
  @override
  Future<String> saveImage(XFile file) async {
    if (imageGate != null) await imageGate!.future;
    return pickedPath ?? file.path;
  }

  @override
  Future<void> deleteImage(String path) async {
    deletedPaths.add(path);
  }
}

void main() {
  late Directory directory;
  late String photo, replacement;
  setUpAll(() async {
    directory = await Directory(
      Platform.environment['MUDANZA_TEST_TMP'] ?? Directory.systemTemp.path,
    ).createTemp('mudanza-widget-');
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      const ui.Rect.fromLTWH(0, 0, 560, 400),
      ui.Paint()..color = const ui.Color(0xff396366),
    );
    final image = await recorder.endRecording().toImage(560, 400);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    photo = '${directory.path}/photo.png';
    replacement = '${directory.path}/replacement.png';
    await File(photo).writeAsBytes(bytes!.buffer.asUint8List());
    await File(photo).copy(replacement);
    final done = Completer<void>();
    final stream = FileImage(File(photo)).resolve(ImageConfiguration.empty);
    late ImageStreamListener listener;
    listener = ImageStreamListener((_, _) {
      stream.removeListener(listener);
      done.complete();
    });
    stream.addListener(listener);
    await done.future;
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDownAll(() async => directory.delete(recursive: true));

  testWidgets('inventory card shows local thumbnail and per-axis status', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'a',
          name: 'Sofá',
          imagePath: photo,
          widthCm: 92,
          heightCm: 57,
          isEstimated: true,
          axes: const {
            'width': AxisInfo(AxisSource.review),
            'height': AxisInfo(AxisSource.manual),
          },
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inventory-photo-a')), findsOneWidget);
    expect(find.textContaining('Ancho: 92'), findsOneWidget);
    expect(find.textContaining('Revisar'), findsWidgets);
    expect(find.textContaining('Fondo: Sin medida'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_outlined), findsWidgets);
  });
  testWidgets('inventory offers a manual add entry point', (tester) async {
    await tester.pumpWidget(MainApp(store: FakeLocalStore()));
    await tester.pumpAndSettle();
    expect(find.text('Añadir mueble'), findsOneWidget);
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    expect(find.text('Medidas manuales'), findsOneWidget);
    expect(find.byKey(const Key('image-url')), findsNothing);
  });
  testWidgets('manual dimensions start blank without a photo', (tester) async {
    await tester.pumpWidget(MainApp(store: FakeLocalStore()));
    await tester.pumpAndSettle();
    await _newManual(tester, 'Mesa');
    for (final axis in ['width', 'height', 'depth']) {
      expect(
        tester.widget<TextField>(find.byKey(Key(axis))).controller!.text,
        isEmpty,
      );
    }
    expect(find.textContaining('No necesitas una foto'), findsOneWidget);
  });
  testWidgets('saving manual dimensions persists item and known total', (
    tester,
  ) async {
    final store = FakeLocalStore();
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await _newManual(tester, 'Sofá');
    await tester.enterText(find.byKey(const Key('width')), '100');
    await tester.enterText(find.byKey(const Key('height')), '200');
    await tester.enterText(find.byKey(const Key('depth')), '50');
    await _reviewFromManual(tester);
    expect(find.text('Volumen estimado de ocupación: 1.00 m³'), findsOneWidget);
    await _save(tester);
    expect(store.items.single.volumeM3, 1);
    expect(store.items.single.isEstimated, isFalse);
    expect(find.text('Total conocido: 1.00 m³'), findsOneWidget);
  });
  testWidgets(
    'incomplete inventory warns total partial and no definitive truck',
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
      expect(find.textContaining('Total parcial: 1 mueble'), findsOneWidget);
      expect(find.textContaining('Camión recomendado'), findsNothing);
      for (final capacity in ['10', '12', '20']) {
        expect(
          find.textContaining('$capacity m³: no concluyente'),
          findsOneWidget,
        );
      }
    },
  );
  testWidgets('deletion confirmation cancels without changing inventory', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [FurnitureItem(id: 'a', name: 'Sofá')];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(store.items.single.name, 'Sofá');
    expect(store.deletedPaths, isEmpty);
  });
  testWidgets('removing an item updates inventory, total and owned photo', (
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
          imagePath: photo,
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(store.items, isEmpty);
    expect(store.deletedPaths, [photo]);
    expect(find.text('Total conocido: 0.00 m³'), findsOneWidget);
  });
  testWidgets('a pending deletion cannot race a second deletion', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(id: 'a', name: 'Sofá'),
        FurnitureItem(id: 'b', name: 'Mesa'),
      ]
      ..saveGate = Completer<void>();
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
    store.saveGate!.complete();
    await tester.pumpAndSettle();
    expect(store.items.map((item) => item.id), ['b']);
    await tester.tap(find.byKey(const Key('delete-b')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(store.saveCalls, 2);
    expect(store.items, isEmpty);
  });
  testWidgets('editing retains identity and updates measurement', (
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
    await tester.tap(find.text('Sofá'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medidas manuales'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('width'))).controller!.text,
      '100.0',
    );
    await tester.enterText(find.byKey(const Key('width')), '150');
    await _reviewFromManual(tester);
    await _save(tester);
    expect(store.items.single.id, 'a');
    expect(store.items.single.widthCm, 150);
    expect(find.text('Total conocido: 1.50 m³'), findsOneWidget);
  });
  testWidgets(
    'legacy estimate without photo clears unsupported reference, keeps value',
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
      await tester.tap(find.text('Medidas manuales'));
      await tester.pumpAndSettle();
      await _reviewFromManual(tester);
      await _save(tester);
      expect(store.items.single.widthCm, 100);
      expect(store.items.single.referenceId, isNull);
      expect(store.items.single.isEstimated, isTrue);
    },
  );
  testWidgets('numeric estimates count in known volume and are labeled', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'a',
          name: 'Armario',
          widthCm: 100,
          heightCm: 100,
          depthCm: 100,
          isEstimated: true,
          axes: const {
            'width': AxisInfo(
              AxisSource.assisted,
              referenceId: 'a4',
              planeConfirmed: true,
            ),
          },
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Total conocido: 1.00 m³'), findsOneWidget);
    expect(find.textContaining('1 estimado'), findsOneWidget);
    expect(find.textContaining('garantiza'), findsOneWidget);
  });
  testWidgets(
    'editing a photo shows its saved reference rather than another item preference',
    (tester) async {
      final store = FakeLocalStore()
        ..reference = ReferenceKind.a4
        ..items = [
          FurnitureItem(
            id: 'r',
            name: 'Sofá',
            imagePath: photo,
            referenceId: 'cd',
            widthCm: 92,
            isEstimated: true,
            axes: const {
              'width': AxisInfo(
                AxisSource.assisted,
                referenceId: 'cd',
                planeConfirmed: true,
              ),
            },
          ),
        ];
      await tester.pumpWidget(MainApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sofá'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar con la foto'));
      await tester.pumpAndSettle();
      expect(find.text('CD (diámetro)'), findsOneWidget);
      expect(find.text('Puntos de referencia: 0/2'), findsOneWidget);
      expect(store.reference, ReferenceKind.a4);
    },
  );
  testWidgets('reference type preference survives next item, not calibration', (
    tester,
  ) async {
    final store = FakeLocalStore()..pickedPath = photo;
    await tester.pumpWidget(
      MainApp(store: store, pickImage: (_) async => XFile(photo)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galería'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reference')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CD (diámetro)').last);
    await tester.pumpAndSettle();
    expect(store.reference, ReferenceKind.cd);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galería'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    expect(find.text('CD (diámetro)'), findsOneWidget);
    expect(find.text('Puntos de referencia: 0/2'), findsOneWidget);
  });
  testWidgets('gallery selection copies to one local inventory photo', (
    tester,
  ) async {
    final store = FakeLocalStore()..pickedPath = photo;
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
    await tester.drag(find.byType(ListView).last, const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medidas manuales'));
    await tester.pumpAndSettle();
    await _reviewFromManual(tester);
    await _save(tester);
    expect(store.items.single.imagePath, photo);
  });
  testWidgets('URL import absent while historical local copy can open', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [FurnitureItem(id: 'old', name: 'Armario', imagePath: photo)];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Armario'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('image-url')), findsNothing);
    expect(find.text('Importar URL'), findsNothing);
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
    expect(store.items.single.imagePath, photo);
  });
  testWidgets('missing local photo cannot produce a measured axis', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'missing',
          name: 'Mesa',
          imagePath: '/private/missing.png',
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Confirmar referencia'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Confirmar referencia'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo abrir la foto'), findsOneWidget);
    await tester.tap(find.text('Revisar sin medir con foto'));
    await tester.pumpAndSettle();
    await _save(tester);
    expect(store.items.single.widthCm, isNull);
    expect(store.items.single.referenceId, isNull);
  });
  testWidgets('letterbox taps are not counted as points on photo', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [FurnitureItem(id: 'a', name: 'Mesa', imagePath: photo)];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    final target = find.byKey(const Key('reference-photo'));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getTopLeft(target) + const Offset(5, 120));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.text('Puntos de referencia: 0/4'), findsOneWidget);
  });
  testWidgets(
    'invalid two-point scale refuses measure and manual route remains usable',
    (tester) async {
      final store = FakeLocalStore()
        ..items = [FurnitureItem(id: 'a', name: 'Mesa', imagePath: photo)];
      await tester.pumpWidget(MainApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mesa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar con la foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reference')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CD (diámetro)').last);
      await tester.pumpAndSettle();
      await _tapPhoto(tester, 'reference-photo', 100, 100);
      await _tapPhoto(tester, 'reference-photo', 102, 100);
      await tester.scrollUntilVisible(
        find.text('Confirmar referencia'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Confirmar referencia'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Referencia no válida'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Revisar sin medir con foto'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(find.text('Revisar sin medir con foto'));
      await tester.drag(find.byType(ListView).last, const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revisar sin medir con foto'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Volumen no disponible'), findsOneWidget);
    },
  );
  testWidgets('removing a photo on edit persists only after saving', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [FurnitureItem(id: 'a', name: 'Mesa', imagePath: photo)];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    await _removePhoto(tester);
    expect(store.items.single.imagePath, photo);
    expect(store.deletedPaths, isEmpty);
    await tester.tap(find.text('Medidas manuales'));
    await tester.pumpAndSettle();
    await _reviewFromManual(tester);
    await _save(tester);
    expect(store.items.single.imagePath, isNull);
    expect(store.deletedPaths, [photo]);
  });
  testWidgets('removing an estimated photo retains numbers, flags review', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'a',
          name: 'Mesa',
          imagePath: photo,
          widthCm: 59.4,
          heightCm: 100,
          depthCm: 50,
          isEstimated: true,
          referenceId: 'a4',
          axes: const {
            'width': AxisInfo(
              AxisSource.automatic,
              referenceId: 'a4',
              planeConfirmed: true,
            ),
            'height': AxisInfo(AxisSource.manual),
          },
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    await _removePhoto(tester);
    await tester.tap(find.text('Medidas manuales'));
    await tester.pumpAndSettle();
    await _reviewFromManual(tester);
    expect(find.textContaining('Revisar medida'), findsWidgets);
    await _save(tester);
    expect(store.items.single.widthCm, 59.4);
    expect(store.items.single.axes['width']!.source, AxisSource.review);
    expect(store.items.single.axes['height']!.source, AxisSource.manual);
    expect(store.items.single.referenceId, isNull);
  });
  testWidgets('partial retained estimate stays flagged on reopening', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'a',
          name: 'Mesa',
          imagePath: replacement,
          widthCm: 59.4,
          isEstimated: true,
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    expect(find.textContaining('sin referencia fotográfica'), findsOneWidget);
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medidas manuales'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('width'))).controller!.text,
      '59.4',
    );
  });
  testWidgets('cancel unsaved photo removes temporary copy, not inventory', (
    tester,
  ) async {
    final store = FakeLocalStore()..pickedPath = photo;
    await tester.pumpWidget(
      MainApp(store: store, pickImage: (_) async => XFile(photo)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir mueble'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galería'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(store.items, isEmpty);
    expect(store.deletedPaths, [photo]);
  });
  testWidgets(
    'pending local image import prevents leaving before copy settles',
    (tester) async {
      final store = FakeLocalStore()
        ..pickedPath = photo
        ..imageGate = Completer<void>();
      await tester.pumpWidget(
        MainApp(store: store, pickImage: (_) async => XFile(photo)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Añadir mueble'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Galería'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Datos y fuente'), findsOneWidget);
      expect(store.items, isEmpty);
      expect(store.deletedPaths, isEmpty);
      store.imageGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Continuar con la foto'), findsOneWidget);
    },
  );
  testWidgets('automatic proposal is available but does not infer three axes', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [FurnitureItem(id: 'p', name: 'Tablero', imagePath: photo)];
    await tester.pumpWidget(
      MainApp(
        store: store,
        analyzePhoto: (_, _) async => PlaneProposal(
          marker: const [
            Point(183, 118),
            Point(331, 118),
            Point(331, 223),
            Point(183, 223),
          ],
          face: const [
            Point(40, 35),
            Point(520, 35),
            Point(520, 355),
            Point(40, 355),
          ],
          width: 560,
          height: 400,
          firstEdgeLong: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tablero'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auto-detect')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Contornos propuestos'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Confirmar referencia'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Confirmar referencia'));
    await tester.pumpAndSettle();
    expect(find.text('Dimensiones por eje'), findsOneWidget);
    expect(find.textContaining('Usar tramo propuesto'), findsOneWidget);
    await tester.tap(find.textContaining('Usar tramo propuesto'));
    await tester.pumpAndSettle();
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
    await tester.drag(find.byType(ListView).last, const Offset(0, -180));
    await tester.pumpAndSettle();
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
    await tester.tap(find.text('Revisar medidas'));
    await tester.pumpAndSettle();
    await _save(tester);
    expect(store.items.single.axes['width']!.source, AxisSource.automatic);
    expect(store.items.single.heightCm, isNull);
    expect(store.items.single.depthCm, isNull);
    expect(store.items.single.volumeM3, isNull);
  });
  testWidgets('no detected marker leaves reference retry and manual review', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [FurnitureItem(id: 'p', name: 'Tablero', imagePath: photo)];
    await tester.pumpWidget(
      MainApp(store: store, analyzePhoto: (_, _) async => null),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tablero'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auto-detect')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('No se pudo reconocer'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.textContaining('No se pudo reconocer'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Revisar sin medir con foto'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Revisar sin medir con foto'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Volumen no disponible'), findsOneWidget);
  });
  testWidgets('changing reference points invalidates old photo axes only', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'r',
          name: 'Mesa',
          imagePath: photo,
          widthCm: 92,
          heightCm: 50,
          isEstimated: true,
          referenceId: 'a4',
          axes: const {
            'width': AxisInfo(
              AxisSource.automatic,
              referenceId: 'a4',
              planeConfirmed: true,
            ),
            'height': AxisInfo(AxisSource.manual),
          },
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    await _tapPhoto(tester, 'reference-photo', 120, 110);
    await tester.scrollUntilVisible(
      find.text('Revisar sin medir con foto'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisar sin medir con foto'));
    await tester.pumpAndSettle();
    await _save(tester);
    expect(store.items.single.widthCm, 92);
    expect(store.items.single.axes['width']!.source, AxisSource.review);
    expect(store.items.single.axes['height']!.source, AxisSource.manual);
    expect(store.items.single.referenceId, isNull);
  });
  testWidgets('changing segment length invalidates old photo calibration', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..reference = ReferenceKind.cd
      ..items = [
        FurnitureItem(
          id: 'r',
          name: 'Mesa',
          imagePath: photo,
          widthCm: 92,
          isEstimated: true,
          referenceId: 'cd',
          axes: const {
            'width': AxisInfo(
              AxisSource.assisted,
              referenceId: 'cd',
              planeConfirmed: true,
            ),
          },
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con la foto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reference-length')), '8');
    await tester.scrollUntilVisible(
      find.text('Revisar sin medir con foto'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisar sin medir con foto'));
    await tester.pumpAndSettle();
    await _save(tester);
    expect(store.items.single.widthCm, 92);
    expect(store.items.single.axes['width']!.source, AxisSource.review);
    expect(store.items.single.referenceId, isNull);
  });
  testWidgets('correcting all photo values manually removes estimated badge', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'm',
          name: 'Sofá',
          imagePath: photo,
          widthCm: 92,
          heightCm: 57,
          depthCm: 33,
          isEstimated: true,
          referenceId: 'a4',
          axes: const {
            'width': AxisInfo(
              AxisSource.automatic,
              referenceId: 'a4',
              planeConfirmed: true,
            ),
            'height': AxisInfo(
              AxisSource.assisted,
              referenceId: 'a4',
              planeConfirmed: true,
            ),
            'depth': AxisInfo(
              AxisSource.assisted,
              referenceId: 'a4',
              planeConfirmed: true,
            ),
          },
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sofá'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medidas manuales'));
    await tester.pumpAndSettle();
    for (final (key, value) in [
      ('width', '100'),
      ('height', '60'),
      ('depth', '40'),
    ]) {
      await tester.enterText(find.byKey(Key(key)), value);
    }
    await _reviewFromManual(tester);
    await _save(tester);
    expect(store.items.single.isEstimated, isFalse);
    expect(store.items.single.referenceId, isNull);
    expect(
      store.items.single.axes.values.every(
        (axis) => axis.source == AxisSource.manual,
      ),
      isTrue,
    );
  });
  testWidgets('manual correction removes automatic provenance on edited axis', (
    tester,
  ) async {
    final store = FakeLocalStore()
      ..items = [
        FurnitureItem(
          id: 'm',
          name: 'Rectángulo',
          widthCm: 96.3,
          imagePath: photo,
          isEstimated: true,
          referenceId: 'a4',
          axes: const {
            'width': AxisInfo(
              AxisSource.automatic,
              referenceId: 'a4',
              planeConfirmed: true,
            ),
          },
        ),
      ];
    await tester.pumpWidget(MainApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rectángulo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medidas manuales'));
    await tester.pumpAndSettle();
    await _reviewFromManual(tester);
    await tester.enterText(find.byKey(const Key('width')), '110');
    await _save(tester);
    expect(store.items.single.axes['width']!.source, AxisSource.manual);
    expect(store.items.single.axes['width']!.referenceId, isNull);
    expect(store.items.single.widthCm, 110);
  });
}

Future<void> _newManual(WidgetTester tester, String name) async {
  await tester.tap(find.text('Añadir mueble'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('name')), name);
  await tester.tap(find.text('Medidas manuales'));
  await tester.pumpAndSettle();
}

Future<void> _reviewFromManual(WidgetTester tester) async {
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
  await tester.tap(find.text('Revisar medidas'));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
  await tester.tap(find.text('Guardar mueble'));
  await tester.pumpAndSettle();
}

Future<void> _removePhoto(WidgetTester tester) async {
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
  await tester.pumpAndSettle();
  await tester.tap(find.text('Quitar foto'));
  await tester.pumpAndSettle();
  expect(find.text('Cancelar'), findsOneWidget);
  await tester.tap(find.widgetWithText(TextButton, 'Quitar foto'));
  await tester.pumpAndSettle();
}

Future<void> _tapPhoto(
  WidgetTester tester,
  String key,
  double x,
  double y,
) async {
  final target = find.byKey(Key(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  final size = tester.getSize(target),
      left = (size.width - size.height * 560 / 400) / 2;
  await tester.tapAt(
    tester.getTopLeft(target) +
        Offset(left + x * size.height / 400, y * size.height / 400),
  );
  await tester.pumpAndSettle();
}
