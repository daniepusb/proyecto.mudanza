import 'package:material_ui/material_ui.dart';

void showMudanzaHelp(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Cómo medir'),
    content: const SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Puedes introducir las tres medidas manualmente, incluso sin foto.',
          ),
          SizedBox(height: 12),
          Text(
            'Con una foto, calibra una referencia visible y marca dos extremos por eje. Confirma que el tramo está en el mismo plano de la referencia. Otras caras y el fondo oculto no se deducen de la imagen.',
          ),
          SizedBox(height: 12),
          Text(
            'Una estimación no es una medida física validada. Si falta un eje, no hay volumen del mueble: el total es parcial y el camión no es una recomendación definitiva. El volumen tampoco garantiza cabida.',
          ),
          SizedBox(height: 12),
          Text(
            'Cubre números y datos personales antes de fotografiar una tarjeta o DNI. Solo usamos su tamaño; lo visible queda en la foto local guardada.',
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Entendido'),
      ),
    ],
  ),
);

Widget helpButton(BuildContext context) => IconButton(
  icon: const Icon(Icons.help_outline),
  tooltip: 'Ayuda',
  onPressed: () => showMudanzaHelp(context),
);
