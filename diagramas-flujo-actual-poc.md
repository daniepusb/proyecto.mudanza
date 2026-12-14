# Flujos y estados de la PoC Mudanza 0.1.0

Diagramas editables en Mermaid de la **implementación actual**, para revisar la interfaz y evolucionarlos en versiones futuras. No representan la v1 aspiracional ni el tutorial pendiente. Contrastados con `app/lib/main.dart`, `app/lib/domain/inventory.dart`, `app/lib/domain/measurement.dart` y `app/lib/data/local_store.dart`. La ruta manual no exige foto; la foto solo permite estimar un **tramo visible** mediante cuatro puntos, sin detectar automáticamente muebles, referencias ni profundidad oculta.

## Flujo de usuario actual

```mermaid
flowchart TD
    A["Abrir Mudanza"] --> B{"¿Carga el inventario local?"}
    B -- No --> E["Mostrar error y Reintentar"]
    E --> B
    B -- Sí --> C["Ver inventario, total conocido y comparación C1/C2/C3"]
    C --> D{"Acción"}
    D -- Añadir --> F["Nuevo mueble"]
    D -- Tocar mueble --> G["Editar mueble"]
    D -- Eliminar --> X{"Confirmar eliminación"}
    X -- Cancelar --> C
    X -- Confirmar --> Y["Guardar inventario sin el mueble"]
    Y --> C

    F --> H["Escribir nombre"]
    G --> H
    H --> I{"¿Cómo introducir dimensiones?"}
    I -- Manual --> J["Escribir ancho, alto y fondo disponibles"]
    I -- Con foto --> K["Cámara, galería o URL HTTPS directa"]
    K --> L{"¿Imagen válida?"}
    L -- No --> M["Mostrar error; reintentar o usar entrada manual"]
    M --> I
    L -- Sí --> N["Elegir referencia física"]
    N --> O["Elegir dimensión visible"]
    O --> P["Marcar 2 puntos de referencia y 2 del mueble"]
    P --> Q{"¿Escala válida?"}
    Q -- No --> R["Reiniciar puntos, repetir o escribir medida"]
    R --> O
    Q -- Sí --> S["Mostrar estimación del tramo en el campo elegido"]
    S --> T["Revisar o corregir dimensiones"]
    J --> T
    T --> U["Guardar mueble"]
    U --> V{"¿Nombre y dimensiones introducidas válidos?"}
    V -- No --> W["Mostrar error y conservar editor"]
    W --> T
    V -- Sí --> C
```

Nota: el flujo de foto es opcional; también es posible guardarla sin medir. Si falla el guardado local, el editor permanece abierto con un error. Un mueble puede guardarse con dimensiones incompletas: simplemente no aporta volumen al total.

## Diagrama de secuencia actual

```mermaid
sequenceDiagram
    actor Persona
    participant UI as App Flutter
    participant Android as Cámara/Galería Android
    participant Web as Servidor de imagen pública
    participant Store as Almacenamiento local
    participant Medida as Cálculo de tramo visible
    participant Resumen as Resumen del inventario

    Persona->>UI: Abrir app
    UI->>Store: Cargar muebles y última referencia
    Store-->>UI: Inventario y referencia
    UI->>Resumen: Sumar volúmenes con tres dimensiones
    Resumen-->>UI: Total, incompletos, estimados y C1/C2/C3
    UI-->>Persona: Mostrar inventario y comparación orientativa

    Persona->>UI: Añadir o editar mueble
    Persona->>UI: Introducir nombre y medidas manuales (opcional)

    opt Añadir foto
        alt Cámara o galería
            UI->>Android: Solicitar imagen
            Android-->>UI: Archivo seleccionado o cancelación
        else URL HTTPS pública
            UI->>Store: Solicitar descarga validada
            Store->>Web: Descargar PNG/JPEG
            Web-->>Store: Imagen o error
        end
        opt Imagen válida recibida
            UI->>Store: Guardar copia PNG local
            Store-->>UI: Ruta de la copia
            Persona->>UI: Elegir referencia y dimensión visible
            UI->>Store: Guardar preferencia de referencia
            Persona->>UI: Marcar 4 puntos en la foto
            UI->>Medida: Calcular escala y tramo visible
            alt Escala válida
                Medida-->>UI: Medida estimada en cm
                UI-->>Persona: Mostrar medida para revisión/corrección
            else Escala inválida
                Medida-->>UI: Sin estimación
                UI-->>Persona: Reintentar puntos o introducir medida manual
            end
        end
    end

    Persona->>UI: Guardar mueble
    UI->>UI: Validar nombre y medidas introducidas
    alt Datos válidos y almacenamiento disponible
        UI->>Store: Guardar inventario local
        Store-->>UI: Guardado
        UI->>Resumen: Recalcular total y comparación
        UI-->>Persona: Volver al inventario actualizado
    else Datos inválidos o fallo de guardado
        UI-->>Persona: Mostrar error y mantener editor
    end
```

## Diagrama de estado actual — editor de mueble

```mermaid
stateDiagram-v2
    [*] --> Editando: Añadir o abrir mueble
    Editando --> ImportandoFoto: Cámara, galería o URL
    ImportandoFoto --> Editando: Cancelación o error
    ImportandoFoto --> FotoLista: Imagen válida guardada localmente
    FotoLista --> MarcandoPuntos: Elegir referencia y dimensión
    MarcandoPuntos --> MarcandoPuntos: Añadir punto / reiniciar puntos
    MarcandoPuntos --> FotoLista: Escala inválida
    MarcandoPuntos --> Revisando: Cuatro puntos y escala válida
    FotoLista --> Editando: Quitar foto
    Revisando --> MarcandoPuntos: Medir otro tramo
    Revisando --> Editando: Corregir medidas manualmente
    Editando --> Guardando: Guardar
    FotoLista --> Guardando: Guardar sin medir foto
    Revisando --> Guardando: Guardar
    Guardando --> Editando: Validación o guardado fallido
    Guardando --> [*]: Guardado correcto; volver al inventario
```

Los estados representan la experiencia del editor, no un autómata formal exhaustivo del código. En todo el flujo, las medidas numéricas estimadas cuentan en el total, las incompletas dejan un total parcial y la comparación C1/C2/C3 usa **solo volumen**, sin garantizar cabida física. El tutorial integrado y la detección automática siguen pendientes; no se han dibujado como funcionalidades actuales.
