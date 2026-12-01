# Catálogo de TI2 y navegación por múltiples caminos

> Corrección de esperas: se midió el JSON `campus_855f802e-311d-418e-b1a3-80cc2c360625_graph (3).json` (25 nodos/39 aristas) con el motor Dart local: 3–111 ms por destino, sin agotar el presupuesto. Esta medición no determina por sí sola la causa exacta de la espera del navegador/dispositivo.
>
> Ahora se carga el grafo primero (máximo 4 s) y se distingue «Cargando red…», «Obteniendo ubicación…» y «Calculando recorrido…». El botón **Elegir entrada sin GPS** permite omitir la adquisición de ubicación. Si no se obtiene GPS en 8 s, o falla el permiso/proveedor, se ofrece seleccionar una entrada del grafo activo. La actualización del marcador deja de bloquear el cálculo (máximo 2 s, en segundo plano). Una respuesta GPS tardía no sobrescribe una selección manual. La selección manual es una vista previa desde una entrada real y no afirma que el usuario se encuentre allí. Dentro del campus se conserva el GPS real cuando está disponible y cumple precisión/conexión.
>
> Verificación de esperas: 20 pruebas focalizadas aprobadas; los 4 casos de widget se repitieron después de distinguir GPS no disponible de GPS bloqueado, todos aprobados. `flutter analyze --no-pub --no-fatal-infos`: 0 errores, 0 advertencias, 420 diagnósticos informativos. No se repitió la suite completa ni se recalculó cobertura para este ajuste.
>
> La distancia al campus no multiplica la complejidad del grafo. Todavía se requiere un grafo activado en el dispositivo/origen web y debe probarse la ubicación físicamente en la universidad. Al aplicar cambios durante una búsqueda pendiente, realizar **hot restart** y comenzar una nueva búsqueda.


> Actualización de alcance: desde fuera del campus, la pantalla principal ahora muestra exclusivamente entrada → destino. Se elige la entrada `campusEntrance` más cercana a la ubicación aproximada que tenga conexión con el destino. No se consulta Mapbox Directions para llegar desde el domicilio. Las secciones posteriores sobre llegada exterior progresiva describen el comportamiento anterior; el servicio y sus pruebas permanecen disponibles, pero ya no se usan automáticamente desde esta pantalla.
>
> La distancia y el tiempo comienzan en la entrada, no en el domicilio. Un GPS de precisión reducida sirve para ordenar entradas en esta vista previa, pero no se presenta como una posición interior fiable. Dentro del campus se conserva el requisito de precisión de 20 m y la proyección al camino verificado. Al llegar a la entrada elegida se ofrece confirmar la transición a GPS; mientras el usuario siga lejos no se recalcula por desviación de la vista previa. Se conserva la sala/piso y el aviso de navegación interior no disponible cuando corresponde.
>
> Análisis de esta actualización: 0 errores y 0 advertencias; permanecen 414 diagnósticos informativos de estilo/deprecaciones.
>
> Verificación de esta actualización: 30 pruebas de navegación y widgets aprobadas (incluye entrada más cercana, entrada desconectada, sala, GPS de 500 m de precisión para vista previa exterior, transición al llegar y ausencia de llamadas al proveedor exterior). Para probar: recargar Flutter, tener el grafo local activado con entradas de tipo **Entrada al campus**, seleccionar un edificio desde fuera y pulsar **Cómo llegar**.


Implementación del 30 de noviembre de 2026. Todas las modificaciones de archivos pertenecen a `src/mobile/`. Backend, frontend, Gateway, Docker y estilos de Mapbox permanecen intactos. No se realizaron commits, merges, push ni cambios de rama.

## Datos de `main`

Fuente: `src/backend/Services/Campus/Campus.Infrastructure/Persistence/CampusDbContextSeed.cs` en `origin/main`, commit `c81480211d87d1ce7c1c71147b5615e394e8bfd6`. Se extrajo un manifiesto revisable en `tools/data/campus_seed_main.json`, con commit y SHA-256 del archivo fuente. El seed original puede reemplazar el catálogo; **no se ejecutó ese seed**. Se incorporaron sus datos mediante los endpoints administrativos existentes.

La herramienta `tools/campus_seed_sync.py` utiliza GET/POST/PUT de `/api/campus/categories`, `campuses`, `buildings`, `structures` y `rooms`. Reutiliza los IDs por nombre normalizado y ámbito real: edificios/estructuras por campus, salas por edificio. Una coincidencia ambigua o un conflicto de piso detienen la previsualización. No tiene operaciones DELETE. Conserva campos ajenos al manifiesto y los ajustes de cámara existentes.

| Entidad | Antes | Después | Creados | Actualizados |
|---|---:|---:|---:|---:|
| Categorías | 3 | 9 | 6 | 1 |
| Campus | 5 | 5 | 0 | 1 |
| Edificios | 15 | 46 | 31 | 7 |
| Estructuras | 8 | 19 | 11 | 0 |
| Salas | 167 | 293 | 126 | 0 |

Los IDs anteriores de las cinco colecciones se verificaron como subconjuntos de los IDs posteriores. San Juan Pablo II conserva el ID `855f802e-311d-418e-b1a3-80cc2c360625` y ahora contiene **17 edificios y 151 salas**. Los edificios y salas de prueba preexistentes se conservaron. El manifiesto de TI2 contiene 38 edificios y 277 salas; los totales de la tabla incluyen también los registros anteriores que no pertenecen a ese manifiesto.

Una segunda consulta obtuvo cero creaciones y cero actualizaciones para las cinco colecciones. Respaldo de los DTO previos, vista previa, registro de operaciones y catálogo posterior: `.dart_tool/campus-sync/20261130-195631-619142/`. Son archivos locales ignorados por Git. Este respaldo JSON del catálogo no sustituye un respaldo completo de PostgreSQL, Identity, Schedule o Incident.

Para revisar sin modificar datos, desde `src/mobile`:

```bash
python3 tools/campus_seed_sync.py
```

`--apply` requiere una sesión administrativa real, obtenida con correo y contraseña solicitados interactivamente, o las variables `UCT_CAMPUS_ADMIN_EMAIL`/`UCT_CAMPUS_ADMIN_PASSWORD`/`UCT_CAMPUS_ADMIN_TOKEN`. No guardar estos valores en el repositorio. `--extract --ref origin/main` vuelve a extraer el manifiesto; exige las cantidades esperadas y se detiene si cambia la gramática del seed.

## Diagnóstico de la espera

El proveedor exterior ya usa `mapbox/walking`, no navegación vehicular (`data/services/walking_directions.dart`). Sus tramos llegan hasta entradas reales de campus; los recorridos interiores se resuelven localmente. Antes se esperaban todas las peticiones exteriores de un lote, más la enumeración de caminos simples para obtener alternativas, antes de mostrar el recorrido. El botón de ubicación solicitaba otra lectura GPS y se volvía a leer el grafo activo.

En el frontend actual, `src/frontend/src/views/MapView.tsx`, `modules/map/CampusMapCanvas.tsx`, `hooks/useCampus.ts` y los DTO de Campus sirven como referencia para campus, selección, cámara, categorías y coordenadas. La revisión de `src/frontend/src` no encontró `navigator.geolocation`, `watchPosition` ni un cliente Directions reutilizable. No se atribuye al frontend un algoritmo que no existe en esta versión.

Los contratos reales de `BuildingDto` tienen `categoryId`, `categoryName`, `categoryIcon`, `openTime`, `closeTime`, `photoUrl` y coordenadas planas. Flutter ahora conserva esos campos y muestra horario/categoría conocidos. `RoomDto` mantiene edificio y piso; no proporciona un trazado interior verificado. Los números editoriales explícitos (`Edificio N` y alias conocidos de Juan Pablo II) prevalecen sobre el orden de la respuesta. Un marcador de Campus sustituye la referencia editorial del mismo número; los modelos ilustrativos actuales se conservan. No se cambiaron geometrías, colores, estilos ni alturas.

## Motor de navegación

`application/navigation/yen_paths.dart` implementa Dijkstra con cola de prioridad y Yen para obtener hasta tres caminos simples. Los arcos tienen identidad propia: dos aristas entre A y B pueden representar recorridos distintos. El presupuesto de expansiones es compartido por todas las búsquedas; se informa si se alcanza el límite. El costo considera metros / 1,3 m/s y las penalizaciones existentes. Los recorridos con demasiado tramo compartido se filtran; si solo existe uno, se muestra uno.

`CampusNavigationData` adapta el grafo existente a ese motor, conserva accesos de entrada/salida, restricciones, accesibilidad, salas y geometrías intermedias. La caché acotada de búsquedas pertenece a cada instancia del grafo. La pantalla mantiene la carga del grafo por campus y la invalida al activar/desactivar una red local. Un error de carga permite reintentar.

La ubicación reciente se conserva hasta 15 segundos si su precisión es de hasta 20 m. Las solicitudes GPS concurrentes comparten una lectura. Para **centrar la cámara**, una lectura fiable de hasta 60 segundos puede mostrarse como última ubicación mientras se actualiza en segundo plano; esa copia antigua no se usa para iniciar una navegación. Se revisan permisos/servicios y se limpia la caché ante errores y al volver a la aplicación.

`CampusArrivalPlanner.plans` emite la primera ruta completa de una entrada sin esperar a las demás. La interfaz muestra **Comparando alternativas…** y recomienda la menor duración total exterior + interior entre las respuestas disponibles. Si eliges una ruta manualmente, se conserva tu elección al llegar más respuestas. Cancelar o cambiar de destino impide que resultados antiguos reaparezcan. Las peticiones HTTP que ya salieron pueden finalizar en segundo plano; sus resultados se descartan.

Se mantienen las condiciones de seguridad geométrica: proyección GPS a un segmento a un máximo de 5 m, confirmación del acceso físico y diferencia máxima de 1 m entre la llegada exterior y el nodo de entrada. No se añadieron líneas para rellenar huecos ni coordenadas de producción inventadas.

## Uso del editor

1. Inicia sesión como Administrador y abre **Editor de rutas (Beta)**. Selecciona San Juan Pablo II y carga tu borrador o importa tu JSON anterior. Los grafos del formato 1 siguen siendo compatibles.
2. Menú de tres puntos → **Añadir referencia de edificio**. Elige un edificio de Campus Service. Se crea una referencia en sus coordenadas reales de catálogo. Solo puede haber una referencia por edificio.
3. Utiliza **Añadir** para marcar cada puerta real sobre el mapa. Selecciona ese nodo, abre sus propiedades y elige **Acceso de edificio**. Asocia el edificio correcto; configura nombre, entrada/salida, estado y accesibilidad confirmada. Repite para sus demás puertas.
4. Conecta las puertas con caminos realmente transitables. La referencia central **no se conecta físicamente**: representa al edificio y el cálculo evalúa sus accesos. No añade distancias interiores desconocidas.
5. Para varios caminos A → B: pulsa **Conectar**, toca A, pulsa sobre cada giro del primer recorrido y toca B. Repite desde A por otro trazado hasta B. No hacen falta nodos de grafo en cada curva; los clics intermedios se guardan como geometría de esa arista.
6. Si una curva debe convertirse en intersección con otro camino, selecciona su arista y utiliza la acción de dividir. Solo se divide esa arista; las paralelas conservan su identidad.
7. Pon una descripción distinta a cada recorrido. **Lista de nodos y caminos** permite seleccionar incluso trazados superpuestos, mostrando descripción, extremos, sentido y distancia. Editar o borrar afecta solo a la arista seleccionada.
8. **Probar recorrido** permite elegir nodos o referencias de edificios, con hasta tres alternativas. En modo entre edificios se evalúan sus entradas/salidas habilitadas. La referencia central se resuelve a accesos; no aparece como un tramo transitable.
9. Guarda el borrador, valida y activa localmente cuando hayas comprobado cada tramo. Exporta el JSON para conservar una copia. La activación sigue siendo exclusivamente local.

Un trazado repetido con el mismo sentido se rechaza aunque se añadan puntos colineales. La comparación geométrica usa una tolerancia de 1 m. Dos caminos opuestos unidireccionales son compatibles. Los cruces dibujados no crean conexiones automáticamente: deben compartir una intersección explícita. Las referencias lógicas no cuentan como nodos peatonales aislados.

## Datos aún necesarios

- Confirmar físicamente cada entrada/salida de los 17 edificios y asociarla al ID real; las coordenadas del edificio no son coordenadas verificadas de puertas.
- Revisar senderos, patios transitables, barreras, horarios y accesibilidad, especialmente los recorridos 3–7–8–10.
- Incorporar pasillos, escaleras, ascensores y salas únicamente con un levantamiento real. Mientras falten datos, la ruta termina en un acceso y muestra la sala/piso conocidos.
- Los grafos existentes no reciben accesos automáticamente por incorporar edificios nuevos. Se deben asociar en el editor y volver a validar.
- La unión exterior puede seguir fallando si Mapbox termina lejos del nodo: comprobar una entrada conectada a la calle, sin ampliar artificialmente la tolerancia.
- La velocidad y la primera respuesta de Mapbox dependen de red y distancia. La mejora permite usar antes una ruta completa; no convierte una respuesta HTTP lenta en instantánea.
- El registro de assets de navegación continúa vacío. No se distribuyó una red geográfica no verificada ni se reemplazó el grafo que guardaste en tu dispositivo.

## Archivos

Nuevos: `application/navigation/yen_paths.dart`, `application/navigation/building_reference_number.dart`, `data/services/recent_position.dart`, `tools/campus_seed_sync.py`, `tools/data/campus_seed_main.json`, `tools/tests/test_campus_seed_sync.py`, `test/parallel_navigation_test.dart`, `test/building_seed_contract_test.dart`, `test/progressive_arrival_map_test.dart` y este documento.

Modificados: `application/navigation/{campus_graph,campus_navigation,graph_editor_draft}.dart`, `data/models/building_model.dart`, `domain/entities/building.dart`, `data/services/{campus_arrival_planner,campus_visual_repository}.dart`, `presentation/screens/admin/navigation_graph_editor_screen.dart`, `presentation/screens/map/map_screen.dart`, `presentation/screens/map/widgets/{building_detail_sheet,campus_map_view}.dart` y `test/{campus_visual_repository_test,regression/report_tools_test}.dart`. Los prefijos de código corresponden a `lib/`.

El cambio en `.gitignore` y los archivos ajenos a `src/mobile/` visibles al inicio eran preexistentes y se conservaron.

## Verificación

- `dart format`: ejecutado sobre los archivos Dart modificados y creados.
- `flutter test --no-pub --coverage`: **549 pruebas aprobadas**. La primera ejecución detectó cuatro expectativas preexistentes de una misma prueba de heatmaps: `report_tools_test.dart` esperaba «en este campus», pero la pantalla ya decía «para este campus» en HEAD. Se actualizó únicamente esa expectativa y se repitió la suite completa, sin fallos.
- `coverage/lcov.info`: **11.373 / 14.588 líneas, 77,96 %**. Incluye la suite completa y las regresiones; no se excluyó código para mejorar la cifra.
- Casos nuevos: caminos paralelos con curvas, duplicados, sentidos, división, deshacer/rehacer, referencias centrales, Dijkstra/Yen, GPS reciente/impreciso/antiguo, solicitudes concurrentes, emisión progresiva, elección manual, cancelación y caché por campus; contrato de categoría/horario y conservación de modelos visuales.
- La prueba de widget usa respuestas exteriores controladas: muestra la primera ruta mientras las demás siguen pendientes, conserva una selección manual al llegar una ruta mejor, reutiliza GPS/grafo al repetir y descarta respuestas después de cancelar. No usa token real ni GPS real.
- No se validó caminando en el campus ni se midió la latencia real desde tu domicilio. Esas comprobaciones siguen siendo manuales.

Pruebas Python: `python3 -m unittest discover -s tools/tests -v` (4 casos: conservación de IDs/campos, idempotencia, previsualización, conflictos y cantidades del manifiesto).

Análisis final: `flutter analyze --no-pub --no-fatal-infos` terminó con código 0: **0 errores y 0 advertencias**, con 412 diagnósticos informativos de estilo y deprecaciones. No se deshabilitaron reglas ni se modificó la configuración compartida. El análisis sin `--no-fatal-infos` devuelve código no cero por esos diagnósticos informativos.

Compilación final: `flutter build web --no-pub` aprobada (73,8 s), salida `build/web`. La comprobación preliminar Wasm también terminó correctamente; no se cambió el objetivo de compilación ni se requieren tokens reales para esta verificación. Los microservicios permanecen activos y el Gateway local responde en `http://localhost:5000`, coincidiendo con `API_BASE_URL` del móvil.

`git diff --check` pasó. La auditoría de archivos nuevos y modificados quedó en `.dart_tool/campus-scope-audit.json`: código de TI2 sin cambios, rama `TI4-100/Campus-Services` conservada, sin archivos preparados para commit. La documentación describe la única actualización de prueba ajena a navegación (expectativa de texto del heatmap); no cambió la autorización ni la pantalla de heatmaps.
