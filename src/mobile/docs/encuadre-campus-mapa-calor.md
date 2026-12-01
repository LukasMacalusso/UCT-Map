# Encuadre del campus y mapa de calor

## Corrección

Campus Service entrega actualmente `zoom: 0` para San Juan Pablo II. El mapa
de calor utilizaba directamente ese valor y mostraba el planeta; el mapa
principal lo limitaba a 16, dejando una vista demasiado alejada. No se cambió
ese dato en Campus Service: el móvil aplica una política de cámara compartida.

- Mapa normal de Juan Pablo II: zoom inicial **17,3**, mínimo **17**, máximo **20**.
  Valores recibidos fuera del rango local, nulos o no finitos usan el inicial.
- Centro y límites: extensión del perímetro geográfico existente, con margen
  de **30 m**. Son límites de cámara rectangulares, no nuevos límites físicos
  del campus ni cambios al validador del grafo.
- Mapa de calor: encuadra el campus completo mediante Mapbox, con padding de
  **24 px**. Permite alejarse hasta su zoom de encuadre menos **0,25**, mantiene
  máximo 20 y restringe desplazamiento a los alrededores del campus.
- Los campus sin perímetro verificado mantienen sus áreas provisionales actuales.
  Se conservan inclinación, orientación, controles 2D/3D, estilos y datos.

Los conteos se actualizan sobre la fuente GeoJSON existente, sin reconstruir
el mapa ni centrar la cámara. Carga, errores y reintentos se muestran sobre el
mapa; un pie de altura estable evita cambiar su tamaño al pasar de vacío a datos.
Las respuestas de cámara y estilos anteriores se descartan al cambiar de campus.
Editar los parámetros de cámara del campus sí actualiza el encuadre; cambiar
solo el conteo no lo reinicia.

## Ubicación y rutas

Dentro del campus se mantienen los límites locales al centrar el GPS. Una
ubicación exterior conserva la libertad necesaria para mostrar su posición.
Las rutas internas se encuadran completas, permitiendo su zoom de conjunto sin
habilitar desplazamiento por todo el mundo. Las rutas exteriores mantienen la
amplitud necesaria para mostrar todo el recorrido. Cancelar o volver a centrar
el campus restaura la vista cercana y sus límites; no se sigue la cámara con
cada muestra de GPS.

No se modificaron coordenadas almacenadas, nodos, accesos, geometrías de caminos,
backend, frontend, colores, edificios, laguna ni capas cartográficas.

## Archivos

- Nuevo `lib/presentation/screens/map/campuses/campus_camera_policy.dart`:
  política compartida, zoom seguro y límites de presentación desde el perímetro.
- `san_juan_pablo_ii_map.dart`: zoom cercano predeterminado.
- `campus_map_view.dart`: cámara local, excepciones GPS/rutas y protección ante
  respuestas tardías.
- `admin_campus_screen.dart`: cámara del mapa de calor, conteos sin recreación
  del mapa y actualizaciones GeoJSON serializadas por instancia/estilo.
- Nuevos `test/campus_camera_policy_test.dart` y
  `test/campus_camera_widgets_test.dart`: política y pruebas de interfaz sin token.

## Comprobación manual

1. Reiniciar Flutter o hacer un reinicio completo de la aplicación.
2. Iniciar sesión como Administrador y abrir el mapa de calor de reportes u objetos.
   Debe mostrarse Juan Pablo II, incluso sin registros; no la Tierra.
3. Cambiar Reportes/Objetos y comprobar que se conserva la cámara. Cambiar de
   campus debe producir un encuadre nuevo, sin volver luego al anterior.
4. Abrir el mapa principal: comprobar que Juan Pablo II comienza más cerca y
   que al explorar se mantienen sus alrededores.
5. Desde fuera del campus, centrar la ubicación y solicitar una ruta. Debe verse
   completa. Cancelar debe volver al campus con zoom cercano y vista 3D.
6. Probar en teléfono y escritorio. El mapa de calor calcula su zoom a partir
   del tamaño disponible; no utiliza un zoom fijo que recorte el campus.

Las pruebas de widgets simulan el SDK para comprobar instrucciones de cámara,
encuadre con/sin registros en 390×844 y 1280×900, actualización de conteos,
cambio de campus, descarte de respuestas tardías, GPS exterior, rutas internas
y exteriores y retorno a 3D. La apreciación visual final debe revisarse con el
SDK real; las pruebas no requieren tokens ni GPS físico.


## Resultados de verificación

- `dart format`: seis archivos Dart intervenidos formateados.
- `flutter test --no-pub --coverage`: **181 pruebas aprobadas**, sin fallos;
  once pruebas nuevas de política de cámara e interfaz.
- `flutter analyze --no-pub`: **0 errores, 0 warnings, 336 avisos informativos**
  de deprecaciones/reglas de estilo. Código de salida 1 por esos avisos: el
  análisis aún no está completamente limpio.
- `git diff --check`: sin errores. Ningún cambio en backend ni frontend.
- Comparación con la versión previa: configuración estética del mapa de calor,
  colores, radios y umbrales de los conteos conservados.

Cobertura real, sin exclusiones añadidas para aumentar el resultado:

| Alcance | Líneas cubiertas / instrumentadas | Cobertura |
|---|---:|---:|
| Aplicativo instrumentado | 6792 / 13688 | 49,62 % |
| Política compartida de cámara | 49 / 49 | 100 % |
| Administración de campus | 216 / 468 | 46,15 % |
| Vista de Mapbox | 152 / 605 | 25,12 % |

La cobertura global sigue bajo el objetivo del 75 %. Los adaptadores nativos
se simulan en las pruebas; buena parte de la creación de capas cartográficas
requiere ampliar pruebas específicas o verificar con el SDK real.

Compilación final: `flutter build web --no-pub` completada correctamente en
`build/web`. También terminó correctamente la comprobación automática de
compatibilidad Wasm; no se cambió la tecnología ni el modo de distribución.
