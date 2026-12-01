# Edificio 4: volumen ilustrativo y edificios blancos

Tras el ajuste visual posterior, el modelo está desplazado 16 m al este y 10 m
al norte respecto al punto de referencia del CSV, que permanece sin modificar.
La ampliación se concentra en el cuerpo visual; no se mueve ninguna ubicación
de Campus ni se afirma haber verificado accesos reales del edificio 3.

El usuario solicitó expresamente una representación aproximada para llenar el
vacío del edificio 4, con altura similar a los vecinos. Esta autorización visual
no convierte el modelo en un contorno geográfico verificado.

- Centro: coordenada aportada para el 4 en el CSV.
- Cuerpo decorativo: 64 × 28 m, orientación aproximada de 40° desde el norte,
  altura estimada de 9,2 m. Tres relieves de techo llegan a 10,2 m.
- Forma, orientación, tamaño, detalles y alturas son **estimaciones visuales**.
  No se extrajeron dimensiones reales de la ilustración ni de una ortofoto.
- Los edificios de Juan Pablo II pasan de marfil a blanco `#FFFFFF`, conservando
  la iluminación de día y las sombras que diferencian caras y cubiertas.
- El 4 se ve como contorno en 2D y volumen en 3D; su número conserva la ficha de
  referencia, que informa de la aproximación del modelo.

Los datos están en el GeoJSON visual del sector, con tipo `illustrativeBuilding`,
`geometryVerified: false`, `illustrative: true` y `heightEstimated: true`.
Nunca reciben un `buildingId` inventado ni se incorporan al grafo o al registro
verificado de edificios. El cargador rechaza intentos de marcarlos como geometría
verificada y alturas negativas o superiores al límite visual permitido. Se ocultan
junto a la referencia si Campus devuelve una entidad próxima al anclaje; no se
asigna automáticamente un ID ni se afirma equivalencia por cercanía.

Se comprobó que la envolvente aproximada no cruza edificios, agua o senderos
presentes en la descarga OSM. Esto no garantiza precisión frente a estructuras
u obstáculos ausentes de esos datos. Sustituir el volumen cuando exista un
levantamiento real; no utilizarlo para calcular accesos o rutas.

Pruebas: 13 pruebas de datos visuales, apariencia y contornos aprobadas. Análisis
sin errores ni advertencias, con avisos de estilo preexistentes. Solo se escribieron
archivos de `src/mobile/`; backend, frontend y bases de datos permanecen intactos.

Para visualizarlo, hacer hot restart (`R`) y activar la vista 3D de Juan Pablo II.

Se comprobó la carga y el volumen en Chrome en vista 3D con el gateway local.
[Captura real del resultado](edificio-4-ilustrativo.png).

Ajuste posterior: 4 ampliado y desplazado visualmente, y 15 recto.
[Captura del ajuste en 3D](edificio-4-y-conexion-15-ajustados.png).
9 pruebas del cargador visual aprobadas; `git diff --check` correcto.

Último ajuste: 10 m adicionales al este respecto a la entrega anterior, sin
aumentar el tamaño. El desplazamiento visual total es 16 m al este y 10 m al
norte del anclaje original del CSV. Se reajustó el 15 conservando un solo tramo
recto. La posición final no cruza los edificios, calles, senderos o agua de la
descarga OSM contrastada. Esto no sustituye un levantamiento real de accesos.

Se revisó la aplicación real en Chrome en 2D: existe separación visible con el
camino lateral y el cuerpo de acceso que muestra el mapa para el edificio 3.
[Captura 2D de la posición final](edificio-4-desplazamiento-2d.png).
9 pruebas del cargador visual aprobadas. Sin modificaciones de coordenadas de
Campus, rutas, backend ni frontend.
