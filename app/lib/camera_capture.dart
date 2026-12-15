import 'package:camera/camera.dart' as camera;
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'help.dart';

/// The session boundary keeps camera hardware out of widget tests.
abstract class CameraSession {
  Future<void> initialize();
  Widget preview();
  double get aspectRatio;
  Future<void> setTorch(bool on);
  Future<XFile> capture();
  Future<void> dispose();
}

class PluginCameraSession implements CameraSession {
  camera.CameraController? _controller;

  @override
  Future<void> initialize() async {
    final cameras = await camera.availableCameras();
    if (cameras.isEmpty) throw StateError('No camera available');
    final lens = cameras.where(
      (c) => c.lensDirection == camera.CameraLensDirection.back,
    );
    _controller = camera.CameraController(
      lens.isEmpty ? cameras.first : lens.first,
      camera.ResolutionPreset.high,
      enableAudio: false,
    );
    await _controller!.initialize();
    await _controller!.setFlashMode(camera.FlashMode.off);
  }

  @override
  double get aspectRatio {
    final value = _controller!.value.aspectRatio;
    return value > 1 ? 1 / value : value;
  }

  @override
  Widget preview() => camera.CameraPreview(_controller!);

  @override
  Future<void> setTorch(bool on) => _controller!.setFlashMode(
    on ? camera.FlashMode.torch : camera.FlashMode.off,
  );

  @override
  Future<XFile> capture() => _controller!.takePicture();

  @override
  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }
}

/// One-shot camera. The grid is a composited overlay, never written to the JPEG.
class CameraCapturePage extends StatefulWidget {
  const CameraCapturePage({
    super.key,
    required this.createSession,
    required this.pickGallery,
  });
  final CameraSession Function() createSession;
  final Future<XFile?> Function() pickGallery;

  @override
  State<CameraCapturePage> createState() => _CameraCapturePageState();
}

class _CameraCapturePageState extends State<CameraCapturePage>
    with WidgetsBindingObserver {
  CameraSession? session;
  bool grid = true, torch = false, torchSupported = true, busy = false;
  String? error;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    start();
  }

  Future<void> start() async {
    final id = ++generation;
    final candidate = widget.createSession();
    try {
      await candidate.initialize();
      if (!mounted || generation != id) {
        await candidate.dispose();
        return;
      }
      setState(() {
        session = candidate;
        error = null;
        torch = false;
        torchSupported = true;
      });
    } catch (_) {
      await candidate.dispose();
      if (mounted && generation == id) {
        setState(
          () => error = 'Cámara no disponible o sin permiso. Puedes elegir una foto de la galería.',
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      ++generation;
      final old = session;
      session = null;
      torch = false;
      old?.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed && session == null && !busy) {
      start();
    }
  }

  Future<void> toggleTorch() async {
    final current = session;
    if (current == null || busy) return;
    try {
      await current.setTorch(!torch);
      if (mounted && session == current) {
        setState(() {
          torch = !torch;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          torchSupported = false;
          error = 'La linterna no está disponible en esta cámara.';
        });
      }
    }
  }

  Future<void> take() async {
    final current = session;
    if (current == null || busy) return;
    setState(() => busy = true);
    try {
      final image = await current.capture();
      if (mounted && session == current) Navigator.pop(context, image);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'No se pudo tomar la foto. Inténtalo otra vez o abre la galería.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> gallery() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final image = await widget.pickGallery();
      if (mounted && image != null) Navigator.pop(context, image);
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo abrir la galería.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    ++generation;
    WidgetsBinding.instance.removeObserver(this);
    session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Cámara'), actions: [helpButton(context)]),
    body: Column(
      children: [
        Expanded(
          child: Center(
            child: session == null
                ? Text(error ?? 'Abriendo cámara…')
                : AspectRatio(
                    aspectRatio: session!.aspectRatio,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        session!.preview(),
                        if (grid)
                          const IgnorePointer(
                            child: CustomPaint(
                              key: Key('camera-grid'),
                              painter: _ThirdsGrid(),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
        if (error != null && session != null)
          Padding(padding: const EdgeInsets.all(16), child: Text(error!)),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          children: [
            IconButton(
              key: const Key('grid-toggle'),
              tooltip: grid ? 'Ocultar cuadrícula' : 'Mostrar cuadrícula',
              onPressed: () => setState(() => grid = !grid),
              icon: const Icon(Icons.grid_on),
            ),
            IconButton(
              key: const Key('torch-toggle'),
              tooltip: !torchSupported
                  ? 'Linterna no disponible'
                  : torch
                  ? 'Apagar linterna'
                  : 'Encender linterna',
              onPressed: session == null || busy || !torchSupported
                  ? null
                  : toggleTorch,
              icon: Icon(torch ? Icons.flashlight_on : Icons.flashlight_off),
            ),
            IconButton(
              key: const Key('capture'),
              tooltip: 'Tomar foto',
              onPressed: session == null || busy ? null : take,
              icon: const Icon(Icons.camera_alt),
            ),
          ],
        ),
        TextButton(
          onPressed: busy ? null : gallery,
          child: const Text('Usar galería'),
        ),
        const SizedBox(height: 16),
      ],
    ),
  );
}

class _ThirdsGrid extends CustomPainter {
  const _ThirdsGrid();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xbfffffff)
      ..strokeWidth = 1;
    for (final n in [1, 2]) {
      canvas.drawLine(
        Offset(size.width * n / 3, 0),
        Offset(size.width * n / 3, size.height),
        paint,
      );
      canvas.drawLine(
        Offset(0, size.height * n / 3),
        Offset(size.width, size.height * n / 3),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ThirdsGrid oldDelegate) => false;
}
