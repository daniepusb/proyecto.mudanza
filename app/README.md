# Mudanza — PoC Android 0.1.0

Prueba de concepto Flutter para registrar muebles, medir manualmente o estimar **un tramo visible** de una foto con una referencia física, sumar el volumen exterior conocido y compararlo con tres capacidades ficticias (C1/10 m³, C2/12 m³ y C3/20 m³). No detecta automáticamente el mueble, la referencia ni sus tres dimensiones; no reconstruye profundidad oculta. La recomendación basada solo en m³ **no garantiza cabida física** ni calcula presupuestos.

## Medición

1. Añade un mueble. Puedes escribir las tres dimensiones en centímetros sin usar fotografía.
2. Opcionalmente, toma una foto, elige una de la galería o importa una URL HTTPS pública que devuelva directamente PNG/JPEG. La cámara/galería solicitan una versión de hasta 2048 px por lado; el archivo recibido debe ocupar como máximo 5 000 000 bytes y tener hasta 16 megapíxeles. La copia PNG local, sin metadatos de origen, puede ocupar hasta 70 MB. El original de la galería no se modifica.
3. Selecciona A4 (marca el **lado largo: 29,7 cm**), CD (diámetro: 12 cm), tarjeta ID-1 (lado largo: 8,56 cm), regla (tramo completo visible: 30 cm) o cinta (tramo visible de 100 cm). **Cubre números, nombres y otros datos personales visibles antes de fotografiar cualquier tarjeta/documento.**
4. Marca dos extremos de esa longitud de referencia y después dos extremos de un tramo **visible** del mueble, ambos en el mismo plano. Elige a qué dimensión visible corresponde. Si no hay escala válida, repite la medición o introduce el valor manualmente. No se corrige perspectiva ni se extrapola profundidad invisible. Límite conservador de la PoC: 10 m por tramo estimado. Una dimensión desconocida queda vacía; no se inventa.
5. Revisa y corrige los valores. Las cifras estimadas se incluyen en el total y se señalan. Si falta alguna dimensión, el total se marca parcial. Al retirar o sustituir una foto, las medidas se conservan como estimaciones por verificar, sin atribuirles la referencia de la foto retirada.

## Privacidad y límites

Inventario, medidas, procesamiento y copias de fotos permanecen en almacenamiento privado **del dispositivo**. La aplicación no tiene backend de procesamiento, inicio de sesión ni telemetría propia; Android declara copia de seguridad y transferencia de datos de la app deshabilitadas. Una URL importada sí genera una solicitud de descarga HTTPS al servidor elegido (que ve la IP y la solicitud); no envía allí las medidas ni las fotos del inventario. La copia importada se decodifica y reescribe como PNG para eliminar EXIF/GPS y metadatos de origen, pero **los datos visibles en los píxeles permanecen**. No se borra el original de la cámara/galería, que podría conservar sus propios metadatos.

Al eliminar un mueble o cambiar su foto, se intenta borrar la copia privada anterior. No hay cifrado adicional implementado por la app: la protección del almacenamiento depende de Android y del dispositivo. Esta PoC aún no se ha probado en un teléfono ni se ha contrastado la precisión con muebles físicos.

## Compilar y probar

Entorno verificado para este trabajo: Flutter 3.50.3 / Dart 3.14.3, Temurin JDK 21, Android SDK 37.2 y build-tools 37.0.0 (macOS ARM64). Desde `app/`:

```sh
flutter pub get
flutter test
flutter analyze
flutter build apk --release --target-platform android-arm,android-arm64
```

Resultado: `build/app/outputs/flutter-apk/app-release.apk`. El paquete es `com.daniepusb.mudanza`, versión `0.1.0+1`. **Solo APK de prueba:** la plantilla Gradle firma `release` con la clave local *debug*, no una clave privada de distribución. No publicarlo en una tienda; para instalar una compilación futura con otra firma puede ser necesario desinstalar esta PoC (con la consiguiente pérdida del inventario local). Comprueba la firma y los permisos del APK antes de instalar.
El APK de prueba está destinado a teléfonos **ARM de 32 o 64 bits**, no a emuladores x86_64. La selección de ABI de Gradle restringe las bibliotecas nativas a las dos arquitecturas ARM.

La cobertura automatizada incluye cálculo de escala/volumen, inventario, persistencia, límites y validación de imágenes, URL HTTPS y flujos de interfaz. **Falta validación presencial** en Android de instalación, cámara, galería, red y precisión; esos resultados no se infieren de los tests de Flutter. Consulta la ficha canónica [`../_project.md`](../_project.md) y el diseño [`../DAS.md`](../DAS.md).
