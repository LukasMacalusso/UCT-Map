# Sprint 3: integración de Campus y navegación

## Contratos de TI2

- Campus: `GET /api/campus/campuses` y `GET /api/campus/campuses/{id}/map`.
- Edificios: `GET /api/campus/buildings` y `/api/campus/buildings/locations`.
- Estructuras: `GET /api/campus/structures` y `/api/campus/structures/locations`.
- Salas: `GET /api/campus/rooms`, `/api/campus/rooms/search?term=...`,
  `/api/campus/buildings/{buildingId}/rooms` y `/api/campus/rooms/{id}`.
- Categorías: `GET /api/campus/categories`.

Las rutas y sus parámetros deben verificarse contra los controladores de Campus.
Las salas devuelven `id`, `buildingId`, `name` y `floor`: no tienen coordenadas,
acceso ni geometría interior. La coordenada del edificio no acredita ser una entrada.
No hay un endpoint de red peatonal o navegación interior en los controladores revisados.

El frontend consulta esos servicios, selecciona edificios/estructuras y centra la
cámara. La búsqueda inicial de código no encontró una implementación equivalente
de geolocalización en vivo ni de rutas peatonales para reutilizar. El móvil dispone
de rutas exteriores mediante Mapbox Directions; no garantiza que su destino sea
una entrada verificada ni que el último tramo alcance una sala.

## Grafo local

`CampusGraph` implementa Dijkstra con costos no negativos y validación de campus,
nodos, aristas, dirección y accesibilidad. El algoritmo es independiente del mapa.
`nearestNode` identifica un nodo cercano sin añadir un segmento GPS ficticio.
El lector `fromJson` acepta `nodes` con `id`, `campusId`, `latitude`, `longitude`,
`type`, y opcionalmente `buildingId`, `roomId`, `floor`; y `edges` con `from`,
`to`, `costMeters`, `bidirectional` y `accessible`. La accesibilidad ausente se
considera no verificada. Los costos deben provenir de datos transitables medidos.

No se entrega ni se habilita un grafo de producción: faltan caminos peatonales,
entradas, conexiones, pisos, pasillos, escaleras/ascensores, accesibilidad y
coordenadas de salas verificadas. La proyección GPS sobre aristas, comprobación
de acceso y recálculo requieren esos datos. Los ejemplos de pruebas son sintéticos.

## Pendientes para TI2

1. **Alta** — Definir fuente y propiedad de la red de navegación y entradas
   verificadas por campus; el servicio actual solo entrega puntos de edificios.
2. **Alta** — Definir identificadores y relación de salas, pisos, pasillos y
   conexiones verticales, incluidos datos de accesibilidad. Sin ellos no se puede
   garantizar una ruta hasta una sala.
3. **Media** — `RoomController.Search` delega a `RoomHandler.SearchRoomsAsync`;
   confirmar comportamiento con mayúsculas, acentos y espacios. La normalización
   local no cambia los resultados que devuelve la búsqueda del servidor.
4. **Media** — Proporcionar límites geográficos oficiales de campus. Los límites
   rectangulares existentes del móvil son provisionales.

No se ha modificado código ni datos de TI2. Verificar permisos, GPS físico,
segundo plano, selección de sala, errores de red y regreso de cámara en dispositivo.
