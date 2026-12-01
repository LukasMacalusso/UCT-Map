# Sector 1–7: primera entrega visual parcial

## Qué se puede ver

- Se conservan Mapbox Standard, los edificios 3D disponibles y la paleta aprobada.
- Los edificios 4, 5 y 6 tienen referencias numeradas en las coordenadas del CSV
  aportado por el usuario. No son entidades inventadas de Campus Service: al
  tocarlas se explica que su ficha administrativa y navegación no están disponibles.
- Si una entidad devuelta por Campus está a 15 m o menos de una referencia, se
  oculta esa referencia para reducir duplicados. Esta tolerancia no crea una
  asociación de IDs ni garantiza que ambas entidades sean el mismo edificio.
- El césped de la rotonda de entrada usa el polígono real OSM 362657027 con verde
  más definido y borde suave. La capa queda debajo de los elementos del mapa base.
- No se cambia el agua, sus límites, el grafo ni las rutas.

Solo se modificó `src/mobile/`. Los cambios preexistentes se conservaron. No se
modificaron datos de la BD, backend, frontend ni el índice de Git.

## Contraste de edificios

| Número | Marcador | Geometría y decisión |
| --- | --- | --- |
| 1 | Campus: FAAD | Ya se ve en la captura; OSM 780099054 figura como construcción. No duplicar ni inferir alturas. |
| 2 | Campus: Diseño | Ya se ve en la captura; contorno OSM 362657019 disponible para contraste. |
| 3 | Campus: Agustina Hidalgo | Ya se ve en la captura; falta confirmar la asociación y distribución completa de sus cuerpos. |
| 4 | Referencia del CSV | Sin contorno georreferenciado asociado con seguridad ni ID correspondiente en la revisión local. |
| 5 | Referencia del CSV | Sin ID asociado; no se ha verificado un contorno adicional ausente del mapa base. |
| 6 | Referencia del CSV: capilla | Contorno OSM 618957243 disponible. El punto del CSV cae dentro de él. Falta confirmar ausencia en el mapa base y vincular el registro real; no se superpone otro edificio. |
| 7 | Campus: Ricardo Ferrando | Ya se ve en la captura; OSM 90744874 permite contrastar su geometría. |

Las correspondencias numéricas usan el CSV y la referencia aportada, no una
numeración automática de OSM. Los nombres OSM y Campus pueden diferir.

## Fuente y archivos

- `assets/campus_visuals/registry.json`: registro independiente por campus.
- `assets/campus_visuals/san_juan_pablo_ii_sector_1_7.geojson`: un polígono de
  césped, tres puntos de referencia y el volumen ilustrativo del 4. WGS84, orden `[longitud, latitud]`.
- `assets/navigation/drafts/sector_1_7_buildings_review.geojson`: contornos OSM
  1, 2, 6 y 7 para revisión; no se distribuyen como nuevos edificios. Se mantiene
  `absentFromMapboxVerified: false` sin afirmar que faltan del mapa base.
- `lib/data/services/campus_visual_repository.dart`: carga y validación de los
  elementos visuales. No obtiene ni crea destinos del motor de navegación.

Geometrías: [OpenStreetMap contributors, ODbL](https://www.openstreetmap.org/copyright),
[rotonda](https://www.openstreetmap.org/way/362657027),
[capilla](https://www.openstreetmap.org/way/618957243). Se utilizó la descarga
georreferenciada documentada en `levantamiento-juan-pablo-ii.md`. Los archivos
conservan los IDs y versiones OSM y la procedencia de los puntos del CSV.

No se obtuvieron contornos de los píxeles del plano ni de capturas de Google.
La revisión de coordenadas no equivale a un levantamiento topográfico actual.

## Mantenimiento de capas

El cargador admite polígonos revisados de tipo `grass`, `garden`, `wood` o
`paving`, y puntos `buildingReference` explícitamente marcados como referencias.
Cada elemento requiere ID visual único, campus, procedencia, fecha y revisión.
Las referencias no admiten `buildingId`: su identificador visual nunca se envía
como ID de entidad a Campus ni al motor de rutas.

Solo el césped real de la rotonda tiene polígonos de paisaje para activarse.
El edificio 4 dispone además de un volumen ilustrativo expresamente autorizado.
No se poblaron los otros tipos con geometrías aproximadas. El sistema elimina
los elementos del campus anterior y descarta respuestas obsoletas. No vuelve a
cargar datos si únicamente se actualiza la ubicación GPS o una ruta.

## Capturas reales de la app

Se cargó la aplicación Flutter en Chrome con los datos del gateway local y se
revisaron los marcadores 1–7, el contorno de césped, el logo y la alternancia
entre 2D y 3D. Son capturas del mapa renderizado, no diseños simulados:

- [Vista 2D](sector-1-7-2d.png).
- [Vista 3D](sector-1-7-3d.png).

La captura 3D permite ver que la capilla 6 ya tiene un cuerpo en el mapa base;
faltaba identificarla con un número. No se creó un segundo volumen sobre ella.
Posteriormente se añadió un volumen **ilustrativo** para el 4, solicitado por el
usuario. Su contorno real continúa pendiente. Ver `edificio-4-ilustrativo.md`.

## Datos pendientes para completar la ilustración

1. Ortofoto o plano georreferenciado de uso autorizado para digitalizar el
   edificio 4, verificar los demás cuerpos y delimitar jardines y pavimentos.
2. Contornos y posición real de jardines/arbolado: OSM no contiene todos los
   detalles del plano. No se generan árboles en posiciones aleatorias.
3. Alturas verificadas para cualquier edificio nuevo que deba tener volumen.
   Los pisos provisionales del CSV no se convierten en metros. La excepción
   autorizada por el usuario es el volumen decorativo del 4, marcado como estimado.
4. IDs reales de Campus para las referencias 4, 5 y 6. Es una dependencia de
   datos de TI2; no se modificó el servicio para crearlos.

No se ha completado una reconstrucción fiel de edificios y jardines. La
infraestructura de capas y los datos verificados de esta entrega permiten
incorporar esos detalles progresivamente sin cambiar las rutas.

## Validación y prueba manual

- Suite completa: **138 pruebas aprobadas**.
- Análisis de archivos intervenidos: **0 errores y 0 advertencias**, con avisos
  de estilo preexistentes.
- Las pruebas nuevas cubren aislamiento por campus, deduplicación, referencias
  sin IDs falsos, procedencia, geometrías inválidas y carga de los assets reales.
- `flutter pub get --offline`, formato y `git diff --check`: correctos.

Hacer hot restart (`R`), abrir Juan Pablo II y acercarse a los edificios 1–7.
Comprobar números 4, 5 y 6 y sus mensajes al pulsar, el césped de la rotonda,
las fichas existentes de 1, 2, 3 y 7, y la selección de otro campus sin referencias
residuales. Alternar 2D/3D y verificar que las rutas existentes no cambien.

La regla raíz preexistente `lib/` ignora el nuevo cargador Dart. Debe incluirse
explícitamente al preparar un commit; no se modificó el `.gitignore` compartido.
