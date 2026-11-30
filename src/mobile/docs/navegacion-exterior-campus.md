# Llegada peatonal desde fuera del campus — San Juan Pablo II

## Uso

1. En Administrador, importar el JSON `(3)` en **Editor de rutas (Beta)**,
   revisar, guardar y activar explícitamente en el mismo dispositivo/navegador.
   El archivo de Descargas no se modifica ni se publica automáticamente.
2. Permitir ubicación al navegador/dispositivo y activar el GPS. Estar fuera
   del campus ya no impide solicitar una ruta. Se conserva la precisión máxima
   de 20 m; una ubicación aproximada de navegador puede necesitar mejor señal
   o prueba en un dispositivo físico.
3. En el mapa principal, elegir edificio o sala y pulsar **Cómo llegar**.
4. Si se está fuera del campus y no junto a un tramo interno, se evalúa:
   **Mapbox Walking → entrada real del campus → grafo → acceso de edificio/sala**.
   Gana el menor tiempo total; una entrada más próxima puede resultar peor
   cuando su recorrido interno es más largo.
5. Los controles de rutas existentes muestran hasta tres alternativas; cambiar
   una actualiza distancia, tiempo, línea principal y acceso elegido. El texto
   distingue el recorrido exterior de Mapbox de los caminos propios del campus.
6. Al llegar a menos de 5 m del acceso elegido, con GPS suficientemente preciso,
   se ofrece confirmar acceso físico al camino y continuar por el grafo.
   Rechazar no elimina la ruta combinada ni repite el aviso continuamente.
7. Cancelar restaura la vista general/3D del campus y elimina las alternativas.

Si ya se está junto a un camino del grafo, se conserva la proyección GPS
existente, previa confirmación de paso. Estar dentro del perímetro pero fuera
de los caminos registrados se informa como cobertura faltante; no se usa
Directions para ocultar una desconexión del grafo.

## Continuidad y entradas verificadas

Solo se consultan entradas `campusEntrance` del campus seleccionado que tengan
una ruta interna válida al destino. Se respetan sentidos, accesos de edificios,
caminos deshabilitados y restricciones de accesibilidad. Un acceso de campus
no se transforma en un edificio ni requiere inventar IDs de Campus Service.

Mapbox ajusta los destinos a su propia red peatonal. La llegada exterior debe
coincidir con el nodo de entrada dentro de **1 m**. Diferencias submétricas
se normalizan al nodo; diferencias mayores descartan esa combinación y se
muestra la razón. No se dibujan rectas para completar enlaces desconocidos.
Si otra entrada es válida, se utiliza; si ninguna lo es, no se presenta una
ruta completa ficticia.

La consulta real a Mapbox entre los dos accesos del archivo `(3)` devolvió:

| Nodo de entrada | Ajuste informado por Mapbox |
|---|---:|
| `node-1796064525277000-7` | 3,27 m |
| `node-1796064528715000-8` | 0,28 m |

La segunda entrada cumple la tolerancia observada. La primera necesita revisar
el enlace real entre el camino del proveedor y el nodo, sin mover coordenadas
para forzar la validación. El ajuste se comprueba nuevamente para cada ruta;
esta observación no garantiza que todos los orígenes produzcan la misma llegada.
No se guardaron tokens ni coordenadas de una vivienda en esta comprobación.

El JSON proporcionado contiene 25 nodos, 39 aristas, 13 accesos y siete edificios
con accesos. La comprobación del motor encontró rutas desde ambas entradas hacia
los siete edificios. Una combinación agotó el límite de búsqueda de alternativas;
se conserva ese aviso y no se promete una búsqueda exhaustiva. Hay un nodo
peatonal aislado (`node-1796064587607000-13`); no se eliminó ni conectó automáticamente.

## Arquitectura y compatibilidad

- `campus_navigation.dart`: nuevo cálculo desde nodo real `campusEntrance`,
  compartiendo el buscador de alternativas con edificios/GPS. Las interfaces
  existentes de rutas entre edificios conservan sus resultados y comportamiento.
  Cola mínima estable para evitar ordenar todos los candidatos en cada expansión;
  se mantienen ausencia de ciclos y límite de 20 000 expansiones.
- `campus_arrival_planner.dart`: composición independiente del renderer. Recibe
  grafo, GPS, precisión y destino; devuelve alternativas, entrada, tramos exterior
  e interior, tiempos, distancias, avisos y estado de búsqueda limitada. Evalúa
  todas las entradas válidas, con hasta tres consultas exteriores simultáneas.
- `walking_directions.dart`: interfaz `ExteriorWalkingRouter` para inyectar
  respuestas verificables/fakes. Se conserva `mapbox/walking`, token existente
  y tiempo de espera de 15 s.
- `campus_geometry.dart`: funciones geométricas compartidas que antes residían
  en el editor; este las reexporta para conservar compatibilidad. `NavigationSurvey`
  permite consultar el perímetro sin depender del editor.
- `map_screen.dart`: adaptador común de presentación para rutas internas y
  combinadas, selección de alternativas, transición y recálculo. Los parámetros
  opcionales de inyección permiten probar GPS, servicio exterior y renderer
  sin token real ni dispositivos.

Se reutilizan el seguimiento GPS, la cámara que permite visualizar ubicaciones
fuera del campus, las líneas/colores actuales y el monitor de desvíos: tres
muestras sostenidas, distancia mayor a `max(25 m, 2 × precisión)` y al menos
30 s entre recálculos. No se mueve la cámara con cada actualización de GPS.
Cambiar de campus, cancelar o activar otro grafo invalida respuestas pendientes.

Los destinos de sala conservan ID y piso: se usan conexiones interiores reales
cuando existen. En su ausencia, el recorrido termina en una entrada válida y
se informa que la navegación interior no está disponible. Las rutas de Mapbox
sin grafo siguen mostrando su llegada aproximada al edificio.

No se modificaron backend, frontend, base de datos, estilos, capas visuales,
edificios ni assets del grafo. La persistencia y activación siguen siendo locales.

## Validación

Pruebas nuevas:

- `campus_arrival_planner_test.dart`: tiempo completo frente a proximidad,
  entradas desconectadas, sentidos, puertas bloqueadas, continuidad, errores
  de proveedor, precisión, transición, salas y accesibilidad.
- `campus_arrival_map_test.dart`: recorrido desde fuera con GPS simulado,
  elección/cambio de entrada, transición confirmada sin avisos duplicados,
  cancelación y fallo exterior sin ruta ficticia.

Además se ejecutan las pruebas existentes de grafo, editor, búsqueda y permisos.
Las fixtures son sintéticas y no se incorporan a los assets de producción.
Los resultados finales de ejecución se añaden a continuación.


### Resultados de esta implementación

- `flutter pub get --offline`: dependencias resueltas, sin nuevas dependencias.
- `dart format`: fuentes y pruebas intervenidas formateadas.
- `flutter test --no-pub --coverage`: **170 pruebas aprobadas**, sin fallos;
  incluye diez pruebas nuevas (ocho de motor/composición y dos de interfaz).
- `flutter build web --no-pub`: **compilación correcta** (`build/web`).
- `git diff --check`: sin errores. Backend/frontend permanecen sin cambios.
- Comprobación del JSON `(3)` con el motor real: ambas entradas alcanzan los
  siete edificios con accesos (14 combinaciones), sin alterar el archivo.
- Consulta de Directions real limitada a los dos accesos: estado `Ok`, con los
  ajustes de 3,27 m y 0,28 m documentados anteriormente.

Cobertura por líneas, sin exclusiones para elevar el porcentaje:

| Alcance | Líneas cubiertas / instrumentadas | Cobertura |
|---|---:|---:|
| Aplicativo instrumentado | 6378 / 13496 | **47,26 %** |
| Motor de navegación compartido | 494 / 520 | 95,00 % |
| Composición exterior + grafo | 101 / 103 | 98,06 % |
| Orquestador del mapa | 407 / 688 | 59,16 % |

La cobertura global sigue por debajo del objetivo del 75 %. Quedan pendientes
pruebas físicas desde una ubicación exterior, precisión/permisos GPS de cada
plataforma y confirmación de la transitabilidad de los accesos. Los tests no
usan ubicaciones reales de usuarios ni tokens de Mapbox.

Análisis final: `flutter analyze --no-pub` terminó con **0 errores, 0 warnings
y 325 avisos informativos** (deprecaciones del SDK/reglas de estilo). Devuelve
código 1 por esos avisos; no es un análisis completamente limpio. Se repitió
secuencialmente tras un conflicto de caché al ejecutar herramientas Flutter en
paralelo. La compilación web y las 170 pruebas terminaron correctamente.
