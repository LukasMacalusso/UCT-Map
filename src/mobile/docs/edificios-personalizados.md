# Edificios ausentes de Mapbox

Campus Service suministra identificadores y coordenadas de edificios, pero un
punto no describe su contorno. El motor de navegación usa `buildingId` y los
accesos de su grafo; no depende de que exista un polígono visual en Mapbox.

`assets/campus_buildings/registry.json` está vacío. Sin un levantamiento
geográfico y una revisión del mapa base no se ha identificado qué edificios
faltan de forma concluyente. La captura aportada muestra caminos dibujados, pero
no es una ortofoto georreferenciada para crear contornos exactos. Ver la tabla
de registros 3, 7, 8 y 10 en `levantamiento-juan-pablo-ii.md`.

Para añadir un edificio visual:

1. Obtener su polígono de una fuente autorizada y georreferenciada; comprobar
   sus límites, licencia y correspondencia con el ID real de Campus Service.
2. Revisar en Mapbox que no esté ya representado y registrar la fecha de revisión.
   Esta comprobación es manual: el cliente no garantiza que Mapbox no incorpore
   el edificio posteriormente. Revisar el dato si cambia el mapa base.
3. Crear un GeoJSON `FeatureCollection` dentro de `assets/campus_buildings/`.
   Cada `Feature` usa geometría `Polygon` WGS84 `[longitud, latitud]`, anillos
   cerrados y propiedades `buildingId`, `campusId`, `source`, `reviewedAt`
   (fecha ISO), `geometryVerified: true` y `absentFromMapboxVerified: true`.
   No se infieren ni requieren alturas.
4. Vincular el nombre del archivo en `registry.json` al ID del campus y
   recompilar. El cliente solo dibuja polígonos con ID en los edificios que
   Campus Service devolvió para ese campus; rechaza IDs duplicados o geometrías
   sin las marcas de revisión. Los accesos se definen aparte en el grafo.

Los polígonos personalizados son superficies 2D de referencia, no modelos 3D
ni sustitutos de la revisión del terreno. La validación de formato no demuestra
que un contorno o una fuente sean correctos.
