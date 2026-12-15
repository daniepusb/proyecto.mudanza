# Mudanza — flujo Android 0.3.0+3 (APK de prueba)

App Flutter para inventariar muebles, registrar cotas exteriores y sumar el volumen conocido antes de pedir un presupuesto. **Se compiló e inspeccionó la APK de prueba 0.3.0, pero no se ha instalado en el Android de Daniel.** La PoC 0.1.0 no satisfizo su objetivo de medición; la 0.2.0 experimental tampoco se ha contrastado con medidas físicas. El nuevo flujo no obtiene automáticamente las tres dimensiones de un mueble arbitrario.

## Uso implementado

- **Inventario → Datos y fuente → Medidas manuales → Revisar y guardar:** nombre y ancho/alto/fondo en cm, todos opcionales salvo el nombre. No hace falta foto. Las fichas muestran miniatura local, valor y origen por eje; eliminación confirmada. Volumen envolvente = ancho × alto × fondo cuando hay tres valores positivos. Una estimación numérica suma al total y se indica; si falta un eje, ese mueble no aporta volumen y se avisa de total parcial. C1/10 m³, C2/12 m³ y C3/20 m³ son camiones ficticios: comparación **solo por volumen**, nunca garantía de cabida o peso.
- **Inventario → Datos y fuente → Referencia → Dimensiones por eje → Revisar y guardar:** una foto activa por mueble desde **Cámara** propia o **Galería**, sin importar URL. La cámara muestra vista previa en vivo, cuadrícula 3×3 opcional y control de linterna continua; si cámara/permisos fallan, se puede escoger galería. Son controles sobre la vista, no marcas grabadas en la foto. La galería externa conserva la UI del sistema. El cambio de foto pide confirmación; cancelar mantiene la anterior. Al sustituir/quitarla se conservan números manuales y se marcan para revisar los valores respaldados por la foto anterior. Fotos locales previamente importadas desde URL siguen abriendo sin red.
- Elige **A4, CD, tarjeta ID-1, regla o cinta**. Se recuerda solo el tipo, no los píxeles. Con A4/ID-1 marca cuatro esquinas en orden: se valida el cuadrilátero y se rectifica un **plano**. Con CD/regla/cinta marca dos extremos de un tramo visible e indica su longitud real en cm: su escala aproximada **no corrige perspectiva**. El detector local experimental 0.2.0 aún puede proponer contornos A4/ID-1 y el tramo superior de una cara; revisa la propuesta y úsala **solo para el ancho si ese tramo representa el ancho real**. La detección no identifica todas las referencias ni tres dimensiones automáticamente.
- La referencia se calibra **una vez por foto** y su geometría se guarda con la ficha para reutilizarla al editar el mismo mueble. Las fichas anteriores sin geometría guardada requieren una nueva calibración; cambiar de foto o referencia la invalida. En la pantalla siguiente, elige ancho, alto o fondo y marca **dos extremos visibles por eje**, con deshacer y reiniciar independientes. Debes confirmar explícitamente que ambos extremos son visibles y que su tramo comparte el plano de referencia. Los puntos inválidos, fuera de la imagen o en las bandas de encuadre se rechazan. Un eje oculto o ajeno al plano se deja sin medida o se escribe manualmente; la foto no aporta profundidad invisible. En revisión se puede corregir cada cifra: su origen pasa a Manual. Al recalibrar se invalidan respaldos fotográficos anteriores, no los números introducidos a mano.
- Atrás conserva el borrador **mientras la app siga abierta**; salir con cambios sin guardar pide confirmación. Ayuda textual accesible desde las pantallas propias explica uso, escala, privacidad y límites; **no hay tutorial con capturas**. El tema respeta el sistema y permite recordar Sistema/Claro/Oscuro.

## Privacidad y límites

Inventario y fotos procesadas se guardan en almacenamiento privado local. La copia PNG se reencodea sin metadatos de origen; las imágenes de entrada tienen tope de 5 MB/16 megapíxeles y la copia PNG puede ocupar hasta 70 MB. El original en cámara/galería no se elimina. **Cubre números/nombres de tarjetas o DNI antes de fotografiar:** los datos visibles permanecen en los píxeles; la app usa solo geometría, sin OCR ni solicitar números. No hay servidor de procesamiento, importación de URL activa, subida de imágenes, AR ni promesa de precisión o cabida física. La APK de *release* se inspeccionó sin permiso `INTERNET`, audio o lectura/escritura general del almacenamiento; quedan `CAMERA`, un permiso interno AndroidX y `ACCESS_NETWORK_STATE` transitivo sin `INTERNET`. Se deshabilitaron respaldo y transferencia declarados por Android. El selector de galería puede mostrar material respaldado en la nube por el proveedor del dispositivo, fuera del control de la app; el tráfico y comportamiento reales **no se han auditado en teléfono**.

La estimación es geométrica y depende del plano, perspectiva, contorno y puntos realmente visibles. No hay zoom/lupa ni recuperación persistente del borrador si Android mata el proceso. Cuadrícula, linterna, giro, permisos, galería offline, contraste/TalkBack, precisión frente a muebles medidos y migración *en dispositivo* siguen sin validar en hardware. No existe tutorial con capturas auténticas todavía.

## Comprobar y compilar

Usa Flutter 3.50.3 / Dart 3.14.3, JDK 21 y Android SDK; el `flutter` genérico de esta Mac es antiguo. Desde `app/`:

```sh
export JAVA_HOME="$HOME/development/jdk-21.0.13.1/jdk-21.0.13.1+2/Contents/Home"
export ANDROID_HOME="$HOME/Library/Android/sdk"
export PATH="$HOME/development/flutter-3.50.3/flutter/bin:$PATH"
flutter pub get
flutter test --no-pub
flutter analyze --no-pub
flutter build apk --release --no-pub --target-platform android-arm,android-arm64
```

La suite Flutter local pasó **121 pruebas** y el análisis no informó problemas. Se compiló e inspeccionó `build/app/outputs/flutter-apk/app-release.apk` (SHA-256 `013dde8a1962210274b9106dc822b1563a957dc4e8e1398f13fbf12937098fa8`; 33 915 288 bytes): paquete `com.daniepusb.mudanza`, `versionName=0.3.0`, `versionCode=3`, `minSdk=24`, ARM32/ARM64, cámara opcional; sin permisos `INTERNET`, audio o almacenamiento amplio en la APK final. La firma v2 es **Android Debug de prueba**, no apta para publicación de tienda; nunca desinstales una versión con inventario sin prever pérdida de datos. **La instalación y los controles en hardware real siguen sin verificarse.** El APK 0.2.0+2 histórico sigue siendo una compilación diferente y no demuestra el funcionamiento de 0.3.0.

Ficha canónica: [`../_project.md`](../_project.md). Especificación de diseño: [`../DESIGN.md`](../DESIGN.md); las secciones no implementadas allí siguen siendo propuestas.
