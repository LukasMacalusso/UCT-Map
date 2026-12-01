# Levantamiento de navegación: San Juan Pablo II

El registro local de Campus Service fue consultado el 29 de noviembre de 2026.
El campus utiliza el ID `855f802e-311d-418e-b1a3-80cc2c360625`. Los siguientes
puntos representan ubicaciones de edificios; **no están verificados como entradas**.

| Número en el CSV | Registro | ID local de Campus | Latitud | Longitud |
| --- | --- | --- | --- | --- |
| 3 | Agustina Hidalgo | `380dd6fc-d784-4c76-a197-c1bf7abc89d9` | -38.70387809540409 | -72.54874104840168 |
| 7 | Ricardo Ferrando | `39aea6f6-6cbf-4e6e-b437-7c4e4f6f0067` | -38.703081071947835 | -72.54920466606366 |
| 8 | Adalberto Salas | `1519ce41-b8c9-4772-bd6a-7b4d6bcd5019` | -38.70238907106198 | -72.54821132359 |
| 10 | WaldoMerchant | `70744be3-c795-4a40-813f-07b5121efb39` | -38.701950859757154 | -72.54752910719351 |

La numeración proviene de `uct_jp2_coordenadas_actualizado/edificios_pendientes.csv`;
los IDs deben cotejarse con Campus Service en cada entorno. El CSV advierte que
parte de la información de pisos es provisional. Los puntos no describen un
itinerario, acceso, pasillo o permiso de circulación.

Para comparar rutas reales 3–7–8–10, levantar en terreno las entradas y salidas,
intersecciones, senderos, atajos y restricciones de horario. Si se atraviesa un
edificio, verificar que las dos puertas y el pasillo sean transitables, su
dirección y accesibilidad. Registrar puntos WGS84 y trazados curvos con longitud
medida. Las conexiones de escaleras, ascensores y salas requieren además el
edificio y piso correctos. Confirmar cambios con el responsable del campus.

No se ha registrado una red oficial ni se ha medido una comparación real entre
Mapbox y el grafo. La cobertura de Mapbox en caminos interiores y restricciones
no se puede concluir solamente a partir de la captura.

## Borrador georreferenciado OSM

Se descargó la API pública de OpenStreetMap y se filtraron los senderos
`highway=footway` completamente interiores al perímetro del campus
[way 140002915](https://www.openstreetmap.org/way/140002915). Se conservaron
coordenadas originales y conexiones por ID de nodo compartido; no se unieron
cruces sin nodo común ni extremos cercanos. Se comprobaron cruces con el
perímetro y los polígonos OSM de edificios/agua disponibles. Esa comprobación
no detecta obstáculos ausentes de OSM ni demuestra accesibilidad actual.

Resultado: **11 vías, 21 nodos, 19 aristas y 1.253,09 m de trazado**, separados
en **tres componentes de 4, 15 y 2 nodos**. Las curvas mantienen los puntos
intermedios originales; las distancias se calculan mediante Haversine sobre
cada segmento. La accesibilidad queda sin acreditar (`accessible: false`).
Solo se incluyen senderos explícitos: se excluyen vías de servicio y
estacionamientos sin asumir que sean atajos peatonales.

Archivos de revisión:

- `assets/navigation/drafts/san_juan_pablo_ii.json`: grafo compatible con el motor.
- `assets/navigation/drafts/san_juan_pablo_ii_osm.geojson`: senderos y perímetro
  con IDs, versiones y etiquetas OSM originales.
- `assets/navigation/drafts/san_juan_pablo_ii_provenance.json`: fecha de consulta,
  URL, hash de respuesta, correspondencia de aristas y componentes conexos.
- [Diagrama de revisión](juan-pablo-ii-red-osm.svg): ubicación de la red OSM,
  contornos OSM como referencia y puntos de edificios. No altera Mapbox ni se
  utiliza como nuevo mapa de la aplicación. No es una ortofoto ni una validación
  física de los senderos.

Fuente: [API de OpenStreetMap](https://api.openstreetmap.org/api/0.6/map.json?bbox=-72.5515,-38.705,-72.543,-38.699).
© [OpenStreetMap contributors, ODbL 1.0](https://www.openstreetmap.org/copyright).
El plano oficial y las imágenes aportadas sirven para contrastar distribución
relativa y numeración; no se extrajeron coordenadas de sus píxeles.

## Accesos y recorridos pendientes

El borrador tiene `accesses: []`: la descarga no contiene nodos etiquetados
como entradas de estos edificios. Ningún punto central se convirtió en puerta.
Por ello **todavía no permite calcular rutas completas 3–7–8–10** ni comparar
sus distancias reales con Mapbox. No se asignaron los atajos verdes de la
imagen a segmentos de OSM sin comprobación geográfica.

| Recorrido | Estado | Dato necesario |
| --- | --- | --- |
| 3 → 7 | Pendiente | Puertas y conexión exterior verificadas de ambos edificios |
| 7 → 8 | Pendiente | Accesos y confirmación del recorrido peatonal entre ellos |
| 8 → 10 | Pendiente | Accesos y conexiones con la red cartografiada |
| 3 → 10 | Pendiente | Accesos extremos y atajos interiores georreferenciados |

El edificio **4** aparece en el CSV con latitud `-38.70351125683998`, longitud
`-72.5489697631166`, pero no tiene un ID correspondiente entre las estructuras
devueltas por Campus en la revisión local. Su punto no define contorno, altura
ni acceso. No se dibujó un edificio personalizado ni se modificó el servicio.
La ausencia en Mapbox debe confirmarse sobre la versión del mapa utilizada.

Para completar el grafo, enviar o recopilar:

1. Coordenadas WGS84 de cada puerta utilizable, edificio correspondiente y si
   permite entrada, salida o ambas; preferentemente marcadas en un mapa
   georreferenciado o mediante GPX/GeoJSON.
2. Trazados de los senderos/atajos faltantes con puntos en curvas e
   intersecciones, indicando qué conexiones son realmente transitables.
3. Restricciones, horarios, escalones, rampas y accesibilidad confirmadas.
4. Para atravesar edificios, ambas puertas y el pasillo real que las conecta,
   edificio y piso; para salas, acceso y recorrido interior verificados.

El registro `assets/navigation/campuses/registry.json` **continúa vacío**.
El borrador no está declarado como asset publicado ni se utiliza para calcular
rutas. Activarlo exige revisar las conexiones en terreno, completar los accesos
y obtener aprobación; no se presenta como una red lista para uso estudiantil.
