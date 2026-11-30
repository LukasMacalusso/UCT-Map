# Complejo 11–13 y corrección de la ruka al 14

## Representación visual

- **11:** cuerpo frontal bajo con cubierta y pórtico de seis columnas. La
  extensión es ilustrativa, derivada del frente del bloque principal; no se ha
  medido su contorno real ni se asume una entrada navegable.
- **12:** cuerpo principal sobre el contorno OSM 185144730, cubierta dividida
  en tres franjas a dos aguas y seis lucernarios decorativos. Un cuerpo bajo lo
  conecta con el 13. La cubierta usa blanco y gris suave para distinguir planos.
- **13:** cuerpo sobre el contorno OSM 185144731, cubierta a dos aguas y banda
  amarilla suave en el frente orientado al sector deportivo.
- **Ruka 14:** se corrigen el nombre, número y modelo. El punto 14 conserva las
  coordenadas originales del CSV. El modelo se dibuja 9 m al norte de ese punto
  como ajuste visual para no tapar el sendero cartografiado; no se mueve un
  registro geográfico de Campus. Su etiqueta se separa 40 píxeles en pantalla.
- **17:** permanece como referencia de zona sin modelo ni nombre de ruka.

Las alturas son estimadas: 11 hasta 5 m, 12 hasta 9,9 m y 13 hasta 10,2 m.
La ruka mantiene sus proporciones estilizadas anteriores. Columnas, cubiertas,
ventanas, conexión y color de fachada están inspirados en las referencias del
usuario; no representan un levantamiento arquitectónico. No se trazaron
coordenadas a partir de píxeles de la captura satelital.

## Datos y relación con Campus

Los dos contornos principales provienen de OpenStreetMap y conservan su URL y
versión. Las alturas y detalles son aproximados, por lo que todos los volúmenes
mantienen `geometryVerified: false`, `illustrative: true` y
`heightEstimated: true`. `footprintSource` identifica la fuente utilizada; esa
propiedad no transforma extensiones o cubiertas derivadas en contornos medidos.
© [OpenStreetMap contributors, ODbL](https://www.openstreetmap.org/copyright).

Los modelos 11–13 llevan `replaceBasemap: true`. Una capa de recorte limitada a
`basemap` y a esos volúmenes evita superposiciones con los bloques anteriores.
El cargador exige procedencia para ese modo y conserva el modelo del 12 aunque
Campus ya proporcione su entidad, sin crear un segundo marcador ni un ID falso.
La ficha y el marcador del 12 siguen perteneciendo al registro real existente.
Las referencias 11 y 13 no se convierten en entidades administrativas.

Se comprobó que el cuerpo bajo del 11 y la cubierta de la ruka 14 no cruzan
caminos o agua en la descarga OSM utilizada. El contraste cartográfico no
certifica accesos, disponibilidad de pasillos o precisión en terreno.

## Alcance

Solo se modificó `src/mobile/`. No se modificaron backend, frontend, base de
datos, coordenadas de Campus, endpoints, roles ni cálculo de rutas. Los modelos
del 4, cafetería y 15 y las cinco canchas se conservan. No se crearon accesos o
conexiones interiores de navegación a partir de estos modelos decorativos.

## Validación

- Suite completa: **145 pruebas aprobadas**.
- Análisis de archivos afectados: sin errores ni advertencias; avisos de estilo
  preexistentes.
- Prueba de regresión: el modelo 12 se mantiene con su entidad existente; la
  ruka es 14 y no queda ningún modelo de ruka 17; no hay marcador duplicado 12.
- Se conserva la prueba de ocultar referencias genéricas cuando Campus incorpora
  una entidad cercana, para los modelos que no sustituyen el mapa base.
- Formato y `git diff --check` correctos.

Hacer hot restart (`R`), acercarse al complejo deportivo y alternar 2D/3D.
Comprobar el pórtico del 11, la cubierta del 12, la fachada amarilla del 13 y la
ruka junto a su etiqueta 14. La etiqueta 17 corresponde ahora a una zona aparte.

## Revisión en la aplicación real

Se cargó la app Flutter en Chrome y se inspeccionaron las cubiertas, el cuerpo
frontal y la fachada amarilla, conservando las canchas y las referencias 14 y 17
separadas. La ruka se muestra con el número 14.

- [Vista 2D](complejo-11-13-2d.png).
- [Vista 3D](complejo-11-13-3d.png).

Las fichas de referencia 11, 13 y 14 advierten que sus volúmenes son ilustrativos.
