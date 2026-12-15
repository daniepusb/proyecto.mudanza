import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'camera_capture.dart';
export 'camera_capture.dart' show CameraSession;
import 'help.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'data/local_store.dart';
import 'data/photo_analysis.dart';
import 'domain/calibration.dart';
import 'domain/inventory.dart';
import 'domain/measurement.dart';

typedef CameraCapture = Future<XFile?> Function(BuildContext context);

void main() => runApp(const MainApp());

class MainApp extends StatefulWidget {
  const MainApp({
    super.key,
    this.store,
    this.pickImage,
    this.analyzePhoto,
    this.capturePhoto,
    this.cameraFactory,
  });
  final LocalStore? store;
  final Future<XFile?> Function(ImageSource)? pickImage;
  final Future<PlaneProposal?> Function(String, ReferenceKind)? analyzePhoto;
  final CameraCapture? capturePhoto;
  final CameraSession Function()? cameraFactory;
  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  late final LocalStore store;
  ThemeMode mode = ThemeMode.system;
  @override
  void initState() {
    super.initState();
    store = widget.store ?? LocalStore();
    loadTheme();
  }

  Future<void> loadTheme() async {
    try {
      final pref = (await SharedPreferences.getInstance()).getString(
        'theme_mode',
      );
      if (mounted) {
        setState(
          () => mode = ThemeMode.values.firstWhere(
            (candidate) => candidate.name == pref,
            orElse: () => ThemeMode.system,
          ),
        );
      }
    } catch (_) {
      /* A missing preference must not block local inventory. */
    }
  }

  Future<void> changeTheme(ThemeMode value) async {
    setState(() => mode = value);
    try {
      await (await SharedPreferences.getInstance()).setString(
        'theme_mode',
        value.name,
      );
    } catch (_) {
      /* Keep the current selection even if settings cannot be saved. */
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Mudanza',
    themeMode: mode,
    theme: ThemeData(
      colorScheme: const ColorScheme.light(
        primary: Color(0xff006b61),
        onPrimary: Color(0xffffffff),
        primaryContainer: Color(0xffdbf4f0),
        onPrimaryContainer: Color(0xff064942),
        surface: Color(0xffffffff),
        onSurface: Color(0xff17252c),
        error: Color(0xffaa3038),
      ),
      scaffoldBackgroundColor: const Color(0xfff5f7f9),
      cardColor: const Color(0xffffffff),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(fontSize: 16),
        bodyMedium: TextStyle(fontSize: 16),
      ),
    ),
    darkTheme: ThemeData(
      colorScheme: const ColorScheme.dark(
        primary: Color(0xff63e0d0),
        onPrimary: Color(0xff082d29),
        primaryContainer: Color(0xff15453e),
        onPrimaryContainer: Color(0xffb9faec),
        surface: Color(0xff1a272e),
        onSurface: Color(0xfff3f7f9),
        error: Color(0xffffacb0),
      ),
      scaffoldBackgroundColor: const Color(0xff10181d),
      cardColor: const Color(0xff1a272e),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(fontSize: 16),
        bodyMedium: TextStyle(fontSize: 16),
      ),
    ),
    home: _InventoryPage(
      store: store,
      pickImage:
          widget.pickImage ??
          (source) => ImagePicker().pickImage(
            source: source,
            maxWidth: 2048,
            maxHeight: 2048,
            imageQuality: 85,
          ),
      analyzePhoto: widget.analyzePhoto ?? analyzeLocalPhoto,
      capturePhoto: widget.capturePhoto,
      cameraFactory: widget.cameraFactory ?? () => PluginCameraSession(),
      onTheme: changeTheme,
    ),
  );
}

class _InventoryPage extends StatefulWidget {
  const _InventoryPage({
    required this.store,
    required this.pickImage,
    required this.analyzePhoto,
    required this.capturePhoto,
    required this.cameraFactory,
    required this.onTheme,
  });
  final LocalStore store;
  final Future<XFile?> Function(ImageSource) pickImage;
  final Future<PlaneProposal?> Function(String, ReferenceKind) analyzePhoto;
  final CameraCapture? capturePhoto;
  final CameraSession Function() cameraFactory;
  final Future<void> Function(ThemeMode) onTheme;
  @override
  State<_InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<_InventoryPage> {
  List<FurnitureItem> _items = [];
  ReferenceKind _reference = ReferenceKind.a4;
  bool _loading = true, _deleting = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.store.loadItems();
      final reference = await widget.store.loadReference();
      if (!mounted) return;
      setState(() {
        _items = items;
        _reference = reference;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'No se pudo cargar el inventario local.';
        });
      }
    }
  }

  Future<void> _saveItem(FurnitureItem item) async {
    final next = List<FurnitureItem>.of(_items);
    final index = next.indexWhere((candidate) => candidate.id == item.id);
    final oldPath = index < 0 ? null : next[index].imagePath;
    if (index < 0) {
      next.add(item);
    } else {
      next[index] = item;
    }
    await widget.store.saveItems(next);
    if (!mounted) return;
    setState(() => _items = next);
    if (oldPath != null &&
        oldPath != item.imagePath &&
        !next.any((other) => other.imagePath == oldPath)) {
      try {
        await widget.store.deleteImage(oldPath);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Mueble guardado; no se pudo borrar su foto anterior.',
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _saveReference(ReferenceKind kind) async {
    await widget.store.saveReference(kind);
    if (mounted) setState(() => _reference = kind);
  }

  void _edit([FurnitureItem? item]) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _ItemFlow(
        item: item,
        onSave: _saveItem,
        store: widget.store,
        reference: _reference,
        onReferenceChanged: _saveReference,
        pickImage: widget.pickImage,
        analyzePhoto: widget.analyzePhoto,
        capturePhoto: widget.capturePhoto,
        cameraFactory: widget.cameraFactory,
      ),
    ),
  );
  Future<void> _deleteItem(FurnitureItem item) async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar mueble'),
        content: Text('¿Eliminar ${item.name} del inventario?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _deleting = true);
    final next = _items.where((candidate) => candidate.id != item.id).toList();
    try {
      await widget.store.saveItems(next);
      if (!mounted) return;
      setState(() => _items = next);
      if (item.imagePath != null &&
          !next.any((other) => other.imagePath == item.imagePath)) {
        try {
          await widget.store.deleteImage(item.imagePath!);
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Mueble eliminado; no se pudo borrar su foto local.',
                ),
              ),
            );
          }
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo eliminar el mueble.')),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _chooseTheme() async {
    final chosen = await showDialog<ThemeMode>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Apariencia'),
        children: [
          for (final (mode, label) in [
            (ThemeMode.system, 'Sistema'),
            (ThemeMode.light, 'Claro'),
            (ThemeMode.dark, 'Oscuro'),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, mode),
              child: Text(label),
            ),
        ],
      ),
    );
    if (chosen != null && mounted) await widget.onTheme(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final summary = InventorySummary.fromItems(_items);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi mudanza'),
        actions: [
          IconButton(
            icon: const Icon(Icons.palette_outlined),
            tooltip: 'Tema',
            onPressed: _chooseTheme,
          ),
          helpButton(context),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  TextButton(onPressed: _load, child: const Text('Reintentar')),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total conocido: ${summary.knownVolumeM3.toStringAsFixed(2)} m³',
                        ),
                        if (summary.estimatedCount > 0)
                          Text(
                            '${summary.estimatedCount} estimado${summary.estimatedCount == 1 ? '' : 's'} en el total conocido.',
                          ),
                        if (!summary.isComplete)
                          Text(
                            'Total parcial: ${summary.missingCount} mueble sin medidas; falta volumen por sumar.',
                          ),
                      ],
                    ),
                  ),
                ),
                for (final (truck, capacity) in [
                  ('C1', 10.0),
                  ('C2', 12.0),
                  ('C3', 20.0),
                ])
                  Text(
                    '$truck · ${capacity.toInt()} m³: ${summary.knownVolumeM3 > capacity
                        ? 'superado por volumen conocido'
                        : summary.isComplete
                        ? 'dentro por volumen'
                        : 'no concluyente (total parcial)'}',
                  ),
                const Text(
                  'Comparación orientativa de volumen: no garantiza que los muebles quepan físicamente.',
                ),
                if (summary.recommendedTruck != null)
                  Text(
                    'Camión recomendado solo por volumen: ${summary.recommendedTruck}',
                  ),
                for (final item in _items)
                  Card(
                    child: ListTile(
                      leading: item.imagePath == null
                          ? const Icon(Icons.chair_alt_outlined, size: 48)
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(
                                File(item.imagePath!),
                                key: Key('inventory-photo-${item.id}'),
                                width: 56,
                                height: 56,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.broken_image_outlined,
                                  size: 48,
                                ),
                              ),
                            ),
                      title: Text(item.name),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.volumeM3 == null
                                ? 'Faltan medidas'
                                : '${item.volumeM3!.toStringAsFixed(2)} m³',
                          ),
                          if (item.isEstimated && item.referenceId == null)
                            const Text(
                              'Estimación sin referencia fotográfica; revisar',
                            ),
                          for (final (key, label, value) in [
                            ('width', 'Ancho', item.widthCm),
                            ('height', 'Alto', item.heightCm),
                            ('depth', 'Fondo', item.depthCm),
                          ])
                            Row(
                              children: [
                                Icon(switch (item.axes[key]?.source) {
                                  AxisSource.manual =>
                                    Icons.check_circle_outline,
                                  AxisSource.review =>
                                    Icons.warning_amber_outlined,
                                  AxisSource.assisted || AxisSource.automatic =>
                                    Icons.photo_size_select_large,
                                  _ => Icons.help_outline,
                                }, size: 16),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '$label: ${value == null ? 'Sin medida' : '${value.toStringAsFixed(1)} cm · ${switch (item.axes[key]?.source) {
                                            AxisSource.manual => 'Manual',
                                            AxisSource.review => 'Revisar',
                                            AxisSource.assisted || AxisSource.automatic => 'Estimado',
                                            _ => 'Origen sin verificar',
                                          }}'}',
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      onTap: _deleting ? null : () => _edit(item),
                      trailing: IconButton(
                        key: Key('delete-${item.id}'),
                        tooltip: 'Eliminar ${item.name}',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: _deleting ? null : () => _deleteItem(item),
                      ),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: _deleting ? null : () => _edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Añadir mueble'),
                ),
              ],
            ),
    );
  }
}

class _Draft extends ChangeNotifier {
  _Draft(FurnitureItem? item, this.reference) : original = item {
    name.text = item?.name ?? '';
    for (final (key, controller, value) in [
      ('width', width, item?.widthCm),
      ('height', height, item?.heightCm),
      ('depth', depth, item?.depthCm),
    ]) {
      controller.text = value?.toString() ?? '';
      if (item != null) axes[key] = item.axes[key]!;
    }
    photo = item?.imagePath;
    referenceId = photo == null ? null : item?.referenceId;
    if (referenceId != null) {
      reference = ReferenceKind.values.firstWhere(
        (kind) => kind.name == referenceId,
        orElse: () => reference,
      );
    }
    estimated = item?.isEstimated ?? false;
    final savedCalibration = item?.photoCalibration;
    if (photo != null && savedCalibration != null) {
      final restored = savedCalibration.restore(photo!);
      if (restored != null) {
        calibration = restored;
        photoCalibration = savedCalibration;
        reference = savedCalibration.kind;
        referencePoints.addAll(savedCalibration.points);
        firstEdgeLong = savedCalibration.firstEdgeLong;
        imageWidth = savedCalibration.width;
        imageHeight = savedCalibration.height;
      }
    }
    if (photo == null && estimated) invalidatePhotoAxes();
  }
  final FurnitureItem? original;
  final name = TextEditingController();
  final width = TextEditingController(),
      height = TextEditingController(),
      depth = TextEditingController();
  final Map<String, AxisInfo> axes = {};
  ReferenceKind reference;
  String? photo, referenceId, warning, error;
  bool estimated = false,
      saving = false,
      busyPhoto = false,
      saved = false,
      allowExit = false,
      dirty = false;
  final imported = <String>{};
  PhotoCalibration? calibration;
  SavedPhotoCalibration? photoCalibration;
  final referencePoints = <Point<double>>[];
  final Map<String, List<Point<double>>> axisPoints = {
    'width': [],
    'height': [],
    'depth': [],
  };
  int? imageWidth, imageHeight;
  PlaneProposal? proposal;
  bool firstEdgeLong = true;
  bool detecting = false;
  String axis = 'width';
  void changed() {
    dirty = true;
    notifyListeners();
  }

  void refresh() => notifyListeners();
  TextEditingController field(String key) => switch (key) {
    'height' => height,
    'depth' => depth,
    _ => width,
  };
  void invalidatePhotoAxes() {
    for (final key in ['width', 'height', 'depth']) {
      final info = axes[key];
      if (info?.source == AxisSource.assisted ||
          info?.source == AxisSource.automatic ||
          (info == null && estimated && field(key).text.isNotEmpty)) {
        axes[key] = const AxisInfo(AxisSource.review);
      }
    }
    referenceId = null;
    warning = 'Las medidas se conservan, pero la foto anterior ya no las respalda. Revisa las estimaciones.';
  }

  void setManual(String key) {
    axes[key] = field(key).text.trim().isEmpty
        ? const AxisInfo(AxisSource.missing)
        : const AxisInfo(AxisSource.manual);
    if (!axes.values.any(
      (info) =>
          info.source == AxisSource.assisted ||
          info.source == AxisSource.automatic ||
          info.source == AxisSource.review ||
          info.source == AxisSource.legacy,
    )) {
      referenceId = null;
      estimated = false;
    }
    changed();
  }

  double? parse(String value) {
    if (value.trim().isEmpty) return null;
    final parsed = double.tryParse(value.trim().replaceAll(',', '.'));
    if (parsed == null || !parsed.isFinite || parsed <= 0) {
      throw const FormatException('Las medidas deben ser números positivos.');
    }
    return parsed;
  }

  FurnitureItem toItem() {
    if (name.text.trim().isEmpty) {
      throw const FormatException('Escribe un nombre.');
    }
    return FurnitureItem(
      id: original?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.text.trim(),
      widthCm: parse(width.text),
      heightCm: parse(height.text),
      depthCm: parse(depth.text),
      imagePath: photo,
      photoCalibration: photoCalibration,
      isEstimated: estimated,
      referenceId: referenceId,
      axes: axes,
    );
  }

  @override
  void dispose() {
    name.dispose();
    width.dispose();
    height.dispose();
    depth.dispose();
    super.dispose();
  }
}

class _ItemFlow extends StatefulWidget {
  const _ItemFlow({
    this.item,
    required this.onSave,
    required this.store,
    required this.reference,
    required this.onReferenceChanged,
    required this.pickImage,
    required this.analyzePhoto,
    required this.capturePhoto,
    required this.cameraFactory,
  });
  final FurnitureItem? item;
  final Future<void> Function(FurnitureItem) onSave;
  final LocalStore store;
  final ReferenceKind reference;
  final Future<void> Function(ReferenceKind) onReferenceChanged;
  final Future<XFile?> Function(ImageSource) pickImage;
  final Future<PlaneProposal?> Function(String, ReferenceKind) analyzePhoto;
  final CameraCapture? capturePhoto;
  final CameraSession Function() cameraFactory;
  @override
  State<_ItemFlow> createState() => _ItemFlowState();
}

class _ItemFlowState extends State<_ItemFlow> {
  late final _Draft draft;
  @override
  void initState() {
    super.initState();
    draft = _Draft(widget.item, widget.reference);
  }

  @override
  void dispose() {
    for (final path in draft.imported) {
      if (draft.saved && path == draft.photo) continue;
      unawaited(widget.store.deleteImage(path).catchError((Object _) {}));
    }
    draft.dispose();
    super.dispose();
  }

  void next(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));
  void review() => next(_ReviewPage(draft: draft, onSave: _saveDraft));
  void reference() => next(
    _ReferencePage(
      draft: draft,
      analyze: widget.analyzePhoto,
      onReferenceChanged: widget.onReferenceChanged,
      next: next,
      review: review,
    ),
  );
  Future<void> _pickPhoto(ImageSource source) async {
    if (draft.busyPhoto || draft.saving) return;
    if (draft.photo != null) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Reemplazar foto'),
          content: const Text(
            'La calibración y las medidas derivadas de la foto anterior quedarán por revisar. Las medidas manuales se conservan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reemplazar'),
            ),
          ],
        ),
      );
      if (!mounted || proceed != true) return;
    }
    draft.busyPhoto = true;
    draft.error = null;
    draft.refresh();
    try {
      final selected = source == ImageSource.camera
          ? widget.capturePhoto != null
                ? await widget.capturePhoto!(context)
                : await Navigator.of(context).push<XFile>(
                    MaterialPageRoute(
                      builder: (_) => CameraCapturePage(
                        createSession: widget.cameraFactory,
                        pickGallery: () =>
                            widget.pickImage(ImageSource.gallery),
                      ),
                    ),
                  )
          : await widget.pickImage(ImageSource.gallery);
      if (selected == null || !mounted) return;
      final path = await widget.store.saveImage(selected);
      if (!mounted) {
        await widget.store.deleteImage(path);
        return;
      }
      if (path != draft.photo && draft.photo != null) {
        draft.invalidatePhotoAxes();
      }
      draft.imported.add(path);
      draft.photo = path;
      draft.calibration = null;
      draft.photoCalibration = null;
      draft.referencePoints.clear();
      for (final points in draft.axisPoints.values) {
        points.clear();
      }
      draft.imageWidth = null;
      draft.imageHeight = null;
      draft.proposal = null;
      draft.changed();
    } catch (_) {
      if (mounted) draft.error = 'No se pudo importar la foto. Usa JPEG o PNG de hasta 5 MB y 16 megapíxeles.';
    } finally {
      if (mounted) {
        draft.busyPhoto = false;
        draft.refresh();
      }
    }
  }

  Future<void> _removePhoto() async {
    if (draft.photo == null) return;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Quitar foto'),
        content: const Text('Las cotas fotográficas se marcarán para revisar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Quitar foto'),
          ),
        ],
      ),
    );
    if (!mounted || proceed != true) return;
    draft.invalidatePhotoAxes();
    draft.photo = null;
    draft.calibration = null;
    draft.photoCalibration = null;
    draft.referencePoints.clear();
    draft.proposal = null;
    for (final points in draft.axisPoints.values) {
      points.clear();
    }
    draft.changed();
  }

  Future<void> _saveDraft() async {
    await widget.onSave(draft.toItem());
    if (!mounted) return;
    draft.saved = true;
    draft.allowExit = true;
    draft.refresh();
    final root = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == root);
    Navigator.of(context).pop();
  }

  Future<void> _exit() async {
    if (draft.saving || draft.busyPhoto) return;
    if (draft.dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Descartar cambios'),
          content: const Text('¿Salir sin guardar este mueble?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Seguir editando'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Descartar'),
            ),
          ],
        ),
      );
      if (!mounted || discard != true) return;
    }
    draft.allowExit = true;
    draft.refresh();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: draft,
    builder: (context, _) => PopScope(
      canPop: draft.allowExit,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_exit());
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Datos y fuente'),
          actions: [helpButton(context)],
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Atrás',
            onPressed: _exit,
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.item == null ? 'Nuevo mueble' : 'Editar mueble',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            TextField(
              key: const Key('name'),
              controller: draft.name,
              decoration: const InputDecoration(labelText: 'Nombre'),
              onChanged: (_) => draft.changed(),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => next(_ManualPage(draft: draft, review: review)),
              child: const Text('Medidas manuales'),
            ),
            const SizedBox(height: 16),
            const Text(
              'Una foto activa por mueble. Cubre datos personales antes de fotografiar una tarjeta o DNI; lo visible permanecerá en la copia guardada.',
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: draft.busyPhoto
                      ? null
                      : () => _pickPhoto(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Cámara'),
                ),
                OutlinedButton.icon(
                  onPressed: draft.busyPhoto
                      ? null
                      : () => _pickPhoto(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Galería'),
                ),
              ],
            ),
            if (draft.busyPhoto) const LinearProgressIndicator(),
            if (draft.error != null) Text(draft.error!),
            if (draft.warning != null) Text(draft.warning!),
            if (draft.photo != null) ...[
              OutlinedButton(
                onPressed: _removePhoto,
                child: const Text('Quitar foto'),
              ),
              Image.file(
                File(draft.photo!),
                key: const Key('photo-preview'),
                height: 240,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    const Text('No se pudo mostrar la foto local.'),
              ),
            ],
          ],
        ),
        bottomNavigationBar: draft.photo == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton(
                    onPressed: draft.busyPhoto ? null : reference,
                    child: const Text('Continuar con la foto'),
                  ),
                ),
              ),
      ),
    ),
  );
}

class _ReferencePage extends StatefulWidget {
  const _ReferencePage({
    required this.draft,
    required this.analyze,
    required this.onReferenceChanged,
    required this.next,
    required this.review,
  });
  final _Draft draft;
  final Future<PlaneProposal?> Function(String, ReferenceKind) analyze;
  final Future<void> Function(ReferenceKind) onReferenceChanged;
  final void Function(Widget) next;
  final VoidCallback review;
  @override
  State<_ReferencePage> createState() => _ReferencePageState();
}

class _ReferencePageState extends State<_ReferencePage> {
  final length = TextEditingController();
  String? error;
  ImageStream? imageStream;
  ImageStreamListener? imageListener;
  @override
  void initState() {
    super.initState();
    length.text =
        widget.draft.photoCalibration?.lengthCm?.toString() ??
        widget.draft.reference.defaultReferenceLengthCm.toString();
    final path = widget.draft.photo;
    if (path != null) {
      imageStream = FileImage(File(path)).resolve(ImageConfiguration.empty);
      imageListener = ImageStreamListener(
        (image, _) {
          if (!mounted || widget.draft.photo != path) return;
          widget.draft.imageWidth = image.image.width;
          widget.draft.imageHeight = image.image.height;
        },
        onError: (Object _, StackTrace? _) {
          if (mounted) {
            setState(() => error = 'No se pudo abrir la foto local.');
          }
        },
      );
      imageStream!.addListener(imageListener!);
    }
  }

  @override
  void dispose() {
    if (imageStream != null && imageListener != null) {
      imageStream!.removeListener(imageListener!);
    }
    length.dispose();
    super.dispose();
  }

  _Draft get draft => widget.draft;
  bool get isQuad =>
      draft.reference == ReferenceKind.a4 ||
      draft.reference == ReferenceKind.id1;
  void alterCalibration() {
    if (draft.axes.values.any(
      (axis) =>
          axis.source == AxisSource.assisted ||
          axis.source == AxisSource.automatic,
    )) {
      draft.invalidatePhotoAxes();
    }
    draft.calibration = null;
    draft.photoCalibration = null;
    draft.proposal = null;
    draft.changed();
  }

  Future<void> select(ReferenceKind kind) async {
    try {
      await widget.onReferenceChanged(kind);
      if (!mounted) return;
      draft.invalidatePhotoAxes();
      draft.reference = kind;
      draft.referencePoints.clear();
      draft.calibration = null;
      draft.photoCalibration = null;
      draft.proposal = null;
      for (final points in draft.axisPoints.values) {
        points.clear();
      }
      length.text = kind.defaultReferenceLengthCm.toString();
      setState(() => error = null);
      draft.changed();
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo guardar la referencia.');
    }
  }

  Future<void> detect() async {
    final path = draft.photo;
    if (path == null || draft.detecting) return;
    if (draft.imageWidth == null || draft.imageHeight == null) {
      setState(
        () => error = 'No se pudo abrir la foto local; intenta de nuevo o usa medidas manuales.',
      );
      return;
    }
    draft.detecting = true;
    draft.refresh();
    try {
      final proposal = await widget.analyze(path, draft.reference);
      if (!mounted || draft.photo != path) return;
      if (proposal == null) {
        setState(
          () => error = 'No se pudo reconocer la referencia. Ajusta cuatro esquinas, repite la foto o usa medidas manuales.',
        );
      } else {
        alterCalibration();
        draft.proposal = proposal;
        draft.firstEdgeLong = proposal.firstEdgeLong;
        draft.referencePoints
          ..clear()
          ..addAll(
            proposal.marker.map(
              (p) => Point(
                p.x * draft.imageWidth! / proposal.width,
                p.y * draft.imageHeight! / proposal.height,
              ),
            ),
          );
        setState(() => error = null);
        draft.changed();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'No se pudo analizar esta foto local. Puedes ajustar los puntos o usar medidas manuales.',
        );
      }
    } finally {
      if (mounted) {
        draft.detecting = false;
        draft.refresh();
      }
    }
  }

  void confirm() {
    final width = draft.imageWidth, height = draft.imageHeight;
    if (width == null || height == null) {
      setState(() => error = 'No se pudo abrir la foto local.');
      return;
    }
    final points = draft.referencePoints;
    final calibration = isQuad
        ? PhotoCalibration.quad(
            kind: draft.reference,
            width: width,
            height: height,
            corners: points,
            firstEdgeLong: draft.firstEdgeLong,
          )
        : points.length == 2
        ? PhotoCalibration.segment(
            kind: draft.reference,
            width: width,
            height: height,
            first: points[0],
            second: points[1],
            lengthCm: double.tryParse(length.text.replaceAll(',', '.')) ?? 0,
          )
        : null;
    if (calibration == null) {
      setState(
        () => error = 'Referencia no válida. Marca puntos separados y visibles dentro de la foto.',
      );
      return;
    }
    draft.calibration = calibration;
    draft.photoCalibration = SavedPhotoCalibration.create(
      imagePath: draft.photo!,
      kind: draft.reference,
      width: width,
      height: height,
      points: points,
      firstEdgeLong: draft.firstEdgeLong,
      lengthCm: isQuad
          ? null
          : double.tryParse(length.text.replaceAll(',', '.')),
    );
    draft.changed();
    widget.next(_AxesPage(draft: draft, review: widget.review));
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: draft,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Referencia'),
        actions: [helpButton(context)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Elige una referencia visible. Su tipo se recuerda; sus puntos se calibran de nuevo en cada foto. Cada tramo debe estar en el mismo plano.',
          ),
          DropdownButton<ReferenceKind>(
            key: const Key('reference'),
            isExpanded: true,
            value: draft.reference,
            items: [
              for (final kind in ReferenceKind.values)
                DropdownMenuItem(value: kind, child: Text(kind.label)),
            ],
            onChanged: (value) {
              if (value != null) select(value);
            },
          ),
          if (isQuad) ...[
            const Text(
              'Marca cuatro esquinas: superior izquierda, superior derecha, inferior derecha, inferior izquierda.',
            ),
            SwitchListTile(
              key: const Key('long-edge'),
              title: const Text('Primer lado es el largo'),
              value: draft.firstEdgeLong,
              onChanged: (value) {
                draft.firstEdgeLong = value;
                alterCalibration();
              },
            ),
            OutlinedButton(
              key: const Key('auto-detect'),
              onPressed: draft.detecting ? null : detect,
              child: const Text('Buscar contornos en esta foto'),
            ),
            if (draft.detecting) const LinearProgressIndicator(),
            if (draft.proposal != null)
              const Text(
                'Contornos propuestos, no confirmados: revisa las cuatro esquinas y el plano antes de medir.',
              ),
          ] else ...[
            const Text(
              'Marca los dos extremos de un tramo conocido y visible. La escala es aproximada: no corrige perspectiva.',
            ),
            TextField(
              key: const Key('reference-length'),
              controller: length,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Tramo visible (cm)',
              ),
              onChanged: (_) => alterCalibration(),
            ),
          ],
          Text(
            'Puntos de referencia: ${draft.referencePoints.length}/${isQuad ? 4 : 2}',
          ),
          if (draft.photo != null)
            _PhotoCanvas(
              key: const Key('reference-photo'),
              draft: draft,
              points: draft.referencePoints,
              maxPoints: isQuad ? 4 : 2,
              onPoint: (p) {
                if (draft.referencePoints.length == (isQuad ? 4 : 2)) {
                  draft.referencePoints.clear();
                }
                draft.referencePoints.add(p);
                alterCalibration();
              },
            ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: draft.referencePoints.isEmpty
                    ? null
                    : () {
                        draft.referencePoints.removeLast();
                        alterCalibration();
                      },
                child: const Text('Deshacer punto'),
              ),
              TextButton(
                onPressed: () {
                  draft.referencePoints.clear();
                  alterCalibration();
                },
                child: const Text('Reiniciar referencia'),
              ),
            ],
          ),
          const Text(
            'Cada tramo del mueble debe estar en el mismo plano que esta referencia. Una foto no revela el fondo oculto.',
          ),
          if (error != null) Text(error!),
          FilledButton(
            onPressed: confirm,
            child: Text(
              draft.photoCalibration == null
                  ? 'Confirmar referencia'
                  : 'Continuar con referencia guardada',
            ),
          ),
          TextButton(
            onPressed: widget.review,
            child: const Text('Revisar sin medir con foto'),
          ),
        ],
      ),
    ),
  );
}

class _PhotoCanvas extends StatefulWidget {
  const _PhotoCanvas({
    super.key,
    required this.draft,
    required this.points,
    required this.maxPoints,
    required this.onPoint,
  });
  final _Draft draft;
  final List<Point<double>> points;
  final int maxPoints;
  final void Function(Point<double>) onPoint;
  @override
  State<_PhotoCanvas> createState() => _PhotoCanvasState();
}

class _PhotoCanvasState extends State<_PhotoCanvas> {
  ImageStream? stream;
  ImageStreamListener? listener;
  @override
  void initState() {
    super.initState();
    observe();
  }

  @override
  void didUpdateWidget(covariant _PhotoCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.draft.photo != widget.draft.photo) observe();
  }

  void observe() {
    if (stream != null && listener != null) stream!.removeListener(listener!);
    final path = widget.draft.photo;
    if (path == null) return;
    stream = FileImage(File(path)).resolve(ImageConfiguration.empty);
    listener = ImageStreamListener((image, _) {
      if (!mounted || widget.draft.photo != path) return;
      if (widget.draft.imageWidth != image.image.width ||
          widget.draft.imageHeight != image.image.height) {
        widget.draft.imageWidth = image.image.width;
        widget.draft.imageHeight = image.image.height;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.draft.photo == path) widget.draft.refresh();
        });
      }
    }, onError: (Object _, StackTrace? _) {});
    stream!.addListener(listener!);
  }

  @override
  void dispose() {
    if (stream != null && listener != null) stream!.removeListener(listener!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 340,
    width: double.infinity,
    child: LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) {
          final w = widget.draft.imageWidth, h = widget.draft.imageHeight;
          if (w == null || h == null) return;
          final canvas = constraints.biggest;
          final destination = applyBoxFit(
            BoxFit.contain,
            Size(w.toDouble(), h.toDouble()),
            canvas,
          ).destination;
          final left = (canvas.width - destination.width) / 2;
          final top = (canvas.height - destination.height) / 2;
          final p = details.localPosition;
          if (p.dx < left ||
              p.dx > left + destination.width ||
              p.dy < top ||
              p.dy > top + destination.height) {
            return;
          }
          widget.onPoint(
            Point(
              (p.dx - left) * w / destination.width,
              (p.dy - top) * h / destination.height,
            ),
          );
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(
              File(widget.draft.photo!),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Center(
                child: Text('No se pudo mostrar la foto local.'),
              ),
            ),
            IgnorePointer(
              child: CustomPaint(
                painter: _PointsPainter(
                  widget.points,
                  widget.draft.imageWidth,
                  widget.draft.imageHeight,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PointsPainter extends CustomPainter {
  _PointsPainter(this.points, this.width, this.height);
  final List<Point<double>> points;
  final int? width, height;
  @override
  void paint(Canvas canvas, Size size) {
    if (width == null || height == null) return;
    final destination = applyBoxFit(
      BoxFit.contain,
      Size(width!.toDouble(), height!.toDouble()),
      size,
    ).destination;
    final left = (size.width - destination.width) / 2,
        top = (size.height - destination.height) / 2;
    for (final (index, p) in points.indexed) {
      final center = Offset(
        left + p.x * destination.width / width!,
        top + p.y * destination.height / height!,
      );
      canvas.drawCircle(center, 12, Paint()..color = const Color(0xff17252c));
      canvas.drawCircle(center, 8, Paint()..color = const Color(0xff63e0d0));
      final text = TextPainter(
        text: TextSpan(
          text: '${index + 1}',
          style: const TextStyle(
            color: Color(0xff082d29),
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _PointsPainter old) => true;
}

class _AxesPage extends StatefulWidget {
  const _AxesPage({required this.draft, required this.review});
  final _Draft draft;
  final VoidCallback review;
  @override
  State<_AxesPage> createState() => _AxesPageState();
}

class _AxesPageState extends State<_AxesPage> {
  final accepted = <String, bool>{};
  bool usingProposal = false;
  String? error;
  _Draft get draft => widget.draft;
  String get axisLabel => switch (draft.axis) {
    'height' => 'alto',
    'depth' => 'fondo',
    _ => 'ancho',
  };
  List<Point<double>> get points => draft.axisPoints[draft.axis]!;
  void apply() {
    if (accepted[draft.axis] != true) {
      setState(
        () => error = 'Confirma que los dos extremos son visibles y están en el mismo plano de la referencia.',
      );
      return;
    }
    if (points.length != 2 || draft.calibration == null) {
      setState(() => error = 'Marca dos extremos visibles para este eje.');
      return;
    }
    final measured = draft.calibration!.measure(points[0], points[1]);
    if (measured == null) {
      setState(
        () => error = 'Tramo no válido. Revisa los extremos o introduce el valor manualmente.',
      );
      return;
    }
    draft.field(draft.axis).text = measured.toStringAsFixed(1);
    draft.axes[draft.axis] = AxisInfo(
      usingProposal ? AxisSource.automatic : AxisSource.assisted,
      referenceId: draft.reference.name,
      planeConfirmed: true,
    );
    draft.referenceId = draft.reference.name;
    draft.estimated = true;
    setState(() => error = null);
    draft.changed();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: draft,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Dimensiones por eje'),
        actions: [helpButton(context)],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (key, label) in [
                  ('width', 'Ancho'),
                  ('height', 'Alto'),
                  ('depth', 'Fondo'),
                ])
                  ChoiceChip(
                    key: Key('axis-$key'),
                    label: Text(label),
                    selected: draft.axis == key,
                    onSelected: (_) {
                      draft.axis = key;
                      usingProposal = false;
                      setState(() => error = null);
                      draft.refresh();
                    },
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Marca dos extremos visibles para cada eje por separado. La referencia ya está calibrada.',
                ),
                if (draft.axis == 'depth')
                  const Text(
                    'Fondo: solo un tramo visible coplanar. No se infiere profundidad oculta.',
                  ),
                if (draft.axis == 'width' &&
                    draft.proposal != null &&
                    draft.imageWidth != null &&
                    draft.imageHeight != null)
                  OutlinedButton(
                    onPressed: () {
                      final proposal = draft.proposal!;
                      points
                        ..clear()
                        ..addAll(
                          proposal.face
                              .take(2)
                              .map(
                                (p) => Point(
                                  p.x * draft.imageWidth! / proposal.width,
                                  p.y * draft.imageHeight! / proposal.height,
                                ),
                              ),
                        );
                      usingProposal = true;
                      accepted[draft.axis] = false;
                      draft.changed();
                    },
                    child: const Text('Usar tramo propuesto para ancho'),
                  ),
                Text('Puntos de $axisLabel: ${points.length}/2'),
                if (draft.photo != null)
                  _PhotoCanvas(
                    key: const Key('axis-photo'),
                    draft: draft,
                    points: points,
                    maxPoints: 2,
                    onPoint: (p) {
                      if (points.length == 2) points.clear();
                      points.add(p);
                      usingProposal = false;
                      accepted[draft.axis] = false;
                      draft.changed();
                    },
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: points.isEmpty
                          ? null
                          : () {
                              points.removeLast();
                              usingProposal = false;
                              accepted[draft.axis] = false;
                              draft.changed();
                            },
                      child: const Text('Deshacer punto'),
                    ),
                    TextButton(
                      onPressed: () {
                        points.clear();
                        usingProposal = false;
                        accepted[draft.axis] = false;
                        draft.changed();
                      },
                      child: const Text('Reiniciar este eje'),
                    ),
                  ],
                ),
                CheckboxListTile(
                  key: const Key('confirm-plane'),
                  title: const Text(
                    'Confirmo que estos extremos son visibles y el tramo está en el mismo plano que la referencia.',
                  ),
                  value: accepted[draft.axis] ?? false,
                  onChanged: (value) =>
                      setState(() => accepted[draft.axis] = value ?? false),
                ),
                if (draft.calibration?.approximate == true)
                  const Text(
                    'Estimación aproximada: esta referencia de dos puntos no corrige perspectiva.',
                  ),
                if (error != null) Text(error!),
                FilledButton(
                  onPressed: apply,
                  child: const Text('Aplicar eje'),
                ),
                Text(
                  '${switch (draft.axis) {
                    'height' => draft.height.text,
                    'depth' => draft.depth.text,
                    _ => draft.width.text,
                  }}${draft.field(draft.axis).text.isEmpty ? 'Sin medida' : ' cm · Estimación, baja confianza'}',
                ),
                TextButton(
                  onPressed: () {
                    if (draft.axes[draft.axis]?.source != AxisSource.manual) {
                      draft.field(draft.axis).clear();
                      draft.axes[draft.axis] = const AxisInfo(
                        AxisSource.missing,
                      );
                    }
                    points.clear();
                    accepted[draft.axis] = false;
                    draft.changed();
                  },
                  child: const Text('No medible desde esta foto'),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: widget.review,
            child: const Text('Revisar medidas'),
          ),
        ),
      ),
    ),
  );
}

class _ManualPage extends StatelessWidget {
  const _ManualPage({required this.draft, required this.review});
  final _Draft draft;
  final VoidCallback review;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: draft,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Medidas manuales'),
        actions: [helpButton(context)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Introduce solo las cotas que conozcas. No necesitas una foto.',
          ),
          for (final (key, label) in [
            ('width', 'Ancho (cm)'),
            ('height', 'Alto (cm)'),
            ('depth', 'Fondo (cm)'),
          ])
            TextField(
              key: Key(key),
              controller: draft.field(key),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: label),
              onChanged: (_) => draft.setManual(key),
            ),
          const SizedBox(height: 24),
          FilledButton(onPressed: review, child: const Text('Revisar medidas')),
        ],
      ),
    ),
  );
}

class _ReviewPage extends StatefulWidget {
  const _ReviewPage({required this.draft, required this.onSave});
  final _Draft draft;
  final Future<void> Function() onSave;
  @override
  State<_ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<_ReviewPage> {
  Future<void> _save() async {
    if (widget.draft.saving || widget.draft.busyPhoto) return;
    try {
      widget.draft.toItem();
      widget.draft.saving = true;
      widget.draft.error = null;
      widget.draft.refresh();
      await widget.onSave();
    } on FormatException catch (error) {
      widget.draft.error = error.message;
    } catch (_) {
      widget.draft.error = 'No se pudo guardar el mueble. Inténtalo de nuevo.';
    } finally {
      if (mounted) {
        widget.draft.saving = false;
        widget.draft.refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.draft,
    builder: (context, _) {
      final draft = widget.draft;
      double? positive(String raw) {
        final value = double.tryParse(raw.trim().replaceAll(',', '.'));
        return value != null && value.isFinite && value > 0 ? value : null;
      }

      final w = positive(draft.width.text),
          h = positive(draft.height.text),
          d = positive(draft.depth.text);
      final volume = w == null || h == null || d == null
          ? null
          : w * h * d / 1000000;
      return PopScope(
        canPop: !draft.saving,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Revisar y guardar'),
            actions: [helpButton(context)],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(draft.name.text),
              Text(
                volume != null && volume.isFinite && volume > 0
                    ? 'Volumen estimado de ocupación: ${volume.toStringAsFixed(2)} m³'
                    : 'Volumen no disponible; el total del inventario será parcial.',
              ),
              for (final (key, label) in [
                ('width', 'Ancho (cm)'),
                ('height', 'Alto (cm)'),
                ('depth', 'Fondo (cm)'),
              ]) ...[
                TextField(
                  key: Key(key),
                  controller: draft.field(key),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: label),
                  onChanged: (_) => draft.setManual(key),
                ),
                Text(
                  '$label: ${switch (draft.axes[key]?.source) {
                    AxisSource.manual => 'Manual',
                    AxisSource.automatic => 'Foto automática · estimado',
                    AxisSource.assisted => 'Foto asistida · estimado',
                    AxisSource.review => 'Revisar medida',
                    AxisSource.legacy => 'Origen anterior sin verificar',
                    _ => 'Sin medida',
                  }}',
                ),
              ],
              if (draft.warning != null) Text(draft.warning!),
              if (draft.photo != null)
                Image.file(
                  File(draft.photo!),
                  height: 240,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      const Text('No se pudo mostrar la foto local.'),
                ),
              const Text(
                'Volumen solo con ancho, alto y fondo. Una estimación numérica cuenta; una cota ausente deja el total parcial.',
              ),
              if (draft.error != null) Text(draft.error!),
              if (draft.saving) const LinearProgressIndicator(),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed: draft.saving || draft.busyPhoto ? null : _save,
                child: const Text('Guardar mueble'),
              ),
            ),
          ),
        ),
      );
    },
  );
}
