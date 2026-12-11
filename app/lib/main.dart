import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'data/local_store.dart';
import 'domain/inventory.dart';
import 'domain/measurement.dart';

void main() => runApp(const MainApp());

class MainApp extends StatelessWidget {
  const MainApp({super.key, this.store, this.pickImage});

  final LocalStore? store;
  final Future<XFile?> Function(ImageSource)? pickImage;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Mudanza',
    home: _InventoryPage(
      store: store ?? LocalStore(),
      pickImage:
          pickImage ??
          (source) => ImagePicker().pickImage(
            source: source,
            maxWidth: 2048,
            maxHeight: 2048,
            imageQuality: 85,
          ),
    ),
  );
}

class _InventoryPage extends StatefulWidget {
  const _InventoryPage({required this.store, required this.pickImage});

  final LocalStore store;
  final Future<XFile?> Function(ImageSource) pickImage;

  @override
  State<_InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<_InventoryPage> {
  List<FurnitureItem> _items = [];
  ReferenceKind _reference = ReferenceKind.a4;
  bool _loading = true;
  bool _deleting = false;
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
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo cargar el inventario local.';
        _loading = false;
      });
    }
  }

  Future<void> _saveItem(FurnitureItem item) async {
    final next = List<FurnitureItem>.of(_items);
    final index = next.indexWhere((candidate) => candidate.id == item.id);
    final oldPath = index == -1 ? null : next[index].imagePath;
    if (index == -1) {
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
        if (!mounted) return;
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

  Future<void> _saveReference(ReferenceKind reference) async {
    await widget.store.saveReference(reference);
    if (!mounted) return;
    setState(() => _reference = reference);
  }

  void _edit([FurnitureItem? item]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ItemEditor(
          item: item,
          onSave: _saveItem,
          reference: _reference,
          onReferenceChanged: _saveReference,
          store: widget.store,
          pickImage: widget.pickImage,
        ),
      ),
    );
  }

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
      final path = item.imagePath;
      if (path != null && !next.any((other) => other.imagePath == path)) {
        try {
          await widget.store.deleteImage(path);
        } catch (_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Mueble eliminado; no se pudo borrar su foto local.',
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo eliminar el mueble.')),
      );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = InventorySummary.fromItems(_items);
    return Scaffold(
      appBar: AppBar(title: const Text('Mudanza · Inventario')),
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
                  ListTile(
                    title: Text(item.name),
                    subtitle: Text(
                      '${item.volumeM3 == null ? 'Faltan medidas' : '${item.volumeM3!.toStringAsFixed(2)} m³'}'
                      '${item.isEstimated && item.referenceId == null ? ' · Estimación sin referencia fotográfica; revisar' : ''}',
                    ),
                    onTap: _deleting ? null : () => _edit(item),
                    trailing: IconButton(
                      key: Key('delete-${item.id}'),
                      tooltip: 'Eliminar ${item.name}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: _deleting ? null : () => _deleteItem(item),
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

class _ItemEditor extends StatefulWidget {
  const _ItemEditor({
    this.item,
    required this.onSave,
    required this.reference,
    required this.onReferenceChanged,
    required this.store,
    required this.pickImage,
  });

  final FurnitureItem? item;
  final Future<void> Function(FurnitureItem) onSave;
  final ReferenceKind reference;
  final Future<void> Function(ReferenceKind) onReferenceChanged;
  final LocalStore store;
  final Future<XFile?> Function(ImageSource) pickImage;

  @override
  State<_ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<_ItemEditor> {
  final _name = TextEditingController();
  final _width = TextEditingController();
  final _height = TextEditingController();
  final _depth = TextEditingController();
  final _url = TextEditingController();
  String? _error;
  bool _saving = false;
  bool _estimated = false;
  bool _busyPhoto = false;
  String? _photoPath;
  Size? _decodedPhotoSize;
  ImageStream? _photoStream;
  ImageStreamListener? _photoListener;
  final _importedPhotos = <String>{};
  bool _saved = false;
  String? _referenceForItem;
  String _measureDimension = 'width';
  final _points = <Point<double>>[];
  final _unverifiedDimensions = <String>{};
  String? _measurementError;
  String? _photoWarning;
  late ReferenceKind _reference;

  @override
  void initState() {
    super.initState();
    _reference = widget.reference;
    final item = widget.item;
    if (item != null) {
      _name.text = item.name;
      _width.text = item.widthCm?.toString() ?? '';
      _height.text = item.heightCm?.toString() ?? '';
      _depth.text = item.depthCm?.toString() ?? '';
      _estimated = item.isEstimated;
      _photoPath = item.imagePath;
      _referenceForItem = item.referenceId;
      if (_photoPath == null && _referenceForItem != null) {
        _referenceForItem = null;
        _photoWarning = 'Sin foto no se puede atribuir una estimación a su referencia anterior. Revisa las medidas conservadas.';
      }
      if (_estimated && _referenceForItem == null) {
        _markUnverifiedEstimates();
        _photoWarning ??= 'Las estimaciones guardadas están sin respaldo de la foto actual. Revisa las medidas conservadas.';
      }
    }
    _observePhoto(_photoPath);
  }

  void _markUnverifiedEstimates() {
    if (!_estimated) return;
    for (final (key, controller) in [
      ('width', _width),
      ('height', _height),
      ('depth', _depth),
    ]) {
      if (controller.text.isNotEmpty) _unverifiedDimensions.add(key);
    }
  }

  void _observePhoto(String? path) {
    if (_photoStream != null && _photoListener != null) {
      _photoStream!.removeListener(_photoListener!);
    }
    _photoStream = null;
    _photoListener = null;
    _decodedPhotoSize = null;
    if (path == null) return;
    final stream = FileImage(File(path)).resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (image, _) {
        if (!mounted || _photoPath != path) return;
        setState(
          () => _decodedPhotoSize = Size(
            image.image.width.toDouble(),
            image.image.height.toDouble(),
          ),
        );
      },
      onError: (Object _, StackTrace? _) {
        if (!mounted || _photoPath != path) return;
        setState(() => _decodedPhotoSize = null);
      },
    );
    _photoStream = stream;
    _photoListener = listener;
    stream.addListener(listener);
  }

  @override
  void dispose() {
    if (_photoStream != null && _photoListener != null) {
      _photoStream!.removeListener(_photoListener!);
    }
    for (final path in _importedPhotos) {
      if (_saved && path == _photoPath) continue;
      unawaited(widget.store.deleteImage(path).catchError((Object _) {}));
    }
    _name.dispose();
    _width.dispose();
    _height.dispose();
    _depth.dispose();
    _url.dispose();
    super.dispose();
  }

  double? _parseDimension(String text) {
    if (text.trim().isEmpty) return null;
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    if (value == null || !value.isFinite || value <= 0) {
      throw const FormatException('Las medidas deben ser números positivos.');
    }
    return value;
  }

  Future<void> _selectReference(ReferenceKind value) async {
    try {
      await widget.onReferenceChanged(value);
      if (!mounted) return;
      setState(() {
        _reference = value;
        _points.clear();
        _measurementError = null;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo guardar la referencia.');
    }
  }

  Future<void> _discardPhoto(String path) async {
    try {
      await widget.store.deleteImage(path);
    } catch (_) {
      // A failed cleanup must not produce an unhandled error after navigation.
    }
  }

  void _showPhoto(String path) {
    setState(() {
      if (_photoPath != null && _photoPath != path) {
        _markUnverifiedEstimates();
        _referenceForItem = null;
        _photoWarning = 'Las medidas se conservan, pero la foto anterior ya no las respalda. Revisa las estimaciones.';
      }
      _importedPhotos.add(path);
      _photoPath = path;
      _points.clear();
      _measurementError = null;
    });
    _observePhoto(path);
  }

  void _removePhoto() {
    setState(() {
      _markUnverifiedEstimates();
      _photoPath = null;
      _referenceForItem = null;
      _points.clear();
      _measurementError = null;
      _photoWarning = 'Las medidas se conservan, pero la foto anterior ya no las respalda. Revisa las estimaciones.';
    });
    _observePhoto(null);
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_busyPhoto) return;
    setState(() {
      _busyPhoto = true;
      _error = null;
    });
    try {
      final selected = await widget.pickImage(source);
      if (selected == null || !mounted) return;
      final path = await widget.store.saveImage(selected);
      if (!mounted) {
        await _discardPhoto(path);
        return;
      }
      _showPhoto(path);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error =
            'No se pudo importar la foto. Usa JPEG o PNG de hasta 5 MB y 16 megapíxeles.',
      );
    } finally {
      if (mounted) setState(() => _busyPhoto = false);
    }
  }

  Future<void> _downloadPhoto() async {
    if (_busyPhoto) return;
    final url = _url.text.trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      setState(
        () => _error = 'Usa una URL HTTPS pública de una imagen PNG o JPEG.',
      );
      return;
    }
    setState(() {
      _busyPhoto = true;
      _error = null;
    });
    try {
      final path = await widget.store.downloadImage(url);
      if (!mounted) {
        await _discardPhoto(path);
        return;
      }
      _showPhoto(path);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'No se pudo descargar la imagen HTTPS. Usa PNG o JPEG públicos de hasta 5 MB y 16 megapíxeles.',
      );
    } finally {
      if (mounted) setState(() => _busyPhoto = false);
    }
  }

  void _recordPoint(TapDownDetails details, Size canvasSize) {
    final photoSize = _decodedPhotoSize;
    if (photoSize == null) {
      setState(() {
        _points.clear();
        _measurementError = 'No se pudo cargar la foto para medir. Importa otra o escribe la medida manualmente.';
      });
      return;
    }
    final offset = details.localPosition;
    final imageSize = applyBoxFit(
      BoxFit.contain,
      photoSize,
      canvasSize,
    ).destination;
    final left = (canvasSize.width - imageSize.width) / 2;
    final top = (canvasSize.height - imageSize.height) / 2;
    if (offset.dx < left ||
        offset.dx > left + imageSize.width ||
        offset.dy < top ||
        offset.dy > top + imageSize.height) {
      setState(() {
        _points.clear();
        _measurementError =
            'Toca dentro de la foto visible, no en sus márgenes.';
      });
      return;
    }
    setState(() {
      if (_points.length == 4) _points.clear();
      _measurementError = null;
      _points.add(Point(offset.dx, offset.dy));
      if (_points.length != 4) return;
      final estimate = estimateVisibleSegmentCm(
        referenceA: _points[0],
        referenceB: _points[1],
        objectA: _points[2],
        objectB: _points[3],
        referenceLengthCm: _reference.defaultReferenceLengthCm,
      );
      if (estimate == null) {
        _points.clear();
        _measurementError = 'No hay escala válida. Reintenta separando los puntos de la referencia y el tramo visible, o escribe la medida manualmente.';
        return;
      }
      final field = switch (_measureDimension) {
        'height' => _height,
        'depth' => _depth,
        _ => _width,
      };
      field.text = estimate.toStringAsFixed(1);
      _estimated = true;
      _unverifiedDimensions.remove(_measureDimension);
      _referenceForItem = _unverifiedDimensions.isEmpty
          ? _reference.name
          : null;
    });
  }

  Future<void> _save() async {
    if (_saving || _busyPhoto) return;
    try {
      final name = _name.text.trim();
      if (name.isEmpty) throw const FormatException('Escribe un nombre.');
      final item = FurnitureItem(
        id: widget.item?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: name,
        widthCm: _parseDimension(_width.text),
        heightCm: _parseDimension(_height.text),
        depthCm: _parseDimension(_depth.text),
        imagePath: _photoPath,
        isEstimated: _estimated,
        referenceId: _referenceForItem,
      );
      setState(() {
        _saving = true;
        _error = null;
      });
      await widget.onSave(item);
      if (!mounted) return;
      _saved = true;
      setState(() => _saving = false);
      Navigator.of(context).pop();
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'No se pudo guardar el mueble. Inténtalo de nuevo.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.item == null ? 'Nuevo mueble' : 'Editar mueble'),
      ),
      body: AbsorbPointer(
        absorbing: _saving,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              key: const Key('name'),
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
            for (final (key, controller, label) in [
              ('width', _width, 'Ancho (cm)'),
              ('height', _height, 'Alto (cm)'),
              ('depth', _depth, 'Fondo (cm)'),
            ])
              TextField(
                key: Key(key),
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(labelText: label),
              ),
            if (_photoWarning != null) Text(_photoWarning!),
            SwitchListTile(
              key: const Key('estimated'),
              title: const Text('Medidas estimadas'),
              subtitle: const Text(
                'Incluye las medidas estimadas en el volumen conocido.',
              ),
              value: _estimated,
              onChanged: (value) => setState(() => _estimated = value),
            ),
            const Text('Referencia para la foto'),
            DropdownButton<ReferenceKind>(
              key: const Key('reference'),
              isExpanded: true,
              value: _reference,
              items: [
                for (final reference in ReferenceKind.values)
                  DropdownMenuItem(
                    value: reference,
                    child: Text(reference.label),
                  ),
              ],
              onChanged: (value) {
                if (value != null) _selectReference(value);
              },
            ),
            const Text(
              'Tapa los datos personales antes de fotografiar una referencia.',
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busyPhoto
                      ? null
                      : () => _pickPhoto(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Cámara'),
                ),
                OutlinedButton.icon(
                  onPressed: _busyPhoto
                      ? null
                      : () => _pickPhoto(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Galería'),
                ),
              ],
            ),
            if (_busyPhoto) const LinearProgressIndicator(),
            TextField(
              key: const Key('image-url'),
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'URL HTTPS de imagen PNG/JPEG',
              ),
            ),
            Text(
              'La descarga contacta al servidor de la URL; la copia queda en el dispositivo.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            OutlinedButton(
              onPressed: _busyPhoto ? null : _downloadPhoto,
              child: const Text('Importar URL'),
            ),
            if (_photoPath != null) ...[
              const Text(
                'Medición asistida: marca 2 extremos de la referencia y después 2 del tramo visible del mueble.',
              ),
              const Text(
                'La referencia y el tramo deben estar en el mismo plano. La escala no corrige perspectiva ni calcula 3D automáticamente.',
              ),
              DropdownButton<String>(
                key: const Key('measure-dimension'),
                value: _measureDimension,
                items: const [
                  DropdownMenuItem(
                    value: 'width',
                    child: Text('Estimar ancho'),
                  ),
                  DropdownMenuItem(
                    value: 'height',
                    child: Text('Estimar alto'),
                  ),
                  DropdownMenuItem(
                    value: 'depth',
                    child: Text('Estimar fondo'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _measureDimension = value;
                      _points.clear();
                      _measurementError = null;
                    });
                  }
                },
              ),
              if (_measureDimension == 'depth')
                const Text(
                  'Estimar fondo solo mide un tramo visible en el mismo plano que la referencia; no calcula el fondo oculto ni la profundidad 3D.',
                ),
              Text(
                'Punto ${_points.length < 4 ? _points.length + 1 : 4}/4: ${_points.length < 2 ? 'referencia' : 'mueble'}',
              ),
              SizedBox(
                width: double.infinity,
                height: 280,
                child: LayoutBuilder(
                  builder: (context, constraints) => GestureDetector(
                    key: const Key('measurement-photo'),
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) =>
                        _recordPoint(details, constraints.biggest),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.file(
                          File(_photoPath!),
                          key: const Key('photo-preview'),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Center(
                            child: Text('No se pudo mostrar la foto local.'),
                          ),
                        ),
                        for (final (index, point) in _points.indexed)
                          Positioned(
                            left: point.x - 9,
                            top: point.y - 9,
                            child: IgnorePointer(
                              child: CircleAvatar(
                                radius: 9,
                                child: Text(
                                  '${index + 1}',
                                  style: const TextStyle(fontSize: 10),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_measurementError != null) Text(_measurementError!),
              TextButton(
                onPressed: () => setState(() {
                  _points.clear();
                  _measurementError = null;
                }),
                child: const Text('Reiniciar puntos'),
              ),
              OutlinedButton(
                onPressed: _removePhoto,
                child: const Text('Quitar foto'),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) Text(_error!),
              if (_saving) const LinearProgressIndicator(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving || _busyPhoto ? null : _save,
                  child: const Text('Guardar mueble'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
