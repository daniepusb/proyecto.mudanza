# Prompt ejecutable — investigación de viabilidad de Mudanza

Actúa como arquitecto de software e investigador de visión por computador para Android. **Investiga soluciones reales en internet y analiza cómo medir muebles a partir de imágenes, sin construir ni prometer todavía la app.** Sustenta afirmaciones con documentación oficial, artículos técnicos y código verificable. Separa capacidades demostradas, hipótesis y problemas físicamente no observables. Si la búsqueda documental no basta, propone un experimento reproducible en un teléfono Android; no inventes resultados.

## Resultado que importa al usuario

*Mudanza* debe ayudar a una persona a **medir ancho, alto y profundidad de sus muebles, mantener un inventario y conocer el volumen estimado total en m³ antes de solicitar un presupuesto de mudanza**. También puede comparar ese total, solo de forma orientativa, con tres capacidades ficticias de camión: C1 10 m³, C2 12 m³ y C3 20 m³. **No se pide calcular precios, solicitar presupuestos automáticamente ni asegurar que los muebles entren en el camión.** El objetivo de la investigación es escoger un modo viable, cómodo y honesto de obtener volumen de mudanza, no ganar un benchmark de reconocimiento por sí mismo.

## Restricciones de producto v1

- App **Flutter para Android**, sin backend de inferencia. Las fotos y el inventario se guardan en el móvil; la detección, medición, multiplicación de dimensiones, suma y comparación de capacidades se realizan **en el dispositivo**. El cálculo normal debe funcionar sin red una vez instalada la app; introducir una URL pública directa para descargar una imagen es la excepción que requiere conexión. No subir fotos ni medidas a un servicio en la nube.
- Imágenes tomadas con cámara, elegidas de galería o descargadas de URL pública directa, **incluyendo PNG**. Android documenta decodificación PNG.[9] Investiga además JPEG y otros formatos prácticos, pero valida el contenido real y no la extensión: PNG puede tener transparencia, ser una captura/editada o carecer de datos de cámara y referencia física. ¿Qué preprocesamiento, consumo de memoria, límites de tamaño y pruebas requiere? No convertir píxeles de un PNG sin escala en centímetros.
- Referencia seleccionada en la app y visible en la foto: A4 210 × 297 mm; CD de 120 mm de diámetro; tarjeta ID-1 de 85,60 × 53,98 mm; regla de 30 cm; o cinta con tramo de 1 m visible. No leer datos impresos de tarjetas/documentos. Recordar selección, permitir cambiarla.
- Categorías iniciales: silla, sofá, mesa y cama; no presupongas que clasificar la categoría da las dimensiones de ese ejemplar. Entrada y corrección manual de ancho, alto y profundidad siempre disponible **sin requerir foto**. Si no se identifica la referencia, decirlo y pedir repetir el proceso; mantener la vía manual. Ante una imagen insuficiente, pedir otra y dar sugerencias generales sin imponer un ángulo de captura.
- Medidas numéricas aproximadas **sí cuentan** para el total, visiblemente etiquetadas como inciertas. Si falta alguna dimensión sustentable, mostrar «no disponible»: no inventar volumen para ese mueble ni presentar un total parcial como completo. Daniel aún no ha definido un umbral de error de aceptación; el supuesto funcional de que los muebles se midieron bien no demuestra precisión automática.

## Investigación técnica obligatoria

1. **Primero, límites físicos de la foto.** Para una sola foto RGB normal de cada origen (cámara, galería, URL/PNG), distingue en ejemplos de los cuatro muebles: (a) distancias de partes visibles medibles con escala y geometría adecuadas, (b) dimensiones inferibles solo bajo supuestos explícitos de plano, perspectiva, calibración y forma, (c) profundidad trasera/oculta no observable. Explica qué aporta una A4 u otra referencia, cuándo su plano no coincide con los puntos medidos y por qué reconocimiento de contorno o profundidad relativa no equivale automáticamente a tres dimensiones métricas. Diferencia ancho, alto y profundidad **del volumen envolvente exterior** de ejes visibles en la foto; muebles irregulares no se convierten en cajas perfectas por segmentarlos.
2. **Busca y compara métodos existentes:** contornos + referencia y razón píxeles/unidad; rectificación por homografía y calibración; puntos o esquinas señalados por el usuario; detección/segmentación local; una foto con hipótesis de caja 3D; varias fotos con correspondencias y fotogrametría; ARCore/Depth API y Raw Depth en captura **en vivo**; sensores ToF donde existan; modelos de profundidad monocular/3D y sus límites de escala; y medición manual. Para cada método, indica exactamente qué entrega (dimensiones métricas completas, solo segmentos, área 2D o profundidad visible), qué entradas soporta (PNG estático, foto importada, sesión de cámara), qué condiciones exige, cómo obtiene escala y si lo no visible sigue desconocido. ARCore calcula profundidad de fotogramas de una sesión y depende del movimiento/compatibilidad; no supongas que añade profundidad real a un PNG arbitrario.[1][2]
3. **Investiga implementaciones concretas, no solo nombres.** Puntos de partida ya localizados (no aprobados como base de la app):
   - `rahulponnusamy/object-measurement` declara ancho/alto con referencia en una imagen.[12]
   - `Practical-CV/Measuring-Size-of-Objects-with-OpenCV` describe un caso casi cenital y distorsión.[11]
   - `mostafa1075/Camera_Measure` distingue captura en vivo y foto importada con referencia.[7]
   - `Qu4X/ReMeasure` muestra medición AR de segmentos.[6]
   - `IoT-gamer/flutter_measure_anything_app` combina Flutter, segmentación y profundidad ARCore, pero documenta área y ejes principales; eso no demuestra tres dimensiones desde cualquier PNG.[5]
   Busca también otras soluciones mejores que encuentres. En cada caso inspecciona código, licencia **y licencias de modelos/datos**, fechas de mantenimiento, tests, dependencias, necesidad de marcar puntos manualmente, hardware, calidad de resultados medidos y si hay demo reproducible. Una afirmación en el README no sustituye pruebas con muebles. No recomiendes un fork sin comprobar integración y mantenimiento.
4. **Evalúa ejecución y privacidad locales de extremo a extremo:** opción Flutter+Dart/OpenCV Android nativo/LiteRT y puente de plataforma; tamaño de modelos/APK, CPU/GPU, memoria, latencia y coste de descarga inicial. LiteRT documenta inferencia local, pero distingue runtime/modelo empaquetado frente a Google Play services y comprueba conexiones/telemetría del conjunto de dependencias si la exigencia es «nada a la nube».[10] Incluye PNG, galería y cámara sin red tras instalar, y prueba que fotos, inventario y backups Android no se transmiten. Distingue la descarga entrante de una URL de una subida de datos del usuario.
5. **Cálculo útil para presupuestar:** explica unidades y fórmula por mueble `ancho_m × alto_m × profundidad_m = m³` para el volumen de su caja envolvente, no volumen material ni cubicaje real de carga. Especifica qué pasa con dimensiones inciertas, editadas, ausentes y mobiliario repetido; cómo se suman los m³ y se etiqueta la completitud/incertidumbre del total. ¿Qué evidencia justificaría una recomendación volumétrica orientativa y qué información debería llevar el usuario al solicitar presupuesto? No infieras precio a partir de m³.
6. **Prueba reproducible y decisión:** diseña una PoC mínima para las opciones prometedoras, con muebles medidos físicamente y fotos PNG/JPEG de cámara, galería y URL; las cinco referencias en distintas condiciones y casos negativos sin referencia, sin escala o con fondo recortado. Registra teléfono, compatibilidad, imagen, referencia, su plano, dimensión por dimensión (`valor`/`no disponible`), fuente de escala, errores absoluto/relativo frente a cinta real, error de volumen y del total, fallos, latencia/memoria y red usada. Incluye una prueba de modo avión tras instalación para todo excepto descargar una URL. **No inventes cifras de precisión** ni fijes un umbral sin evidencia; propón cómo acordarlo tras observar resultados.

## Entregable esperado

- Respuesta inicial directa: **¿puede una foto PNG ordinaria con referencia dar ancho, alto, profundidad y volumen reales de un mueble arbitrario?** Desglosa lo medible, estimable y desconocido, sin un «sí» genérico.
- Matriz comparativa de soluciones existentes con enlace exacto, estado de evidencia, licencias, soporte Flutter/Android, necesidad de hardware e imágenes importadas/PNG, requisito offline y esfuerzo de adaptación.
- Recomendación priorizada para un MVP útil **antes de pedir presupuesto**, con camino manual honesto si la medición 3D automática no se valida. Veredictos por escenario: una foto estática, varias vistas, sesión AR compatible, medición asistida y manual; distinguir cada dimensión y el volumen.
- Diseño y pasos verificables de la PoC, datos todavía no comprobados y riesgos de producto/privacidad. Cita fuentes primarias y fecha de consulta; separa «comprobado en documentación/código» de «probado en el Android real». **No digas que la app ya existe ni que la función automática está validada.**

## Sources

[1] https://developers.google.com/ar/develop/depth
[2] https://developers.google.com/ar/develop/java/depth/raw-depth
[5] https://github.com/IoT-gamer/flutter_measure_anything_app
[6] https://github.com/Qu4X/ReMeasure
[7] https://github.com/mostafa1075/Camera_Measure
[9] https://developer.android.com/media/platform/supported-formats
[10] https://developers.google.com/edge/litert/android/play_services
[11] https://github.com/Practical-CV/Measuring-Size-of-Objects-with-OpenCV
[12] https://github.com/rahulponnusamy/object-measurement
