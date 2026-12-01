# Resultado: retiro del editor y primer trazado de revisión

Fecha: 29 de noviembre de 2026.

## Implementado

- Retirados el acceso del menú Administrador, ruta de pantalla y pantalla Beta.
- Retirados el motor de edición, herramienta de terminal, almacenamiento local
  de grafos activados y sus pruebas exclusivas.
- Eliminada la dependencia `file_picker` y regeneradas las dependencias sin red.
- El cargador conserva únicamente el registro oficial de assets. Los datos
  previamente almacenados en dispositivos y archivos exportados no se borran.
- Conservados el motor de navegación, sus alternativas, la separación de
  edificios visuales, selección inicial de Juan Pablo II y funciones existentes.
- Preparado un borrador OSM con 11 senderos, 21 nodos, 19 aristas, geometría
  intermedia y procedencia por arista. Incluye tres componentes desconectados.
- Consultado el gateway local en modo lectura para cotejar IDs y coordenadas de
  los edificios 3, 7, 8 y 10. No se cambian coordenadas de Campus.

El borrador **no está activado**. Los accesos de edificios y atajos todavía
requieren verificación; no se sustituyen por puntos centrales o uniones rectas.
No se ha resuelto todavía el recorrido real 3 → 10 ni se atribuye un ahorro
ficticio. Mapbox Directions mantiene el comportamiento de alternativa existente
mientras no haya una red registrada.

## Archivos de esta etapa

Retirados:

- `lib/presentation/screens/admin/navigation_editor_screen.dart`
- `lib/application/navigation/graph_editor.dart`
- `lib/data/services/local_campus_graph_store.dart`
- `tool/campus_graph_editor.dart`
- `test/graph_editor_test.dart`
- `test/local_campus_graph_store_test.dart`
- `test/navigation_editor_screen_test.dart`
- `docs/editor-navegacion-beta.md`

Actualizados para retirar integración o dependencia:

- `lib/core/navigation/app_routes.dart`
- `lib/presentation/widgets/custom_drawer.dart`
- `lib/presentation/screens/map/widgets/campus_map_view.dart`
- `lib/data/services/campus_graph_repository.dart`
- `test/admin_campus_permissions_test.dart`
- `pubspec.yaml`, `pubspec.lock` y registro de plugins generado de macOS.

Algunos archivos vuelven a coincidir con Git al retirar el editor, por lo que
no aparecen como modificados en el estado final. Se conservaron las otras
modificaciones preexistentes.

Datos, documentación y prueba del levantamiento:

- `assets/navigation/drafts/san_juan_pablo_ii.json`
- `assets/navigation/drafts/san_juan_pablo_ii_osm.geojson`
- `assets/navigation/drafts/san_juan_pablo_ii_provenance.json`
- `docs/juan-pablo-ii-red-osm.svg`
- `docs/levantamiento-juan-pablo-ii.md`
- `docs/red-peatonal-local.md`
- `test/juan_pablo_ii_draft_test.dart`

## Validación

- Resolución de dependencias: `flutter pub get --offline`, correcta.
- Formato de archivos Dart intervenidos, correcto.
- `flutter test --no-pub --coverage`: **129 pruebas aprobadas**.
- Cobertura real de líneas: **4.935 / 11.727 = 42,08 %**, por debajo del 75 %.
- `dart analyze lib test`: **0 errores, 0 advertencias, 248 avisos de estilo**.
- `git diff --check`: correcto.
- Revisado visualmente el diagrama geográfico de la red OSM; los caminos
  conservan sus discontinuidades reales en los datos y no invaden los polígonos
  de agua/edificios cartografiados comprobados. No sustituye una revisión sobre
  ortofoto actual ni en terreno.
- Las pruebas del borrador verifican segmentos originales, longitudes,
  componentes separados, ausencia de puertas inventadas y carga compatible sin
  registro de producción. La suite conserva pruebas sintéticas del motor.
- No se probó GPS físico ni se validaron puertas en terreno en esta etapa.

Todas las operaciones de escritura de esta intervención se limitaron a
`src/mobile/`, incluidos archivos temporales, cachés y cobertura. No se
modificaron backend, frontend, base de datos ni apariencia cartográfica de
Mapbox. Sin commits, merges, cambios de rama ni push.

La regla raíz `lib/` de `.gitignore` ignora archivos Dart nuevos del motor y del
cargador. Continúan en disco y funcionan localmente, pero requerirán inclusión
explícita al preparar un commit. No se modificó ese archivo compartido ni el
índice de Git.

## Cómo revisar y continuar

1. Abrir [el diagrama](juan-pablo-ii-red-osm.svg) en el navegador y compararlo
   con los senderos verdes aportados. Los círculos son referencias de edificios,
   no puertas. El 4 procede del CSV, pendiente de registro en Campus.
2. Reiniciar Flutter y comprobar que el Administrador ya no ve el editor.
   La selección inicial del mapa sigue siendo Juan Pablo II.
3. Consultar [levantamiento y pendientes](levantamiento-juan-pablo-ii.md):
   registrar puertas, trazados faltantes y restricciones con coordenadas reales.
4. Incorporar solo datos comprobados al borrador, revisar accesos y conexiones,
   y aprobar el resultado antes de añadirlo al registro oficial. No existe
   publicación ni sincronización remota.
