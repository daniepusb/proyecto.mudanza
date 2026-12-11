# DAS — Documento de Arquitectura de Software · Mudanza

**Estado:** arquitectura v1 **cerrada a nivel documental**, con una condición de salida antes de prometer medición automática. Hay una [PoC Android implementada](app/README.md) y un APK local de prueba; **no** se han probado instalación ni precisión en un teléfono. Los componentes y modelos que siguen son arquitectura objetivo, **no** una descripción exacta de lo implementado. **Decisiones vigentes:** [`_project.md`](_project.md). **Investigación:** [`investigacion-viabilidad-tecnica.md`](investigacion-viabilidad-tecnica.md). **Flujo propuesto:** [`diagrama-flujo-v1.png`](diagrama-flujo-v1.png).

## 1. Problema y límites de la versión 1

La persona que se muda registra muebles y conoce **su volumen envolvente total estimado en m³ antes de solicitar un presupuesto**. La app muestra también una comparación volumétrica **orientativa** con Camión 1 (C1, 10 m³), Camión 2 (C2, 12 m³) y Camión 3 (C3, 20 m³), códigos ficticios basados en capacidades publicadas en España.[6] V1 **no** calcula precios, pide presupuestos, prueba que cada bulto atraviesa una abertura ni garantiza cabida. Su público es el particular, no el transportista. Flutter para Android primero; iOS/web son posibilidades futuras sin paridad prometida.

### Resultado técnico demostrado frente a objetivo no demostrado

- **Determinable por software:** dadas tres cotas positivas de un mueble, calcular `m³ = ancho_m × alto_m × profundidad_m`, sumar muebles completos y comparar cifras de capacidad. Esto es volumen de la **caja envolvente exterior** de cada mueble, no volumen material ni cubicaje físico efectivo.
- **Documentado, no probado para la app:** una referencia visible puede escalar longitudes compatibles geométricamente; una homografía corresponde a un plano y no recupera por sí sola el fondo no observado. Bajo hipótesis explícitas de caja, plano, pose y aristas extremas visibles puede ser posible inferir más de una cota en una vista; no para todos los muebles y fotos.[8][9]
- **Objetivo pendiente de PoC real:** obtener automáticamente ancho, alto y profundidad de cualquier silla/sofá/mesa/cama a partir de una sola foto PNG/JPEG, con cualquiera de las cinco referencias. No hay evidencia de precisión o generalidad suficiente para afirmarlo. Si falta una cota sustentable, no inventarla; ofrecer otra foto o entrada manual. El volumen del mueble queda no disponible hasta disponer de las tres.

## 2. Decisiones de arquitectura (ADR v1)

- **D1 — local primero:** procesamiento, inferencia si la hay, fotos persistidas, fichas, medidas y suma en el móvil. Sin backend, autenticación, telemetría propia ni API remota de medición. La **única red necesaria durante uso** será la descarga de la imagen cuya URL pública introduce el usuario. Camera/galería local, medición manual y lectura del inventario funcionarán sin red; hay que verificar excepciones de dependencias en la prueba de privacidad.
- **D2 — vía manual independiente:** el usuario puede crear y editar una ficha con tres medidas sin foto ni referencia y esa ficha cuenta. La automatización de fotografía aporta sugerencias **condicionales**, no es prerrequisito del inventario o del cálculo de m³.
- **D3 — motor intercambiable:** interfaz `MeasurementEngine` con implementaciones `Manual`, `Photo2DAssisted` experimental y una futura `LiveDepth` solo tras ensayo, compatibilidad y revisión de privacidad. V1 no dependerá obligatoriamente de ARCore. Una segunda foto ordinaria no equivale automáticamente a una reconstrucción métrica; si se investiga multivista, requerirá solapamiento/paralaje y escala.[10][11][15]
- **D4 — foto orientada por evidencia:** detectar referencia elegida y mueble, anotar eje/planos y puntos de medida; sugerir únicamente longitudes con escala y geometría defendibles. Tipo de mueble seleccionable/corregible manualmente; clasificación automática no se adopta como fuente de tamaño. Posible CV nativo y segmentación local se escogen **solo tras prueba**; no hay una biblioteca o fork validado como base integral.
- **D5 — resultado legible:** cada cota conserva número opcional, unidad, origen (`manual`, `foto_asistida`, `foto_automatica`), estado (`disponible`, `aproximada`, `no_disponible`), evidencia y fecha. No transformar una probabilidad de clase ni contorno 2D en una dimensión 3D.
- **D6 — comparación honesta:** permitir cotas aproximadas numéricas en el total con advertencia en ficha y resumen. Si algún mueble carece de volumen, el total es **parcial** y no se recomienda un camión como si el inventario estuviera completo. Si todos tienen volumen, resaltar la menor capacidad nominal suficiente, sin escribir que «todo cabe».
- **D7 — privacidad estricta:** no incluir un SDK que envíe imágenes o medidas fuera del dispositivo. LiteRT autónomo y modelo empaquetado son candidatos si hace falta ML; la variante de Google Play services procesa datos localmente pero sus términos explican contactos y métricas: no equiparar «inferencia local» con «cero tráfico».[12][13] Deshabilitar/excluir backups Android de fotos, fichas y preferencias y ensayar copia/restauración; la ubicación privada por sí sola no evita Auto Backup.[4]

## 3. Componentes y contrato

```text
Flutter UI (inventario, foto/PNG/URL, selector referencia, editor, resumen m³)
  → UseCases: AddFurniture / AcquireImage / Measure / EditDimensions /
               ComputeVolume / SummarizeInventory / CompareTrucks
    → ImageSource: AndroidCamera | SystemPicker | DirectImageUrl
    → ImageNormalizer: decode/orientation/alpha/limits/metadata
    → MeasurementEngine: Manual | Photo2DAssisted (PoC) | LiveDepth (futuro)
    → FurnitureRepository: fichero privado + DB local
    → PreferencesRepository: última referencia utilizada
    → TruckCatalog: datos locales C1/C2/C3
    → VolumeService: cálculo en metros y estado de completitud
```

Interfaz y datos siguen el patrón de separación UI/datos recomendado para Flutter.[1] Integraciones nativas Android por platform channels **solo** si futuras pruebas necesitan OpenCV, LiteRT o sensores; el dominio y sus cálculos quedan desacoplados para facilitar pruebas y otras plataformas. La PoC usa `image_picker`, `material_ui`, `path_provider` y `shared_preferences` con versiones fijadas en `app/pubspec.lock`; no implementa todas las interfaces y propiedades descritas en este DAS.

**Modelo objetivo posterior a la PoC:** ID, tipo y nombre editables, foto privada opcional, origen de foto (`camara`, `galeria`, `url` o ninguno), referencia usada (una de cinco), ancho/alto/profundidad en unidad explícita, origen/estado/evidencia por eje, volumen calculado o ausente, fecha de creación y edición. **La PoC solo almacena** ID, nombre, dimensiones opcionales, ruta de foto, bandera global de estimación y referencia opcional; usa preferencias locales serializadas, no SQLite ni evidencia por eje. El volumen se **recalcula** al rectificar una cota. Evitar redondear cotas antes del cálculo; redondear solo presentación.

## 4. Entradas, referencias y tratamiento de imágenes

- **Cámara/galería:** `image_picker` ya está integrado en la PoC. En Android las tomas de cámara pueden quedar en caché temporal: se copia una versión privada persistente de la app y se guarda la ruta asociada a la ficha.[2] El Photo Picker del sistema puede mostrar imágenes aportadas por proveedores en nube; *el origen seleccionado* no está bajo control de la app, aunque su medición y copia privada sean locales.[3]
- **PNG/JPEG:** soportar importación PNG desde galería o URL (Android incluye decodificador PNG)[7], y validar JPEG según compatibilidad. Decodificar contenido real, no extensión. Límite de bytes, píxeles y memoria; transparencia/alfa, rotación, recortes y ausencia de metadatos de cámara no deben crear escalas falsas. Normalizar para CV y re-encodear copia persistida sin metadatos sensibles, evaluando impacto en calidad; PNG puede llevar información auxiliar, no tratar `pHYs` como medida de un objeto.[16]
- **URL pública:** solo HTTPS directo a imagen válida, sin credenciales ni página HTML; la PoC rechaza redirecciones, destinos no públicos y contenido/tamaño inválidos. Descargar directamente en el móvil, guardar copia privada y procesarla ahí. Sin red, informar que URL nueva no está disponible, conservando el resto de funciones.
- **Referencias seleccionables y recordadas:** A4 210 × 297 mm; CD 120 mm diámetro; tarjeta formato ID-1 85,60 × 53,98 mm; regla 30 cm; cinta con **1 m visible y legible**. Permitir cambiar antes de cada medición. Para regla y cinta usar marcas legibles y tramo comprobado; para CD no igualar círculo inclinado a longitud frontal; tarjeta detectada por contorno/tamaño, no por texto. Recomendar cubrir datos personales: aunque el motor no los lea, quedarían visibles en la foto guardada.
- **Persistencia y borrado:** fotos normalizadas en directorio privado, fichas en SQLite u otra base local transaccional comparable a evaluar; preferencia de referencia local. Al borrar la ficha, borrar únicamente copia privada correspondiente y registro; conservar el original de galería. Backups: reglas para sistemas anteriores y posteriores a Android 12, nube y transferencia entre dispositivos, más prueba real.[4]

## 5. Flujo de usuario y reglas de cálculo

1. Crear ficha manual **o** seleccionar referencia y foto (cámara, galería, URL). La ficha manual no exige foto y **sí suma** si tiene las tres cotas.
2. Si hay foto, mostrarla, pedir/confirmar referencia y objeto; procesar localmente. Si no se identifica la referencia, comunicarlo, pedir repetir proceso y mantener edición manual. Si foto insuficiente, pedir otra con sugerencias generales **sin especificar ángulo**; no prometer que eso garantice una profundidad medible.
3. Presentar cotas obtenidas con origen y confianza, `no disponible` para las no justificables, y campos manuales siempre editables. Una aproximación numérica sustentada puede contar; si no hay fundamento, no sustituir por dimensión media de la categoría.
4. Convertir unidades a metros y calcular `V_mueble = ancho_m × alto_m × profundidad_m` **solo con tres cotas numéricas positivas**. Sumatoria `V_total_conocido = Σ V_mueble_disponible`, con contador de pendientes y estado `incompleto` si falta algún volumen. Señalar si el total incluye estimaciones inciertas.
5. Mostrar las tres capacidades y diferencia nominal, nunca equivalencia a una cotización ni a una prueba física de cabida. Antes de pedir presupuesto, el usuario puede revisar lista, fotos y cotas para comunicar **el volumen estimado**; no se presupone función de envío de presupuesto o exportación en v1.

## 6. Investigación y pruebas: puertas de salida

La investigación de fuentes y de código existente está en [`investigacion-viabilidad-tecnica.md`](investigacion-viabilidad-tecnica.md). Repositorios de medición con referencia examinado solo proporcionan 2D o requieren captura AR + profundidad, no una base fiable ya probada para los cuatro muebles/fotos importadas. No se ha compilado ninguno ni medido precisión en Android.

**PoC obligatoria antes de prometer automático:** en teléfono real, medir físicamente muebles representativos; recoger PNG/JPEG con las cinco referencias, distintas posiciones, iluminación y oclusión, casos sin referencia y varias vistas. Comparar por eje y m³ el valor y error, registrar porcentaje de fallos, latencia, memoria, evidencia de escala y necesidad de corrección. Probar camino manual, lectura de PNG desde galería y URL, modo avión y ausencia de salida de imágenes/medidas, copias Android y permisos. **Sin criterio numérico de error aún definido**: documentar resultados y decidir con Daniel el alcance preciso de la automatización.

**Entorno Mac mini actualizado:** Flutter 3.50.3 / Dart 3.14.3, Temurin JDK 21, Android SDK 37.2 y build-tools 37.0.0; `flutter test` y `flutter analyze` pasan y se compiló un APK local. `adb devices -l` sigue sin mostrar un teléfono. La compilación no prueba cámara, descarga ni precisión en el dispositivo.

**Cierre documental del DAS:** el diseño de v1 está definido **con rutas manual y foto condicionada** y con criterio explícito de no fingir una tercera cota. Permanecen como riesgos abiertos el método exacto y el error real de la medición automática; cerrar el documento **no valida** la meta de tres dimensiones desde una sola foto ni autoriza anunciar esa función. Si la PoC no la demuestra, hay que acordar la revisión de alcance de esa promesa antes de lanzar v1. El MVP puede abordar el inventario/volumen manual mientras se ensaya CV por separado.

## 7. Evolución deseada v2 (no especificación implementable aún)

Daniel quiere **confirmar si todos los muebles entran en un camión concreto** y recibir instrucciones de colocación y **orden de introducción**. Para diseñarlo harán falta cotas/forma y restricciones de cada bulto, interiores y puerta **reales**, obstáculos, orientaciones, trayectorias de paso, peso/carga útil, sujeción y seguridad, además de tolerancias y pruebas de carga. El volumen agregado de v1 no basta. «Garantizar» es una aspiración condicionada a datos fiables y verificación física; si faltan, informar «no se puede certificar». Se diseñará en su propia fase sin retroceder ni mezclar este alcance con el MVP volumétrico.

## 8. Entrega de la PoC

Se fijaron dependencias/SDK, pasaron pruebas automatizadas y se verificó firma/manifiesto del APK local; la firma es la **clave debug** de la plantilla y no es una firma de distribución. El repositorio propio está en [`_project.md`](_project.md); no hay CI configurada. La prueba en Android real corresponde a Daniel tras recibir el APK por este chat y **sigue pendiente**. Compilar en la nube sería una posibilidad para el **código**, no para subir fotos del usuario.[5]

## Sources

[1] https://docs.flutter.dev/app-architecture/guide
[2] https://pub.dev/packages/image_picker
[3] https://developer.android.com/training/data-storage/shared/photo-picker
[4] https://developer.android.com/guide/topics/data/autobackup
[5] https://docs.github.com/en/actions/tutorials/store-and-share-data
[6] https://estebanrivas.es/furgonetas/alquiler-furgonetas
[7] https://developer.android.com/media/platform/supported-formats
[8] https://www.robots.ox.ac.uk/ActiveVision/Publications/criminisi_etal_ijcv2000/criminisi_etal_ijcv2000.html
[9] https://raw.githubusercontent.com/opencv/opencv/4.x/doc/tutorials/features2d/homography/homography.markdown
[10] https://developers.google.com/ar/develop/depth
[11] https://developers.google.com/ar/develop/java/depth/raw-depth
[12] https://developers.google.com/edge/litert/next/android_kotlin
[13] https://developers.google.com/edge/litert/android/play_services
[15] https://colmap.github.io/tutorial.html
[16] https://www.w3.org/TR/png-3
