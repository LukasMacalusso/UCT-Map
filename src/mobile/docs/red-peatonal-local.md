# Red peatonal local de desarrollo

Mapbox Directions utiliza `mapbox/walking` y actualmente recibe las coordenadas
de los edificios de Campus. Estas coordenadas no son necesariamente accesos.
La API ajusta esos puntos a su red disponible; la captura no permite afirmar
qué camino falta o por qué se eligió el rodeo.

El registro oficial `assets/navigation/campuses/registry.json` está vacío.
Solo se deben registrar archivos revisados y aprobados. El prototipo local se
describe en [Editor de rutas (Beta)](editor-rutas-beta.md); no hay sincronización
ni publicación remota. Si existe una red para el campus, las
rutas entre edificios usan sus accesos y no recurren a Mapbox ante una desconexión.
Si no existe, se conserva Mapbox Directions y su aviso de destino aproximado.

## Formato

Cada JSON contiene `campusId`, `version`, `nodes`, `edges` y `accesses`.
Coordenadas WGS84; puntos de `geometry` usan `[longitud, latitud]` y son
intermedios en dirección `from` a `to`. Las conexiones representan caminos
comprobados; `costMeters` se mide sobre el trazado, no sobre una línea recta.

Los nodos tienen `id`, `campusId`, `latitude`, `longitude`, `type` y,
opcionalmente, `buildingId`, `roomId`, `floor` y `accessible`. Los accesos se asocian a un
nodo `buildingEntrance` con el mismo `buildingId`; ambos deben coincidir en
posición (tolerancia un metro). El acceso incorpora `id`, `name`, `campusId`,
`buildingId`, `nodeId`, coordenadas, `floor` opcional, `enabled`, `canEnter`,
`canExit` y `accessible`. Una arista incorpora `from`, `to`, `costMeters`,
`bidirectional`, `enabled`, `accessible`, `type` y `geometry`.
Si no se conoce la accesibilidad, usar `false`.

Los nodos interiores (`room`, `corridor`, `staircase`, `stairs`, `elevator`,
`indoor`) deben indicar edificio. Solo pueden conectarse con nodos interiores
del mismo edificio o con su `buildingEntrance`. Para atravesar el edificio,
cada puerta debe tener un acceso habilitado con el sentido de entrada o salida
correspondiente; de otro modo la ruta no pasa por él.

## Mantenimiento de archivos

El nuevo [Editor de rutas (Beta)](editor-rutas-beta.md) permite construir, guardar,
importar, exportar y activar una red local desde Administrador. Los borradores
no participan en el cálculo hasta una activación explícita. Para la navegación,
la red local activa tiene prioridad sobre el registro de assets. El siguiente
procedimiento sigue vigente para distribuir archivos oficiales con la app.

1. Obtener coordenadas y conexiones de una fuente georreferenciada autorizada.
   Las coordenadas de Campus identifican edificios, no necesariamente puertas.
2. Mantener un JSON por campus con el formato anterior. Para agregar una
   intersección, dividir el recorrido en dos aristas que compartan un nodo real,
   conservar la geometría y recalcular ambas longitudes. Nunca unir caminos por
   cercanía sin comprobar la conexión física.
3. Asociar cada acceso confirmado al ID real de Campus y a su nodo de entrada.
   Verificar entrada/salida, horario, piso y accesibilidad. Al eliminar un nodo,
   eliminar o corregir sus aristas y accesos dependientes.
4. Revisar trazados, restricciones, componentes desconectados y pruebas antes
   de distribuir el archivo. Los datos de revisión permanecen en
   `assets/navigation/drafts/`, fuera del registro y de los assets distribuidos.
5. Tras la revisión y aprobación, copiar el JSON a `assets/navigation/campuses/`,
   asociar el ID del campus al archivo en `registry.json` y recompilar la app.
   Este paso distribuye el archivo; no modifica Campus Service.

Ejemplo de registro: `{"campuses":{"ID-REAL":"campus.json"}}`.
No añadir grafos sintéticos ni borradores pendientes. La procedencia y pendientes
del primer levantamiento están en `levantamiento-juan-pablo-ii.md`.

## Limitaciones

- Con una red registrada, el GPS debe tener precisión declarada de hasta 20 m y
  encontrarse a no más de 5 m de un segmento exterior habilitado. El usuario debe
  confirmar que puede acceder al camino sin obstáculos. La ruta dibujada comienza
  en la proyección: no se dibuja una unión directa desde el punto GPS, pues la
  proximidad no demuestra que no haya muros, edificios o agua entre ambos.
- El cálculo hacia salas existe en el motor si se cargan nodos y conexiones
  interiores; la pantalla todavía no inicia ese recorrido. Sin esos datos, el
  motor puede devolver el acceso y la app debe informar que el interior falta.
- No se ha implementado enlace entre Mapbox y una entrada de campus ni un editor
  gráfico. No se generan conexiones rectas artificiales para cubrir esos tramos.
- Para la red real hacen falta la posición exacta y permisos de acceso de cada
  entrada, intersecciones, trazados transitables, medidas, bloqueos, sentidos,
  accesibilidad y, para salas, pasillos y conexiones entre pisos verificadas.

El cargador rechaza aristas habilitadas cuyo costo sea inferior a la longitud
geográfica de su trazado (con una tolerancia del 2 % y 1 m). Esto detecta costos
físicamente inconsistentes, pero no demuestra que una arista sea transitable.
Se eliminan únicamente coordenadas consecutivas idénticas; no se suaviza una
curva sin conocer los obstáculos. Los tramos deben revisarse en terreno.

## Alternativas y tiempo

El motor enumera caminos simples por costo creciente hasta encontrar tres
alternativas suficientemente distintas, con un límite de 20.000 expansiones.
El aviso de búsqueda incompleta aparece si alcanza ese límite antes de obtenerlas.
Se considera que rutas con al menos 80 % de longitud compartida son similares.
La distancia es la suma de `costMeters` verificados; cada tramo usa 1,3 m/s,
15 s por tramo de escalera y 8 s por piso cambiado, configurables mediante
`WalkingOptions`. Cada arista puede agregar `penaltySeconds` no negativo para
una pendiente u otra condición conocida. Son estimaciones, no mediciones reales.

Para rutas desde GPS, tres actualizaciones fuera del umbral (25 m o el doble
de la precisión declarada, el mayor) solicitan un nuevo cálculo, con al menos
30 segundos entre intentos. El nuevo acceso al segmento requiere confirmación.
Las alternativas aparecen con tiempo en el panel y pueden seleccionarse allí.
La similitud se mide por aristas compartidas, por lo que dos aristas distintas
con geometría coincidente deben depurarse durante la revisión del grafo.
