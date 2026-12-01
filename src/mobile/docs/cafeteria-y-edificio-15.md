# Cafetería (5) y conexión 15: modelos visuales

Se interpretó la referencia enviada por el usuario como la cafetería marcada
05 y el cuerpo de conexión señalado 15. Se mantienen el modelo del 4 y los
colores blancos ya aprobados.

- Cafetería: anclaje original del número 5 del CSV, cuerpo aproximado de
  36 × 20 m, altura 8,5 m, cubierta escalonada suave hasta 9,6 m.
- Conexión 15: trazado ilustrativo recto desde el extremo del modelo 4 ampliado
  hasta el lateral de la cafetería, sin el quiebre del primer diseño. Ancho aproximado de
  6,2 m y volumen elevado entre 5,2 y 7,5 m. No hay una medición real de su
  recorrido, altura o despeje.
- Nuevo marcador 15 y ficha de referencia. El 5 se identifica como cafetería
  según la imagen y el pedido del usuario; no se renombra ninguna entidad del
  backend. Las fichas de los modelos 4, 5 y 15 informan del carácter ilustrativo.

Los modelos utilizan la infraestructura visual existente, con
`kind: illustrativeBuilding`, `geometryVerified: false`, `illustrative: true`
y `heightEstimated: true`. Sus puntos de anclaje son los aportados por el usuario;
la forma, orientación, dimensiones, alturas y conexión son aproximaciones
visuales expresamente solicitadas, no datos geográficos verificados.

No se incorporaron nodos, accesos o conexiones al grafo ni se crearon IDs de
Campus Service. La conexión 15 no implica que exista una ruta transitable ni un
pasillo interior validado. Si Campus devuelve una entidad cercana al anclaje,
se ocultan conservadoramente las referencias y modelos correspondientes, sin
asignar IDs por proximidad. Las pruebas comprueban que incorporar la cafetería
no elimina por error el modelo 15.

Solo se modificó `src/mobile/`. No se modificaron backend, frontend, base de
datos, rutas, estilo de otros campus o edificios fuera de este sector. El
terreno y los caminos existentes permanecen visibles bajo la conexión elevada.

Para visualizar: hot restart (`R`), seleccionar Juan Pablo II, activar 3D y
acercarse al sector del 4 y 5. El número 15 queda en el anclaje original del CSV.

## Verificación

- 14 pruebas relevantes aprobadas.
- Análisis de archivos intervenidos: sin errores ni advertencias; cinco avisos
  de estilo preexistentes.
- Se cargó la aplicación real en Chrome con el gateway local y se revisaron
  los dos volúmenes, el encaje del 15 y sus marcadores en perspectiva 3D.
- [Captura real de la cafetería y la conexión 15](cafeteria-y-edificio-15.png).
- `git diff --check` correcto. No se hicieron commits ni cambios fuera del móvil.

Ajuste posterior: 4 ampliado y desplazado visualmente, y 15 recto.
[Captura del ajuste en 3D](edificio-4-y-conexion-15-ajustados.png).
9 pruebas del cargador visual aprobadas; `git diff --check` correcto.
