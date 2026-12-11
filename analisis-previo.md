# Mudanza — análisis previo (borrador para decidir el MVP)

## Problema

Planificar una mudanza exige conocer las dimensiones de los muebles para estimar si caben por puertas, ascensores y escaleras, cuánto espacio ocupan y qué transporte hará falta. Medir a mano lleva tiempo y no siempre se tiene acceso al objeto. **Hipótesis por validar:** fotografías guiadas podrían reducir el esfuerzo de inventariar muebles, siempre que las medidas muestren su incertidumbre y se puedan corregir.

## Público objetivo por decidir

- **Particular que se muda:** registrar muebles y consultar medidas antes de pedir transporte.
- **Empresa que realiza mudanzas:** inventario y preparación de un presupuesto/visita; necesitará gestión de trabajos y probablemente colaboración.
- **Empresa que alquila vehículos:** recomendar capacidad a partir de un inventario; además de dimensiones importan volumen útil, peso y reglas de carga.

No se debe construir simultáneamente para los tres. Entrevistar a representantes de cada segmento y elegir uno para el MVP. El reconocimiento de muebles es una función; el producto se valida por la utilidad de la decisión que permite tomar.

## Restricción física crítica

Una A4 (210 × 297 mm) permite escalar **longitudes observables en el mismo plano** cuando se identifica su geometría y se corrige la perspectiva. Una foto común no revela las superficies ocultas ni garantiza la profundidad del mueble; colocar la hoja en el suelo no calibra automáticamente la altura o la cara posterior del sofá. Tampoco una URL de imagen comercial suele traer una referencia de escala. No fabricar dimensiones ausentes: solicitar más vistas, permitir medición/corrección manual o mostrar «no medible». Diferenciar A4 de Carta/US Letter.

## Propuesta técnica inicial (histórica; la decisión vigente está en `_project.md`)

1. **Android nativo, Kotlin + Jetpack Compose — propuesta descartada como base de la app:** posteriormente Daniel decidió Flutter, Android para v1, con posible expansión a iOS y web. Mantener el cálculo geométrico separado de la interfaz sigue siendo una idea por evaluar.
2. **CameraX** para captura guiada y permiso de cámara; **Android Photo Picker** para imágenes elegidas por el usuario sin solicitar lectura de toda la galería. Para una URL de imagen directa, descarga por HTTPS con límites de tamaño, tiempo y formato, manejo de redirecciones y error; no asumir que una página web de producto es una imagen.
3. **OpenCV** para localizar la referencia, validar esquinas, corregir perspectiva y estimar medidas de aristas observables. Comenzar con fotografías controladas y puntos ajustables manualmente antes de automatizar todo.
4. **Reconocimiento de silla/sofá/mesa/cama:** empezar con selección/corrección manual de categoría; evaluar un modelo especializado en el dispositivo después de reunir fotos etiquetadas. El clasificador general de ML Kit distingue categorías amplias como «artículos del hogar», no estos cuatro muebles por sí solo.
5. **ARCore Depth, opcional y posterior:** podría aportar información espacial en móviles compatibles y captura guiada en movimiento, pero no procesa una foto antigua ordinaria para recuperar profundidad perdida. No hacer depender el MVP de ARCore sin conocer los teléfonos objetivo.
6. **Persistencia local, inicialmente:** guardar medidas, procedencia de la foto, categoría, dimensiones confirmadas y nivel de confianza; decidir cuentas, sincronización o backend solo si el público elegido los necesita. Proteger fotos privadas y borrar metadatos sensibles al exportar.

Flujo de prueba sugerido: imagen (cámara/selector/URL directa) → verificación de referencia y geometría → selección de objeto y puntos visibles → estimación parcial → corrección manual → ficha de mueble. Evaluar la exactitud con muebles medidos físicamente y distintos teléfonos/ángulos antes de prometer un margen de error.

## Repositorios públicos revisados

| Repositorio | Qué aporta | Límite para Mudanza |
|---|---|---|
| [vpcodebuilder/object-measurement](https://github.com/vpcodebuilder/object-measurement) (MIT) | Android/Java + OpenCV; marcador configurable, homografía, ancho/alto en plano; dos pruebas unitarias de geometría/configuración. | Requiere mismo plano, no obtiene profundidad ni reconoce cuatro categorías. Actividad muy escasa; sin CI observado. Buen prototipo de algoritmo, no base de producto garantizada. |
| [Qu4X/ReMeasure](https://github.com/Qu4X/ReMeasure) (Apache-2.0) | Kotlin, Compose y ARCore para medir segmentos del mundo real. | Mide puntos AR, no inventario por foto+hoja; requiere móvil compatible. Repositorio pequeño, una prueba unitaria observada y sin CI. Referencia para módulo AR, no sustituto del producto. |
| [IoT-gamer/flutter_measure_anything_app](https://github.com/IoT-gamer/flutter_measure_anything_app) (MIT) | Segmentación y mapa de profundidad ARCore; referencia para investigación 3D. | Requiere profundidad/captura propia y modelos ONNX; no se observaron pruebas ni CI. Complejidad excesiva para el primer experimento. |
| [MaidulHasan/VisionMeasure](https://github.com/MaidulHasan/VisionMeasure) (MIT) | Prueba OpenCV de escala con A4 e imágenes fijas en Python. | Mide objetos pequeños situados *sobre* la hoja; no Android ni muebles grandes; sin mantenimiento reciente. |

**Veredicto provisional:** no hay entre estos un repositorio comprobado como base confiable que resuelva la app completa y pueda escalarse sin rediseño. Reutilizar patrones/algoritmos con licencia compatible, revisar código y dependencias, y hacer una prueba de compilación y exactitud antes de decidir un fork. La licencia, actividad y archivos de prueba se inspeccionaron; **no se compiló ni se validó la exactitud de ningún repositorio**.

## Fuentes técnicas

- [Android CameraX — captura](https://developer.android.com/media/camera/camerax/take-photo)
- [Android Photo Picker](https://developer.android.com/training/data-storage/shared/photo-picker)
- [ML Kit — clasificación general frente a modelos propios](https://developers.google.com/ml-kit/vision/object-detection/android)
- [ARCore Depth — compatibilidad y captura](https://developers.google.com/ar/develop/depth)

## Preguntas para cerrar el análisis y redactar el DAS

1. ¿Quién debe obtener el primer beneficio: una persona que se muda, la empresa de mudanzas o la empresa que alquila el vehículo? ¿Qué decisión quiere tomar con las medidas?
2. ¿La app debe medir muebles que están delante del usuario, o también muebles vistos únicamente en fotos/enlaces de anuncios? En estos últimos puede faltar toda referencia.
3. ¿Aceptamos que el usuario haga dos fotos guiadas y ajuste medidas manualmente, o es obligatorio entregar tres medidas automáticamente con una sola foto?
4. ¿Qué error tolerable hace útil el resultado: orientativo para planificar, o suficientemente preciso para asegurar que cabe por una puerta? ¿Disponemos de muebles y teléfonos Android para probarlo?
5. **Resuelto después de este análisis:** el objetivo es una lista de muebles medidos con su volumen y una comparación orientativa con el camión; falta decidir cómo se obtienen las medidas del camión y qué grado de seguridad se puede comunicar.

**Siguiente entregable:** DAS.md una vez elegidos segmento, flujo principal y nivel de precisión exigido; la arquitectura se documentará como decisiones y alternativas, no como certezas prematuras.
