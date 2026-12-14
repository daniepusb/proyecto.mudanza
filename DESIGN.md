---
version: alpha
name: Mudanza
description: Producto móvil sobrio y fotográfico, con pasos claros y resultados honestos.
colors:
  primary: "#006B61"
  onPrimary: "#FFFFFF"
  primaryContainer: "#DBF4F0"
  onPrimaryContainer: "#064942"
  canvas: "#F5F7F9"
  surface: "#FFFFFF"
  surfaceSubtle: "#ECF2F4"
  text: "#17252C"
  textMuted: "#52636D"
  border: "#8597A1"
  info: "#175B88"
  success: "#166545"
  warning: "#79520C"
  error: "#AA3038"
  canvasDark: "#10181D"
  surfaceDark: "#1A272E"
  surfaceRaisedDark: "#24343D"
  textDark: "#F3F7F9"
  textMutedDark: "#B9C9D0"
  borderDark: "#71858E"
  primaryDark: "#63E0D0"
  onPrimaryDark: "#082D29"
  primaryContainerDark: "#15453E"
  onPrimaryContainerDark: "#B9FAEC"
  infoDark: "#9ACDFF"
  successDark: "#8FE5B4"
  warningDark: "#FFD17B"
  errorDark: "#FFACB0"
typography:
  title:
    fontFamily: Roboto
    fontSize: 24px
    fontWeight: 700
    lineHeight: 1.25
  heading:
    fontFamily: Roboto
    fontSize: 20px
    fontWeight: 600
    lineHeight: 1.3
  body:
    fontFamily: Roboto
    fontSize: 16px
    fontWeight: 400
    lineHeight: 1.45
  bodySmall:
    fontFamily: Roboto
    fontSize: 14px
    fontWeight: 400
    lineHeight: 1.45
  button:
    fontFamily: Roboto
    fontSize: 16px
    fontWeight: 600
    lineHeight: 1.25
rounded:
  sm: 8px
  md: 12px
  lg: 16px
  full: 9999px
spacing:
  xs: 4px
  sm: 8px
  md: 12px
  lg: 16px
  xl: 24px
  xxl: 32px
components:
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.onPrimary}"
    rounded: "{rounded.md}"
    padding: "{spacing.lg}"
    height: 48px
  button-primary-dark:
    backgroundColor: "{colors.primaryDark}"
    textColor: "{colors.onPrimaryDark}"
    rounded: "{rounded.md}"
    padding: "{spacing.lg}"
    height: 48px
  button-secondary:
    backgroundColor: "{colors.primaryContainer}"
    textColor: "{colors.onPrimaryContainer}"
    rounded: "{rounded.md}"
    padding: "{spacing.lg}"
    height: 48px
  button-secondary-dark:
    backgroundColor: "{colors.primaryContainerDark}"
    textColor: "{colors.onPrimaryContainerDark}"
    rounded: "{rounded.md}"
    padding: "{spacing.lg}"
    height: 48px
  card:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text}"
    rounded: "{rounded.lg}"
    padding: "{spacing.lg}"
  card-dark:
    backgroundColor: "{colors.surfaceDark}"
    textColor: "{colors.textDark}"
    rounded: "{rounded.lg}"
    padding: "{spacing.lg}"
  field:
    backgroundColor: "{colors.surfaceSubtle}"
    textColor: "{colors.text}"
    rounded: "{rounded.sm}"
    padding: "{spacing.md}"
    height: 48px
  field-dark:
    backgroundColor: "{colors.surfaceRaisedDark}"
    textColor: "{colors.textDark}"
    rounded: "{rounded.sm}"
    padding: "{spacing.md}"
    height: 48px
  field-outline:
    backgroundColor: "{colors.border}"
    height: 1px
  field-outline-dark:
    backgroundColor: "{colors.borderDark}"
    height: 1px
  body-muted:
    backgroundColor: "{colors.canvas}"
    textColor: "{colors.textMuted}"
  body-muted-dark:
    backgroundColor: "{colors.canvasDark}"
    textColor: "{colors.textMutedDark}"
  note-info:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.info}"
    rounded: "{rounded.md}"
    padding: "{spacing.md}"
  note-info-dark:
    backgroundColor: "{colors.surfaceDark}"
    textColor: "{colors.infoDark}"
    rounded: "{rounded.md}"
    padding: "{spacing.md}"
  status-success:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.success}"
  status-success-dark:
    backgroundColor: "{colors.surfaceDark}"
    textColor: "{colors.successDark}"
  status-estimated:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.warning}"
  status-estimated-dark:
    backgroundColor: "{colors.surfaceDark}"
    textColor: "{colors.warningDark}"
  status-error:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.error}"
  status-error-dark:
    backgroundColor: "{colors.surfaceDark}"
    textColor: "{colors.errorDark}"
---

## Overview

**Estado:** propuesta de diseño y especificación para una futura implementación Android/Flutter; este documento **no describe una UI ya instalada**. Inspiración de alto nivel: de idealista, información escaneable y fotografía protagonista; de Telegram, navegación directa, controles compactos y jerarquía clara. No copiar marcas, iconos, pantallas, colores exactos ni recursos propietarios. Identidad propia de Mudanza: verde petróleo, superficies neutras, lenguaje tranquilo y cifras auditables. La fotografía es evidencia de una medida, no un adorno. La [lista de mejoras priorizadas](mejoras-interfaz-v1.md) describe la evolución funcional. [`tokens.json`](tokens.json) es una exportación DTCG generada desde el YAML de este archivo (`npx -y @google/design.md export --format dtcg DESIGN.md`); **este `.md` es la fuente**.

**Objetivo de la persona:** registrar un mueble, entender cómo se obtuvo cada cota y consultar el volumen orientativo antes de pedir presupuesto. Priorizar una sola tarea por pantalla y un único botón principal. Todos los ejemplos y etiquetas están en español. **V1 decidida:** a lo sumo una foto activa por mueble/cálculo, tomada con cámara o seleccionada de galería; sin URL. La entrada manual sin foto sigue disponible. Repetir la captura **sustituye** esa foto; nunca se combinan vistas para crear profundidad.

## Colors

Los valores normativos de las paletas clara y oscura están en el YAML anterior. Sistema claro: `canvas` para fondo general, `surface` para fichas y barras, `primary` para la acción principal, `text` para títulos y cifras, `textMuted` para ayuda, `border` para límites de controles. Oscuro: usar los correspondientes `canvasDark`, `surfaceDark`, `primaryDark`, `textDark`, `textMutedDark` y `borderDark`; el modo debe respetar la preferencia del sistema y permitir escoger **Sistema / Claro / Oscuro** cuando esa opción se implemente. No invertir imágenes de los muebles ni alterar la fotografía al cambiar de tema.

`info` comunica ayuda; `success`, un dato revisado; `warning`, una cifra **estimada** o pendiente de revisión; `error`, un fallo o una referencia inválida. El estado debe leerse **también en texto e icono**, nunca solo por color. No pintar de verde una estimación sin verificar. La elección visual claro/oscuro no modifica el origen ni la fiabilidad de las cifras.

**Contraste calculado para pares de texto propuestos (WCAG AA 4,5:1):** texto principal sobre superficie clara 15,70:1; secundario 6,24:1; blanco sobre botón claro 6,41:1; texto principal sobre superficie oscura 14,18:1; secundario 8,98:1; texto de botón oscuro 9,24:1. Los bordes de campos usan `border` sobre blanco (3,03:1) y `borderDark` sobre superficie oscura (3,97:1), para que el contorno perceptible no dependa de la sombra. **Esto es una comprobación de tokens, no una auditoría de pantallas reales, fotos o estados deshabilitados**; revalidar con fuentes escaladas, overlays, dispositivo y lector de pantalla.

**Sobre fotografía:** barra superior/inferior negra semitransparente o superficie opaca para texto y controles; si los puntos se dibujan encima de píxeles, usar centro sólido y doble contorno claro/oscuro, etiquetas con fondo opaco y línea de unión. Color sugerido de trazos: referencia blanca con trazo discontinuo; ancho turquesa `#52DDD0`, alto lavanda `#9FB6FF`, fondo ámbar `#FFD17B`. Añadir etiquetas `R`, `A`, `H`, `F` y numeración de extremos, no depender de esos colores. Comprobar contraste dinámico contra fotos claras/oscuras antes de aceptar la implementación.

## Typography

Roboto del dispositivo Android, sin descarga de fuentes. Tamaños del YAML en píxeles lógicos para el diseño; al pasarlos a Flutter, usar unidades lógicas para disposición y **respetar el escalado de texto del sistema**. Título 24/700, encabezado 20/600, cuerpo y acciones 16, explicación secundaria 14; la cifra en cm o m³ puede ir a 24/700 en un resumen, siempre con unidad junto a ella. Evitar microtipografía para instrucciones sobre foto; textos importantes nunca por debajo de 14.

Etiquetas claras: «Ancho · 82,4 cm», «Alto · No disponible», «Fondo · Estimación sin verificar». No sustituir unidades por iconos. Cada valor indica origen: `Manual`, `Medido con referencia`, `Estimado` o `Sin medida`. Si una cifra guardada perdió el respaldo de foto/referencia, mostrar `Revisar: foto cambiada` en lugar de presentarla como verificada. El total parcial dice explícitamente cuántos muebles carecen de volumen.

## Layout

Margen lateral 16, separación pequeña 8, separación de bloques 24, área táctil de controles de al menos **48 × 48 unidades lógicas**; no fijar altura de tarjetas con texto variable. Disposición de una columna para móvil estrecho; con pantallas grandes, centrar contenido y limitar el ancho de lectura, conservando el área de foto amplia. Barras y acciones inferiores respetan las zonas seguras de Android, teclado y gestos; no tapar el botón Guardar ni los puntos al ampliar fuente. Desplazamiento vertical natural, sin carruseles ocultos para completar el flujo.

**Mapa de pantallas propuesto (no implementado):**

1. **Inventario:** título «Mi mudanza», total conocido y aviso de estimación/incompletos, fichas con miniatura/nombre/ancho×alto×fondo, comparación C1/C2/C3 rotulada «solo por volumen», botón «Añadir mueble». Estado vacío con acción visible; errores con Reintentar.
2. **Nuevo/Editar mueble:** nombre, elección explícita «Medir con una foto» o «Introducir medidas manualmente»; para una foto, solo «Cámara» y «Galería». Una foto por ficha. El camino manual no exige referencia ni imagen.
3. **Cámara propia (propuesta técnica pendiente):** vista previa, guía de encuadre general, botón «Cuadrícula» (3 × 3, activa/inactiva) y «Linterna» (apagada/encendida/no disponible) cerca del disparador, más «Cancelar» y «Capturar». No superponer una cuadrícula a la imagen ya guardada. Si el dispositivo no admite luz continua, explicarlo y deshabilitar el control; flash de disparo y linterna continua son capacidades distintas. El selector externo de galería conserva su UI de Android.
4. **Referencia:** misma foto visible; tipo de referencia y longitud conocida; corrección/revisión de cuatro esquinas para A4 o tarjeta ID-1 cuando aplique, o dos extremos de un tramo realmente conocido para CD/regla/cinta. Mostrar «Referencia lista» solo tras validar puntos, escala y plano aplicable; guardar esa calibración **una vez para esta foto**. No inferir escala de texto, metadatos ni datos impresos de tarjeta.
5. **Dimensiones:** en pantalla separada, selector `Ancho / Alto / Fondo` con progreso `sin medir / estimado / revisado / no medible`; dos puntos de extremos **visibles** por eje, botón «Deshacer punto» y opción «No puedo medir este eje». Mantener la referencia sin pedir que se marque de nuevo por cada eje. Mostrar cálculo solo cuando los extremos y la relación geométrica con la referencia permiten justificarlo; la escala de un plano no justifica automáticamente los otros dos. Mantener acceso a entrada manual.
6. **Revisar y guardar:** foto, tres medidas con valor, unidad y origen, corrección manual por eje y volumen solo con tres números válidos. Si faltan cotas, mostrar «Volumen no disponible; el total del inventario será parcial»; si hay estimaciones numéricas, cuentan pero se etiquetan. Confirmar antes de reemplazar foto: conservar números manuales, marcar para revisión cualquier resultado derivado de la foto sustituida. Guardar o cancelar sin pérdidas accidentales.

Navegación propuesta: Inventario → ficha → (Manual → Revisar) o (Cámara/Galería → Referencia → Dimensiones → Revisar) → Inventario. Atrás vuelve un paso sin borrar foto, puntos ni campos; abandonar con datos sin guardar pide confirmación. Ayuda contextual, cuando exista, accesible desde cada pantalla propia, sin inventar capturas del tutorial antes de implementar las pantallas. Fotografiar otra vez reemplaza **la foto activa**, no añade una segunda vista al cálculo.

## Elevation & Depth

Tarjetas planas con borde visible y sombra muy suave opcional solo cuando hay separación real de superficies; en oscuro, distinguir superficie y elevada mediante `surfaceDark` / `surfaceRaisedDark`, no mediante grandes brillos. Barra inferior de acciones con borde superior y fondo opaco; nunca colocar texto crítico sobre foto sin fondo. Evitar degradados, vidrio translúcido y sombras decorativas en pantallas de medición: perjudican la lectura de puntos y de estados.

## Shapes

Radio 8 en entradas, 12 en botones y avisos, 16 en fichas; pastillas completamente redondas solo para chips de estado y controles de cámara. Puntos sobre fotografía con zona de arrastre amplia, centro pequeño y anillo exterior de contraste; al moverlos, ampliar el área de foto bajo el dedo para evitar oclusión. Mantener el contorno de referencia diferente (discontinuo) del de los ejes (continuo) y usar etiquetas de texto siempre.

## Components

- **Barra superior:** título breve, Atrás claramente etiquetado, acceso futuro a Ayuda; sin menú de opciones técnicas mezclado con la tarea principal. En cámara, texto/controles sobre una banda oscura legible.
- **Acción principal:** un botón por pantalla (`Continuar`, `Revisar medidas`, `Guardar mueble`). Deshabilitado solo con causa textual visible; el teclado no debe ocultarlo. Secundaria: `Volver`, `Medir manualmente`, `Cambiar foto`.
- **Selector de fuente:** dos acciones equivalentes «Cámara» / «Galería». **No mostrar URL en v1**. Cancelar cualquiera de ellas deja el formulario como estaba.
- **Tarjeta de mueble:** miniatura, nombre, medidas con origen y aviso `Total parcial` cuando proceda; eliminación con confirmación, no por gesto accidental.
- **Selector de referencia:** nombres y tamaños explícitos (A4 21 × 29,7 cm; ID-1 8,56 × 5,398 cm; CD 12 cm de diámetro; regla: tramo marcado visible; cinta: tramo marcado visible). La selección recordada es una preferencia para la próxima ficha, **no** reutiliza la calibración de píxeles de otra foto.
- **Herramienta de puntos:** a pantalla completa con zoom/pan que conserve correspondencia entre foto normalizada y coordenadas; encabezado que indique «Referencia» o el eje y extremos que toca marcar; `Deshacer` / `Reiniciar este eje`, sin borrar los otros ejes por accidente. Indicar «No medible desde esta foto» si falta extremo visible o escala geométricamente aplicable.
- **Estados de medición:** `Medido con referencia` solo para una geometría válida; `Estimado / baja confianza` con cifra si se puede defender; `Sin medida` sin número inventado; `Manual` después de que la persona escriba o corrija. Un número estimado **sí suma** al volumen si hay tres números; cada mueble incompleto **no** aporta volumen y se avisa que el total es parcial.
- **Avisos y errores:** texto breve con acción recuperable: «No pudimos validar la referencia. Ajusta los puntos o introduce la medida manualmente»; «No se ve el extremo del fondo: deja este eje sin medida o escríbelo tú». Las sugerencias de nueva foto son generales, sin imponer lado ni ángulo.
- **Privacidad:** «Cubre números y datos personales antes de fotografiar una tarjeta o DNI. La app solo usa su tamaño; lo visible permanecerá en la foto guardada». No pedir número de tarjeta, documento ni datos bancarios.
- **Camiones:** C1 10 m³, C2 12 m³, C3 20 m³; ficha con `volumen registrado / capacidad`, porcentaje solo cuando el total sea válido, aviso «Comparación orientativa: el volumen no garantiza que quepa físicamente». Si total parcial, no presentarlo como recomendación definitiva.

## Do's and Don'ts

- **Sí:** mantener el formulario manual independiente, recordar trabajo al retroceder, etiquetar incertidumbre, respetar tema del sistema y accesibilidad (TalkBack, foco, tamaño de fuente, orden de lectura, estado de linterna/cuadrícula anunciado).
- **Sí:** probar controles de cámara propia en hardware antes de prometer cuadrícula/linterna; el flujo actual delega la captura en `image_picker` y **no controla** esos botones en la cámara externa. Probar también el permiso de cámara y el caso de dispositivo sin linterna.
- **Sí:** separar lo observado (`dos extremos visibles`) de lo inferido; una tarjeta en un plano no mide el fondo oculto de otro plano. Revisar eficacia con muebles medidos físicamente y condiciones de imagen reales.
- **No:** añadir URL a la interfaz de v1, múltiples fotos activas por mueble, supuesta medición 3D universal, realidad aumentada, lectura de texto de tarjetas, garantía de cabida o tutorial con pantallas ficticias.
- **No:** asumir que este documento cambia el APK. Antes de implementar, actualizar manuales/diagramas históricos que todavía describen URL y comprobar que el diseño coincide con la versión compilada.
