import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mudanza/data/photo_analysis.dart';
import 'package:mudanza/domain/measurement.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  setUp(() async {
    final scratch = Directory(
      '${Platform.environment['HOME']}/.hermes/cache/scratch',
    );
    directory = await scratch.createTemp('mudanza-auto-test-');
  });
  tearDown(() async => directory.delete(recursive: true));

  Future<String> createPhoto({bool reference = true}) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 560, 400),
      ui.Paint()..color = const ui.Color(0xff282828),
    );
    canvas.drawRect(
      const ui.Rect.fromLTWH(40, 35, 480, 320),
      ui.Paint()..color = const ui.Color(0xff787878),
    );
    if (reference) {
      canvas.drawRect(
        const ui.Rect.fromLTWH(183, 118, 148, 105),
        ui.Paint()..color = const ui.Color(0xfff5f5f5),
      );
    }
    final image = await recorder.endRecording().toImage(560, 400);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final path = '${directory.path}/photo.png';
    await File(path).writeAsBytes(bytes!.buffer.asUint8List());
    return path;
  }

  test(
    'analyzes local PNG pixels to propose a marker and furniture face',
    () async {
      final proposal = await analyzeLocalPhoto(
        await createPhoto(),
        ReferenceKind.a4,
      );
      expect(proposal, isNotNull);
      expect(proposal!.width, 560);
      expect(proposal.height, 400);
      expect(proposal.marker, hasLength(4));
      expect(proposal.face, hasLength(4));
      expect(proposal.face.first.x, closeTo(40, 2));
      expect(proposal.marker.first.x, closeTo(183, 2));
    },
  );

  test(
    'rejects a photo with no reference rather than inventing scale',
    () async {
      expect(
        await analyzeLocalPhoto(
          await createPhoto(reference: false),
          ReferenceKind.a4,
        ),
        isNull,
      );
    },
  );

  test(
    'keeps CD on assisted route, without a false automatic estimate',
    () async {
      expect(
        await analyzeLocalPhoto(await createPhoto(), ReferenceKind.cd),
        isNull,
      );
    },
  );
}
