# Sector deportivo y edificios 10–17

## Cambios visibles

- Cinco superficies deportivas conservan los contornos cartografiados en OSM:
  dos canchas de básquetbol en terracota, dos de tenis en azul verdoso y la
  cancha de fútbol en verde. Se añaden bordes y líneas blancas de reconocimiento.
- El estacionamiento entre el 10 y el complejo deportivo tiene superficie gris
  usando su polígono OSM. No se inventan plazas ni se cambian sus accesos.
- Referencias 11, 13, 14, 16 y 17 con los puntos del CSV aportado por el usuario.
  Se conservan los registros y fichas existentes de 10 y 12. No se superponen
  nuevos volúmenes a los cuerpos 11–13 ya presentes en el mapa base.
- La referencia 14 incorpora una ruka ilustrativa octogonal en tonos madera,
  paredes hasta 3,2 m y cubierta estilizada hasta 5,2 m. Radio máximo estimado
  de 6 m. Forma, altura y detalles son una aproximación visual, no un levantamiento.
- Se mantienen el blanco de los edificios y todos los ajustes del sector 1–7.

## Datos reales y decoración

Geometrías de superficies: © OpenStreetMap contributors, ODbL 1.0.

| Elemento | Way OSM |
| --- | --- |
| Básquetbol | 913274890, 913274891 |
| Tenis | 961151889, 961151890 |
| Fútbol | 185192132 |
| Estacionamiento | 1300139424 |

Los polígonos se exportaron con las coordenadas originales de la descarga OSM
existente, sin trazar los píxeles de las capturas de Google ni de la ilustración.
Conservan URL de fuente, versión y fecha de revisión. La marca de geometría
verificada indica contraste con esa fuente cartográfica, no medición en terreno.
Ver [licencia OSM](https://www.openstreetmap.org/copyright).

Las demarcaciones se calculan dentro de cada superficie para hacer reconocible
el deporte. **No son líneas reglamentarias ni posiciones verificadas**. Llevan
`kind: courtMarking`, `geometryVerified: false`, `illustrative: true` y referencia
al polígono padre. El cargador rechaza líneas sin cancha anterior, puntos fuera
de ella y segmentos que crucen sus límites. Los contornos son `sportsCourt` con
`geometryVerified: true`. Las etiquetas `access: private` se conservan donde OSM
las tiene; dibujar la cancha no garantiza permiso de acceso o disponibilidad.

La ruka usa `illustrativeBuilding`, `geometryVerified: false`, `illustrative: true`
y `heightEstimated: true`, igual que los modelos aproximados anteriores. No cruza
caminos, agua o edificios de la descarga OSM contrastada, pero eso no sustituye
un levantamiento real. La ficha de su referencia avisa de la aproximación.
Las zonas 14 y 16 no reciben nombres o funciones inventados.

## Organización

`assets/campus_visuals/registry.json` admite el formato anterior (un archivo por
campus) y ahora también una lista de sectores. Juan Pablo II carga los archivos
`san_juan_pablo_ii_sector_1_7.geojson` y `san_juan_pablo_ii_sector_10_17.geojson`.
Los IDs visuales deben ser únicos entre ambos; cada elemento debe corresponder
al campus solicitado. Las canchas se declaran antes de sus demarcaciones.

`CampusVisualRepository` combina y valida los sectores; `CampusMapView` utiliza
las mismas fuentes y capas existentes con nuevas capas deportivas. La propiedad
visual `finish` distingue madera y cubierta de la ruka sin cambiar el blanco de
los otros volúmenes. No se agregaron dependencias.

No se crearon entidades de Campus, accesos o nodos de navegación, ni se cambiaron
rutas, backend, frontend o base de datos. Todas las escrituras son de `src/mobile/`.

## Verificación

- Suite completa: **144 pruebas aprobadas**.
- Análisis de archivos afectados: **0 errores, 0 advertencias**, con cinco avisos
  de estilo preexistentes.
- Pruebas nuevas para combinar sectores, detectar IDs duplicados entre archivos,
  distinguir datos OSM de demarcaciones ilustrativas, rechazar líneas huérfanas
  o exteriores y mantener la independencia de campus y sectores anteriores.
- `dart format` y `git diff --check` correctos.

Hacer hot restart (`R`) y mover el mapa hacia el complejo deportivo. Comprobar
colores y líneas de las cinco canchas, estacionamiento, números 11–17 y ruka en
2D y 3D. Los números 14 y 16 son referencias sin entidad administrativa vinculada.
Los nuevos marcadores se ocultan si Campus devuelve una entidad a 15 m o menos,
sin inferir automáticamente su ID. Las superficies deportivas no se ocultan por
la existencia de una entidad, ya que constituyen solo la representación visual.

## Detalles pendientes

No se han recreado el arbolado denso, todos los jardines de la ilustración,
fachadas con columnas, mobiliario o cercos detallados. No hay geometrías
verificadas de esos elementos en los datos utilizados. Las alturas de los
edificios existentes siguen siendo las del mapa base.

El cargador Dart nuevo de etapas anteriores sigue ignorado por la regla raíz
`lib/`; al preparar un commit deberá incluirse explícitamente. No se cambió ese
archivo compartido ni se añadió nada al índice de Git.

## Correcciones tras la prueba visual

El mapa base mostraba volúmenes blancos sobre las dos canchas de tenis. Se
añadió una capa `ClipLayer` limitada al ámbito `basemap` y a los cinco polígonos
deportivos de OSM. No se ocultan edificios fuera de esas superficies ni modelos
propios. Las superficies y líneas deportivas se dibujan en el slot `top` para
evitar que las tapen las huellas 2D del mapa base. Si el SDK no permite el
recorte, se registra el error y el resto del mapa continúa funcionando.
Referencia oficial: [capas de recorte de Mapbox](https://docs.mapbox.com/mapbox-gl-js/example/clip-layer/).

La etiqueta 14 se separó 40 píxeles hacia arriba, exclusivamente en pantalla,
para dejar visible la ruka; no se alteraron sus coordenadas.

Tras esos ajustes se ejecutaron nuevamente 22 pruebas relevantes de datos
visuales, apariencia y navegación, todas aprobadas. La suite completa de 144
pruebas corresponde a la verificación previa de esta entrega.

## Resultado comprobado en la aplicación

Se inspeccionó la app Flutter real en Chrome después de la corrección de capas.
Las cinco canchas son visibles en 2D y 3D; los bloques del mapa base que tapaban
las canchas de tenis quedaron ocultos dentro de las superficies deportivas.
Los edificios 11–13 tienen una reconstrucción visual posterior. La ruka se distingue debajo del marcador 14.

- [Captura 2D](sector-10-17-2d.png).
- [Captura 3D](sector-10-17-3d.png).

Las capturas no muestran una reconstrucción completa del plano ilustrado: el
arbolado denso y los jardines finos siguen pendientes, como se indica arriba.

Actualización: [complejo 11–13 y ruka 14](complejo-11-13-y-ruka-14.md).
