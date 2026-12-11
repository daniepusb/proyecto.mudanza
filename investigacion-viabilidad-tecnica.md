# Mudanza — investigación de viabilidad técnica

**Alcance:** investigación documental y revisión parcial de código; no prueba de precisión en un teléfono. **Objetivo:** que una persona conozca los m³ estimados de sus muebles antes de solicitar presupuesto. **Conclusión corta:** una foto PNG/JPEG ordinaria con referencia **no basta, en general, para medir automáticamente las tres dimensiones reales de cualquier mueble**. Puede permitir medir longitudes visibles vinculadas geométricamente a la referencia; la profundidad oculta no queda determinada. El inventario, el cálculo de m³ y su suma son viables como lógica local cuando el usuario aporta o valida las tres dimensiones. La estimación automática de las tres desde una foto sigue sin validar.[1][2]

## 1. Qué puede aportar una imagen

- **Referencia y perspectiva:** una hoja A4 o tarjeta permite definir escala en su plano; con esquinas y geometría adecuadas, una homografía rectifica *ese* plano, no todas las superficies del mueble. Una referencia en el suelo no escala por sí sola el respaldo vertical o el fondo oculto. Para recuperar pose de cámara hacen falta más supuestos/intrínsecos; Android indica que algunos intrínsecos de cámara son opcionales.[1][2][26]
- **A4/tarjeta:** se podría estimar ancho/alto de una cara plana que comparta un plano conocido y cuyas esquinas/extremos se vean; no deducir automáticamente el grosor. **CD:** su diámetro conocido no vuelve constante su diámetro *aparente* al inclinarlo. **Regla/cinta:** ayudan si marcas/tramo visible y relación con la dimensión están claros; una cinta doblada no representa una longitud recta de caja envolvente. Hay que medir la posición de la referencia y el mueble en la escena, no únicamente la cantidad de píxeles.[1][2]
- **Un objeto tipo caja:** con vértices extremos visibles, referencias, planos y ejes paralelos/ortogonales establecidos, la metrología de una vista puede estimar tres cotas **bajo esas hipótesis**; no se generaliza a la trasera invisible de una silla, sofá irregular o muebles con salientes. El trabajo académico de metrología de una vista demuestra alturas de muebles bajo referencias proyectivas, no volumen de cualquier mueble en cualquier foto.[1]
- **Sofá frente a cama:** una fachada de sofá puede dar ancho/alto aparentes sin revelar cuánto sobresale su espalda; una cama con perímetro completo visible y una referencia vinculada puede permitir dos dimensiones horizontales, mientras que su altura requiere geometría adicional. Categorizar «sofá» o «cama» no mide el ejemplar.[1][2]
- **PNG:** Android incluye decodificador PNG. El formato admite transparencia y metadatos: fotos, capturas, composiciones y PNG recortados deben tratarse distinto. El campo `pHYs` no es prueba de escala del mueble, y una imagen que muestra un objeto sin referencia no entrega centímetros por el hecho de ser PNG. Validar bytes, píxeles máximos, transparencia y decodificación real.[6][7]

### Veredicto por escenario

| Entrada / método | Ancho y alto | Profundidad exterior | Volumen completo | Estado |
|---|---|---|---|---|
| Foto RGB/PNG con referencia en plano compatible | Algunos segmentos/caras visibles, **condicionales** | No generalizable si parte trasera oculta | Solo si las tres cotas tienen fundamento o el usuario las completa | **Viable con condiciones** para 2D; **no demostrado** para 3D arbitrario.[1][2] |
| Foto sin referencia ni otra escala métrica | Contorno en píxeles, no centímetros fiables | Desconocida | No disponible sin medidas aportadas | **No viable** como medición métrica automática general.[1][2] |
| Varias vistas solapadas | Se reconstruyen superficies visibles con correspondencias | Potencialmente, si se ven extremos y hay escala | Condicional a reconstrucción suficiente | **Viable con condiciones; no probado en este Android**. Hay que desplazar cámara para paralaje y conservar un ancla métrica.[3] |
| Captura en vivo con ARCore Depth compatible | Posibles medidas métricas de partes visibles | El mapa aporta profundidad de superficies vistas, no revela la cara oculta | Condicional a cobertura, segmentación y vértices extremos | **Viable con condiciones; no validado para muebles**. Raw Depth tiene huecos y mapa de confianza.[4][5] |
| Manual o foto asistida + completar cotas | El usuario mide/corrige | El usuario mide/corrige | Sí: caja envolvente de las tres cotas aportadas | **Viable como cálculo**, pero su exactitud física depende de las medidas.[1] |

COLMAP exige fotos solapadas desde diferentes posiciones y advierte que girar la cámara sin desplazarse no es suficiente; SfM monocular necesita un ancla métrica. ARCore obtiene profundidad a partir de movimiento, en dispositivos con soporte, con o sin ToF; no reconstruye retrospectivamente un mapa físico de profundidad de una foto cualquiera de una URL.[3][4][5]

## 2. Soluciones existentes examinadas (no adoptadas)

| Solución | Evidencia y límites | Adecuación al proyecto |
|---|---|---|
| [vpcodebuilder/object-measurement](https://github.com/vpcodebuilder/object-measurement) | Android/Java con marcador y homografía; código de geometría mide ancho/alto relativos a un plano, no fondo. Licencia MIT; pruebas de geometría, sin validación física de muebles observada.[13][14] | **Referencia de algoritmo 2D**, no fork aprobado; requeriría puente Flutter y prueba de cinco referencias. |
| [IoT-gamer/flutter_measure_anything_app](https://github.com/IoT-gamer/flutter_measure_anything_app) | Flutter + segmentación/ARCore; el servicio usa mapa de profundidad, produce área y dos ejes principales, no un volumen general por foto importada. Licencia MIT; requiere modelos ONNX externos según README; pruebas de medición real no observadas.[15][16] | Investigar como prototipo de captura AR **opcional**; no es prueba de tres dimensiones desde PNG. |
| [Qu4X/ReMeasure](https://github.com/Qu4X/ReMeasure) | Kotlin/Compose y sesión ARCore para medir segmentos; licencia Apache-2.0; no inventario desde PNG ni m³ completos.[17] | Patrón de medición asistida en vivo, no base Flutter del producto. |
| [MaidulHasan/VisionMeasure](https://github.com/MaidulHasan/VisionMeasure) | Pipeline Python/OpenCV: A4 y objetos pequeños sobre/ligados a su plano; licencia MIT; no mide profundidad de muebles ni ejecuta Android tal cual.[18] | Útil como caso de calibración 2D, no app base. |
| [rahulponnusamy/object-measurement](https://github.com/rahulponnusamy/object-measurement) y [Practical-CV/Measuring-Size-of-Objects-with-OpenCV](https://github.com/Practical-CV/Measuring-Size-of-Objects-with-OpenCV) | Python/OpenCV + objeto de anchura conocida; entregan medidas del contorno en 2D y asumen colocación/vista controlada. El segundo reconoce explícitamente una vista casi cenital.[19][20] | Referencias de técnica, no solución para volumen 3D general. |

**Estado de comprobación:** se consultaron READMEs y archivos de código seleccionados; **no** se clonó/compiló ninguno ni se midió su error en muebles. Licencia de cada componente y modelos adicionales, mantenimiento y compatibilidad actual deben revisarse antes de reutilizar código; no hay base confirmada para hacer fork.

## 3. Arquitectura realizable sin procesar en nube

1. **Flutter:** captura/selector/importación, inventario, edición de cotas, resultados y suma. `image_picker` sirve como candidato para cámara/galería, pero las capturas quedan en caché temporal: copiar la versión privada a almacenamiento persistente. El Photo Picker evita permiso amplio de lectura, aunque puede ofrecer contenido de proveedores de fotos remotos; distinguir origen de galería de procesamiento local.[8][9]
2. **Procesamiento local:** decodificar/normalizar PNG/JPEG, limitar bytes y píxeles, preservar orientación, gestionar transparencia y suprimir metadatos sensibles en la copia persistida.[7] Un módulo de CV clásico Android (por ejemplo OpenCV) unido mediante platform channel podría probar referencias y aristas; un modelo de detección/segmentación **empaquetado** con LiteRT autónomo sería opcional, solo si mejora las pruebas.[10][22] Separa interfaces para futura portabilidad iOS/web. ML Kit genérico no resuelve por sí solo medidas métricas.[23]
3. **Privacidad real:** la variante de LiteRT en Google Play services hace inferencia local de imágenes, pero sus términos explican contactos al servidor y envío de métricas de uso; para el requisito estricto de no nube, comparar esa dependencia frente al runtime/modelo autónomos y auditar tráfico.[10][11] Android Auto Backup incluye por defecto archivos y bases de datos; excluir explícitamente fotos e inventario tanto de copia en nube como de transferencia según versión y probar las reglas.[12] ARCore también implica servicios de plataforma y declaraciones de recogida de ciertos datos, por lo que queda como alternativa condicionada, no dependencia base.[21]
4. **URL:** la petición de una imagen pública directa es una **descarga hacia el móvil**, la única conexión necesaria para esa entrada. Aceptar HTTPS, rechazar página/HTML, fallos HTTP, formatos no admitidos y redirecciones a redes privadas; límites de tiempo, bytes y memoria. Reutilizar la copia local offline. No subir imagen ni medidas.
5. **Volumen:** guardar cotas numéricas en una unidad coherente (por ejemplo metros), calcular la caja exterior `ancho × alto × profundidad` y sumar volúmenes de muebles completos. Las cotas numéricas estimadas/inciertas y las manuales se incluyen con aviso; si falta una, el volumen de ese mueble queda no disponible y el total se presenta **incompleto**, sin fingir que es toda la mudanza. Los m³ resultantes sirven para conversar con una empresa, no fijar precio ni garantizar transporte.

### V1 frente a la petición para v2

V1 compara solo volumen orientativo con C1/C2/C3. Daniel añadió como **objetivo de v2** verificar que todos los muebles entren en un camión concreto e indicar posición y orden de carga. Para intentar esa verificación habrá que conocer dimensiones interiores **reales**, abertura/obstáculos, geometría y orientación de cada bulto, trayectoria de entrada, peso/carga útil y restricciones de estabilidad y manipulación. Ni `suma(m³) ≤ capacidad(m³)` ni un plan geométrico ideal garantizan por sí solos la carga física; «garantía» queda condicionada a datos medidos, tolerancias y prueba con casos reales. Esto **no** forma parte de v1.

## 4. Prueba que falta antes de prometer medición automática

- **Preparación:** identificar teléfono Android disponible, modelo, cámara, versión y soporte ARCore/Depth; usar muebles medidos con cinta en ancho/alto/profundidad como referencia externa. Variar silla/mesa/sofá/cama, distancia, perspectiva, iluminación, oclusión, cinco referencias y plano de colocación. Crear PNG y JPEG desde cámara, galería y URL, y casos negativos sin referencia, referencia incorrecta, recorte/transparencia y sin tercera dimensión visible.
- **Opciones a probar:** A) marcación asistida + referencia y geometría 2D con foto fija; B) detección automatizada de referencia/contorno, comparando con A; C) varias vistas/ARCore **solo si** el dispositivo lo soporta y la privacidad se acepta. Mantener el camino manual como línea base de utilidad, no usar valores de muebles «típicos» como si fueran mediciones.
- **Registro por toma:** origen, formato, tamaño, posición de referencia, soporte de cámara, ejes realmente visibles, tres salidas o `no disponible`, base geométrica y confianza, error absoluto y relativo respecto a medida física **por eje y en m³**, tasa de referencia fallida, tiempo y memoria. Repetir y comparar condiciones; no imponer un umbral de error inventado. Preguntar al usuario después qué margen es útil para solicitar un presupuesto.
- **Privacidad:** prueba en modo avión de adquisición local ya disponible, procesado, edición, persistencia y suma; usar URL controlada solo con red, auditar dependencias/manifiesto, tráfico de salida (incluidos SDKs) y copias/restauración Android. **No ejecutado en esta fase documental:** entonces no existía app ni se detectó Android conectado; estos ensayos siguen pendientes pese a la PoC posterior.
- **Entorno observado durante la investigación documental:** `flutter doctor -v` devolvió Flutter **2.2.3**, Dart **2.13.4**, SDK Android 30, **sin Java funcional** ni Android Studio y sin dispositivo Android; `adb` no apareció en el PATH. Después se instaló un toolchain nuevo para la PoC (véase [su README](app/README.md)); no implica prueba en teléfono.

**Decisión de fase:** investigación documental **realizada** y DAS cerrado como arquitectura **condicional**; la capacidad automática de tres cotas desde cualquier foto queda **no demostrada**. No aprobar públicamente esa promesa sin ensayo. La [PoC posterior](app/README.md) ya permite inventario/volumen manual y una escala asistida de tramo visible; hay APK de prueba, pero **no** resultados empíricos en Android ni precisión validada.

## Sources

[1] https://www.robots.ox.ac.uk/ActiveVision/Publications/criminisi_etal_ijcv2000/criminisi_etal_ijcv2000.html
[2] https://raw.githubusercontent.com/opencv/opencv/4.x/doc/tutorials/features2d/homography/homography.markdown
[3] https://colmap.github.io/tutorial.html
[4] https://developers.google.com/ar/develop/depth
[5] https://developers.google.com/ar/develop/java/depth/raw-depth
[6] https://developer.android.com/media/platform/supported-formats
[7] https://www.w3.org/TR/png-3
[8] https://pub.dev/packages/image_picker
[9] https://developer.android.com/training/data-storage/shared/photo-picker
[10] https://developers.google.com/edge/litert/next/android_kotlin
[11] https://developers.google.com/edge/litert/android/play_services
[12] https://developer.android.com/identity/data/autobackup
[13] https://github.com/vpcodebuilder/object-measurement
[14] https://github.com/vpcodebuilder/object-measurement/blob/1eec07fdb0e455001b2744e7b7ba61d88e6ebdb3/app/src/main/java/com/vpcodebuilder/objectmeasurement/detect/SignMeasurement.java
[15] https://github.com/IoT-gamer/flutter_measure_anything_app
[16] https://github.com/IoT-gamer/flutter_measure_anything_app/blob/f30801b5914f8adee967912616c29e2b740b80d0/lib/features/segmentation/services/measurement_service.dart
[17] https://github.com/Qu4X/ReMeasure
[18] https://github.com/MaidulHasan/VisionMeasure
[19] https://github.com/rahulponnusamy/object-measurement
[20] https://github.com/Practical-CV/Measuring-Size-of-Objects-with-OpenCV
[21] https://developers.google.com/ar/develop/play-safety-label
[22] https://docs.flutter.dev/platform-integration/platform-channels
[23] https://developers.google.com/ml-kit/vision/object-detection/android
[26] https://developer.android.com/reference/android/hardware/camera2/CameraCharacteristics
