# Editor de rutas (Beta) — Sprint 3

## Alcance y diagnóstico

Prototipo independiente del mapa principal, exclusivo de Administrador y con
persistencia **local**. Prioridad: San Juan Pablo II. No escribe en Campus
Service, frontend, base de datos ni API Gateway. No publica para otros equipos.
No cambia estilos, edificios, colores, laguna ni extrusiones del mapa principal.
Las capas de nodos, caminos y perímetro son herramientas visibles solo dentro
del editor. Se reutiliza `CampusMapView`, incluido su estilo actual.

Se revisó [NavegaUCT](https://teclab.uct.cl/~mgodoy2025/) como referencia conceptual
de herramientas de selección, creación y conexión. No se incorporó su código,
mapa estático, posiciones en píxeles ni datos de San Francisco.

El móvil ya tenía Dijkstra, búsqueda acotada de rutas alternativas simples,
evaluación de accesos múltiples, geometrías curvas, proyección GPS, confirmación
de acceso al segmento y detección de desvíos. No se creó otro motor.
`walking_directions.dart` ya usa **mapbox/walking**. El rodeo no se debía a un
perfil vehicular: recibía las posiciones de edificios, que no son puertas,
y dependía de la red que conoce el proveedor.

TI2 utiliza `src/frontend/src/views/MapView.tsx`,
`modules/map/CampusMapCanvas.tsx`, `campusMapUtils.ts` y `mapAdapters.tsx`
para obtener posiciones de Campus, crear marcadores y mover la cámara.
`services/campusService.ts` consulta los mismos contratos de Campus. En el
código revisado no se encontró un motor equivalente de grafos/Directions ni
`navigator.geolocation`/`watchPosition` que pudiera reutilizarse. Los objetos
latitude/longitude se convierten a `[longitude, latitude]` para el mapa,
igual que en el móvil. `campusMapUtils.ts:37` sustituye posiciones `(0,0)`
por coordenadas dispersas calculadas con un hash. Esto es un comportamiento
visual de la web, no una ubicación real; **no se reutilizó en el grafo**.
Pendiente TI2 (P1): mostrar ubicación no disponible/solicitar corrección de datos
en lugar de presentar puntos artificiales, especialmente antes de navegar.
No se modificó TI2.

Contratos existentes utilizados, mediante `CampusRemoteDataSource` y el cliente
HTTP con la sesión actual:

- `GET /api/campus/campuses`.
- `GET /api/campus/buildings?campusId={campusId}`.
- `GET /api/campus/buildings/{buildingId}/rooms`.

`src/backend/Services/Campus/Campus.Application/DTOs/RoomDTO.cs` proporciona
`id`, `buildingId`, `name`, `floor`; no incluye coordenadas de salas, pasillos,
puertas ni conexiones entre niveles. Los endpoints revisados no almacenan
grafos. No se inventó ninguno ni se modificó el backend.

## Acceso y ejecución

Ejecutar Flutter con el procedimiento habitual de Mapbox y el token que ya
utiliza el proyecto (`flutter run -d chrome --dart-define=ACCESS_TOKEN=TU_TOKEN_PUBLICO`). No guardar
un token en este documento ni en Git. Iniciar sesión con Administrador y abrir:

**Menú → Editor de rutas (Beta)**.

La ruta `/navigation-graph-editor` y la propia pantalla comprueban
`AppPermission.manageUsers` (Administrador). Estudiantes, profesores y
funcionarios no pueden abrirla. Las escrituras del repositorio también
comprueban el rol. Al cambiar/cerrar la sesión se retira la pantalla.
Es una restricción del cliente para este prototipo, no sustituye una futura
validación del servidor.

San Juan Pablo II se selecciona inicialmente; cada campus conserva archivos y
claves locales independientes. Otros campus permiten borradores, pero no
activación mientras no tengan un perímetro verificado en `NavigationSurvey`.
La herramienta 2D/3D cambia la cámara del editor, no el estilo cartográfico.

## Construir la red real

1. Elegir campus. Acercar el mapa al sector y preferir 2D para ubicar con precisión.
2. **Añadir**: pulsar sobre cada intersección, inicio/final de sendero o puerta
   comprobada. Las coordenadas proceden del punto pulsado, no de la ilustración.
3. **Seleccionar → nodo → Propiedades**: asignar nombre y tipo. Para una puerta,
   elegir **Acceso de edificio**, el edificio real del catálogo, tipo principal,
   secundario o accesible, entrada/salida y estado habilitado. Confirmar aparte
   la accesibilidad; no se deduce automáticamente del nombre.
4. **Conectar**: pulsar nodo inicial, los puntos intermedios de la curva sobre el
   mapa y el nodo final. Para cancelar un trazado pendiente, volver a seleccionar
   una herramienta. Dos líneas que se cruzan no quedan conectadas automáticamente.
5. **Seleccionar → camino → Propiedades**: definir tipo, sentido, accesibilidad,
   habilitación y descripción. La distancia no es editable: se calcula sumando
   Haversine sobre todos los segmentos. Una descripción de restricción no la
   hace cumplir: deshabilitar el tramo cuando no se pueda transitar.
6. Para una intersección nueva: seleccionar un camino, **Dividir camino** y pulsar
   en su interior (hasta 20 m de tolerancia). Se proyecta sobre su geometría,
   se crean dos conexiones, conservando sentido y propiedades. La operación
   aplica a caminos exteriores habilitados; los interiores se trazan con nodos
   intermedios explícitos. Si dos caminos deben cruzarse, ambos necesitan
   conectarse al mismo nodo real; no basta con superponerlos visualmente.
7. **Mover**: seleccionar nodo y pulsar nueva posición. Se actualizan las distancias
   asociadas y la posición del acceso. Los puntos intermedios de curvas existentes
   permanecen donde estaban: revisar/retrazar los tramos si ya no son correctos.
8. **Eliminar**: pulsar entidad y confirmar. Eliminar un nodo elimina también
   sus conexiones y su acceso. Deshacer/rehacer conserva hasta 100 operaciones.
9. En el menú ⋮, **Lista de nodos y caminos** permite seleccionar nodos
   superpuestos en distintos pisos. Sus propiedades muestran coordenadas;
   los caminos muestran su distancia.

El catálogo muestra exclusivamente edificios y salas que Campus Service realmente
entrega. Los números ilustrados 4, 5, 6, 9, 11, 13, 14, 15, 16 y 17 no deben
convertirse en IDs inventados. Consultar la auditoría existente y actualizar el
catálogo con TI2 cuando corresponda; el editor consulta nuevamente al abrirse
o cambiar de campus. Que Mapbox no dibuje un edificio no impide asociar accesos
a su registro real de Campus.

No confundir los volúmenes ilustrativos del mapa con huellas topográficas ni
con obstáculos validados. El usuario debe contrastar puertas, senderos, barreras,
horarios y transitabilidad sobre terreno o una fuente autorizada.

## Salas e interiores

Crear primero los accesos de edificio y los nodos interiores con el edificio real
asociado. Conectar únicamente pasillos comprobados del mismo edificio, usando
`corridor`/`indoor`. Para llegar a una sala, elegir tipo **Sala**, registro real y
piso de Campus; el formulario conserva el piso del registro. Los cambios de
nivel requieren aristas de escalera, ascensor o rampa. Para una rampa interior,
pueden utilizarse nodos de pasillo con tipo de conexión `ramp`.

No usar GPS para determinar el piso o inventar posición interior. El editor
permite incorporar coordenadas conocidas gradualmente. Al seleccionar una sala
en el buscador del mapa y pulsar Cómo llegar, se conserva su ID:
GPS → proyección confirmada → red exterior → mejor acceso → pasillos/niveles
registrados → sala. La búsqueda evalúa el costo completo, también con alternativas.
Si no hay conexión interior, termina en un acceso válido y muestra sala/piso y
**navegación interior no disponible**. Sin grafo activo, Directions conserva su
advertencia de llegada aproximada al edificio.

## Guardar, probar y activar

- Disquete o **⋮ → Guardar borrador**: guarda solo el borrador de este campus.
- Botón de ruta: probar entre dos nodos, o activar **Entre edificios** para
  obtener hasta tres alternativas entre accesos. El modo de nodos usa Dijkstra
  y estima tiempo a 1,3 m/s; el modo de edificios reutiliza el motor de alternativas
  y sus penalizaciones de escaleras/cambio de piso. Seleccionar cada chip para
  cambiar la ruta principal. Las alternativas conservan las líneas existentes.
- **Validar grafo**: revisar errores y advertencias.
- **Validar y activar localmente**: exige ausencia de errores y confirmar que se
  verificaron físicamente caminos y accesos. Reemplaza únicamente la copia activa
  de ese campus en este dispositivo/origen web. El borrador sigue independiente.
- **Desactivar red local**: vuelve a assets registrados o Directions aproximado.

La validación comprueba IDs, tipos, campus, referencias, salas/pisos, geometrías,
distancias, sentidos duplicados, cambios de nivel y perímetro. Detecta cruces con
la laguna OSM. Nodos aislados, componentes desconectados, edificios sin accesos
y accesibilidad sin confirmar generan advertencias: una red parcial puede
activarse, pero no inventará rutas para los sectores sin cobertura. Hace falta
al menos un acceso habilitado y una conexión. Muros, otras barreras, horarios,
pendientes y permisos de paso requieren revisión manual; no se certifican con
esta validación.

La prioridad normal es: **red local activa → asset registrado → Directions**.
Si hay red activa pero no conexión válida, se informa el error; no se ocultan
segmentos faltantes con rectas ni con un supuesto recorrido interno de Directions.
Activar/desactivar invalida la ruta previa del mapa principal. Cambiar solo el
borrador no afecta las rutas de estudiantes.

GPS: se mantienen los permisos y seguimiento existentes, precisión máxima de
20 m, asociación de hasta 5 m con segmentos exteriores y confirmación de acceso
sin obstáculos. El origen se proyecta sin dibujar un conector GPS inventado.
Las desviaciones requieren muestras sostenidas y un intervalo entre recálculos.
Con GPS impreciso/no disponible, puede probarse o escogerse un origen de edificio
manualmente; no se inventa una conexión a través de obstáculos.

## JSON y distribución

**Importar JSON** usa el selector de archivos y valida versión, estructura y
campus antes de reemplazar el borrador (se puede deshacer). Un archivo inválido
conserva el borrador previo. Máximo 5 MB. **Exportar JSON** abre el guardado/
descarga del sistema. Exportar no guarda borrador ni activa ni publica.

Formato `formatVersion: 1`, `campusId`, `version`, `nodes`, `edges`, `accesses`.
Coordenadas WGS84. Geometrías: lista de puntos intermedios `[longitud, latitud]`,
ordenados desde `from` hacia `to`, sin repetir los extremos. Nodos añaden `name`
opcional. Aristas añaden `id` y `description`; `costMeters` procede del trazado.
Accesos añaden `kind` (`main`, `secondary`, `accessible`). Se admiten versiones
anteriores del motor sin `formatVersion`/IDs de arista, asignándoles IDs al importar.
No importar coordenadas en píxeles de NavegaUCT.

Para distribución oficial posterior, revisar el exportado, incorporarlo a
`assets/navigation/campuses/` y registrar `{ "campuses": { "ID-REAL": "archivo.json" } }`
en `registry.json`. Requiere recompilar/distribuir la app. El registro actual
sigue vacío: **no se creó ni activó automáticamente una red de producción**.
`assets/navigation/drafts/` sigue siendo material de revisión, sin accesos
inventados ni activación automática.

El repositorio local utiliza almacenamiento de la aplicación y claves separadas
por campus para borrador y activo; sobreviven al reinicio/cierre de sesión.
En web dependen del navegador/origen/puerto. Borrar datos o desinstalar puede
perderlos: exportar copia. No se sincronizan entre usuarios/dispositivos.

## Arquitectura y archivos

Creaciones de esta implementación:

- `lib/application/navigation/graph_editor_draft.dart`: edición reversible y validación.
- `lib/data/services/local_navigation_graph_store.dart`: interfaz `NavigationGraphStore`,
  persistencia local, autorización de escritura, separación borrador/activo y notificaciones.
- `lib/data/services/navigation_survey.dart`: carga de perímetro/agua verificados para validar.
- `assets/navigation/campuses/juan_pablo_ii_survey.json`: perímetro OSM way 140002915
  y laguna way 91828438, atribución ODbL. Solo validación; no redibuja el mapa.
- `lib/presentation/screens/admin/navigation_graph_editor_screen.dart`: pantalla aislada.
- `test/graph_editor_draft_test.dart`, `test/local_navigation_graph_store_test.dart`,
  `test/navigation_graph_editor_widget_test.dart`: pruebas nuevas.
- Este documento.

Modificaciones de esta implementación:

- `campus_graph.dart`, `campus_navigation.dart`: metadatos compatibles, acceso al
  criterio de transitabilidad, asociación sobre plazas/atajos y destino de sala
  en las alternativas existentes. Sin segundo algoritmo ni coordenadas de producción.
- `campus_graph_repository.dart`: prioridad local y constructor `assetsOnly` para
  validar distribución sin plugins de dispositivo.
- `core/navigation/app_routes.dart`, `presentation/widgets/custom_drawer.dart`:
  acceso protegido al prototipo.
- `map_screen.dart`, `campus_result_detail.dart`, `building_detail_sheet.dart`:
  invalidación de rutas al activar y conservación de destinos de sala.
- `campus_map_view.dart`: callbacks y capas de herramientas condicionales, sin
  modificar la configuración estética normal.
- `pubspec.yaml`/`pubspec.lock` y registrantes móviles generados: `file_picker`
  para archivos reales de importación/exportación.
- `.gitignore` móvil: permite versionar `lib/` de Flutter pese a una regla
  genérica del repositorio raíz. No se modificó la configuración raíz.
- Pruebas de repositorio/borrador OSM adaptadas para verificar solo assets.
- `README.md` y `docs/red-peatonal-local.md`: acceso a la guía del prototipo actual.

Había modificaciones y archivos sin seguimiento anteriores a esta intervención,
incluidos modelos visuales, scripts y documentos fuera del móvil. No se borraron
ni sobrescribieron. No se hicieron commits, merges, push ni cambios de rama.

## Siguiente sprint: propuesta para TI2

Sustituir `NavigationGraphStore` por un adaptador HTTP, manteniendo motor y editor.
Los siguientes son **contratos propuestos, todavía inexistentes**, no rutas que
el móvil consuma actualmente:

- Obtener grafo publicado por campus: formato, versión, fecha, autor, ETag/revisión.
- Consultar/guardar borrador autenticado: validar campus, edificio, sala y roles en servidor.
- Validar/publicar explícitamente una revisión; control de concurrencia (`If-Match`),
  validación geométrica/transitabilidad y auditoría de cambios.
- Historial/restauración, permisos exclusivos de Administrador y acceso de lectura
  a la versión publicada para navegación, con caché offline y estado visible.
- Mantener IDs reales de campus/edificios/salas y accesos como entidades asociadas,
  sin sustituir la coordenada de referencia del edificio por su puerta.

Datos pendientes del equipo/levantamiento: accesos principales/secundarios y sus
sentidos; pasillos verificables, planos de pisos, salas posicionadas, escaleras,
ascensores, rampas, horarios y restricciones. Comenzar por 3–7–8–10 y comprobar
personalmente sus atajos. Los perímetros/laguna no bastan para certificar caminos.
La autorización del cliente es temporal; publicación y edición centralizadas
requieren autorización efectiva desde Campus Service.

## Verificación

Los resultados de la ejecución de pruebas, análisis y cobertura se registran al
final de este documento. Las pruebas de motor usan datos sintéticos aislados;
no requieren token Mapbox, GPS real ni conexión a servicios externos. Las pruebas
de widgets sustituyen solo la vista nativa por callbacks y mantienen sesión,
consumo simulado de Campus y persistencia fake. Falta validación de campo en
Juan Pablo II y prueba física de GPS/permisos y selectores de archivos Android/iOS.


### Resultado final de ejecución

- Dependencias: `flutter pub get --offline` completado; `file_picker 13.4.1` resuelto.
- `dart format`: archivos Dart de esta intervención formateados.
- `flutter test --coverage`: **160 pruebas aprobadas**, sin fallos (15 pruebas
  nuevas de edición/validación, persistencia y autorización/interfaz).
- `flutter build web --no-pub`: **compilación correcta**, salida `build/web`.
- `flutter analyze`: **0 errores, 0 warnings, 316 avisos informativos**
  (deprecaciones del SDK y reglas de estilo). Devuelve código 1 por esos avisos;
  el análisis todavía no está completamente limpio. No se realizaron cambios
  masivos para corregir estilo de todo el proyecto.
- `git diff --check`: sin errores de espacios.
- Verificación de alcance: los archivos modificados/creados por esta tarea
  pertenecen exclusivamente a `src/mobile/`; cambios previos externos conservados.

Cobertura real por líneas, obtenida de `coverage/lcov.info` sin excluir archivos
para elevar el porcentaje:

| Alcance | Líneas cubiertas / instrumentadas | Cobertura |
|---|---:|---:|
| Aplicativo completo instrumentado | 5786 / 13241 | **43,70 %** |
| Grafo/Dijkstra | 179 / 180 | 99,44 % |
| Navegación y alternativas | 438 / 465 | 94,19 % |
| Edición y validación del borrador | 288 / 309 | 93,20 % |
| Persistencia local | 49 / 53 | 92,45 % |
| Pantalla del editor | 302 / 665 | 45,41 % |

La cobertura global **no alcanza el objetivo del 75 %**. Faltan especialmente
pruebas de diálogos de edición/activación/importación/exportación y de otras
pantallas del aplicativo. Las pruebas del editor comprueban acceso por ruta y
directo para cuatro roles sin permisos, selección inicial de campus, creación,
conexión, división, selección del nodo creado, movimiento, deshacer, guardado,
recuperación y cierre de sesión sin requerir un token de Mapbox.

La prueba 3→10 y los recorridos interiores usan coordenadas sintéticas; no
representan una validación de esos recorridos sobre terreno. Para la revisión
manual final: crear dos accesos reales de edificios, conectarlos siguiendo el
sendero, guardar, probar alternativas, validar/activar y comprobar Cómo llegar
sobre el mapa principal. Deshabilitar un tramo y verificar que deja de usarse
solo tras activar la nueva copia; cambiar solo el borrador debe conservar la
ruta activa anterior. Exportar una copia antes de borrar datos de la aplicación.


## Ampliación: navegación desde fuera del campus

Ver [llegada peatonal mediante entradas del campus](navegacion-exterior-campus.md).
Reutiliza este grafo activado y compara el tiempo exterior más el interior.
