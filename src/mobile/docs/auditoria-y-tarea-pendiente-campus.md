# Auditoría de datos de Campus y tarea de carga pendiente

Revisión completada el 30 de noviembre de 2026 para San Juan Pablo II. **No se
insertaron, actualizaron ni eliminaron registros.** Las consultas se ejecutaron
en transacciones `BEGIN READ ONLY`. Los modelos visuales del mapa no equivalen
a registros administrativos de edificios, salas o servicios.

Los microservicios se iniciaron automáticamente con Docker. Campus respondió
HTTP 200 a través del gateway `http://localhost:5000`; Identity y Schedule
respondieron HTTP 200 en su comprobación de base de datos, e Incident respondió
HTTP 200 en readiness. PostgreSQL y MongoDB figuran saludables.

## Edificios que ya existen

| Número del plano | Registro en Campus | Pisos registrados | Salas |
| --- | --- | --- | --- |
| 1 | FAAD | 5 | 15 |
| 2 | Diseño | 2 | 12 |
| 3 | Agustina Hidalgo | 3 | 8 |
| 7 | Ricardo Ferrando | 5 | 35 |
| 8 | Adalberto Salas | 4 | 38 |
| 10 | WaldoMerchant | 4 | 25 |
| 12 | Complejo Deportivo | 2 | 18 |
| **Total** | **7 edificios** | | **151 salas** |

Los siete tienen ID, nombre, campus, coordenadas y cantidad de pisos. **Ninguno
tiene categoría asignada, foto ni horario de apertura o cierre.** La cantidad
de pisos es el valor almacenado; el LEEME del material aportado advierte que
parte de esos valores proviene de mínimos observables en códigos de salas y
no constituye una medición o confirmación del edificio real.

Se compararon las 151 salas de la BD con `salas_documento.csv`:

- Ninguna sala del CSV falta en la BD, ni hay salas adicionales.
- No hay nombres duplicados.
- Los nombres, el edificio asociado y el piso coinciden con el CSV.
- Ninguna sala supera la cantidad de pisos registrada para su edificio.

**No volver a importar esas 151 salas.** El Complejo Deportivo ya contiene
18 códigos `CJP12_*`; no deben redistribuirse al 11 o 13 sin información validada.

## Referencias que todavía no tienen entidad propia

No hay registros de esos números entre los edificios de Juan Pablo II ni en
`Structures`, que actualmente contiene **0 estructuras para este campus**.
La correspondencia de los siete existentes se contrastó por sus coordenadas
exactas con el CSV, no se dedujo de las alturas o contornos ilustrativos.

| Número | Información disponible | Dato o decisión pendiente |
| --- | --- | --- |
| 4 | Coordenada del CSV y modelo ilustrativo | Nombre oficial, tipo de entidad, pisos y salas reales |
| 5 | Cafetería identificada por el usuario, coordenada y modelo | Nombre oficial, categoría, horario y decidir si es edificio o servicio |
| 6 | Referencia de capilla y coordenada | Nombre oficial y clasificación; pisos si requiere entidad Building |
| 9 | Coordenada del CSV | Identificar qué representa y si requiere una entidad independiente |
| 11 | Coordenada y cuerpo frontal ilustrativo | Confirmar si es parte del Complejo Deportivo 12 o edificio independiente |
| 13 | Coordenada y nave ilustrativa | Confirmar si es parte del Complejo Deportivo 12 o edificio independiente |
| 14 | **Ruka**, según corrección del usuario, y coordenada | Nombre oficial, categoría y tipo de entidad |
| 15 | Conexión visual entre el 4 y la cafetería | Decidir si es conexión, dependencia o estructura; no asumir edificio con salas |
| 16 | Coordenada y referencia de zona | Confirmar qué representa, su nombre y categoría |
| 17 | Coordenada y referencia de zona | Identificar su función; **no es la ruka** |

Estos diez números son referencias pendientes de clasificación, **no diez altas
de edificios ya justificadas**. La información disponible permite preparar sus
puntos y parte de sus nombres, pero no inventar pisos, salas, horarios o relaciones.
Los volúmenes y alturas aproximados del mapa nunca se usarán para completar la BD.

Las únicas categorías actuales son `Aula`, `Sala de prueba` y `Servicio de prueba`.
Las dos últimas son de demostración. No asignarlas automáticamente a servicios
reales ni asumir que `Aula` describe un edificio completo.

## Tarea preparada para continuar

**Objetivo:** vincular los elementos visuales a entidades reales y completar
las fichas usando únicamente datos confirmados y los contratos existentes.

1. Resolver la clasificación de 4, 5, 6, 9, 11, 13, 14, 15, 16 y 17 con el
   responsable de Campus. Determinar primero si 11 y 13 pertenecen al 12 y si
   el 15 debe existir solo como conexión. Conservar todos los IDs existentes.
2. Reunir los nombres oficiales, categorías, fotos autorizadas y horarios que
   falten. Confirmar los pisos y obtener listados de salas solo donde existan.
   Para cada campo, distinguir dato confirmado de dato pendiente.
3. Preparar una tabla de carga con número visual, entidad destino, ID existente
   o alta pendiente, nombre, campus, coordenadas y datos confirmados. Resolver
   cada relación antes de generar operaciones de escritura.
4. Tras una instrucción de carga y con datos suficientes, utilizar la
   administración móvil y las API existentes de Campus. No ejecutar el script
   antiguo con `-Aplicar` ni realizar inserciones SQL automáticas. No crear ni
   cambiar endpoints, esquemas o código de backend/frontend.
5. Para edificios, respetar `CreateBuildingDto`: campus, nombre, pisos y
   coordenadas; categoría, horario y foto son opcionales. Para estructuras,
   respetar `CreateStructureDto`: campus, nombre y coordenadas, con categoría
   opcional. No añadir atributos como descripción del edificio o lista de
   servicios que el contrato actual no admite.
6. Vincular el móvil con los IDs reales. Verificar que no queden marcadores
   dobles y que los volúmenes ilustrativos que sustituyen el mapa base se
   conserven, como ya sucede con el 12. No ocultar un servicio real mediante
   una asociación por proximidad sin confirmar su identidad.
7. Verificar fichas, búsquedas, filtros y permisos; estudiantes y profesores
   consultan y Admin administra. Recontar entidades y salas para detectar
   duplicados. No generar accesos, pasillos o rutas a partir de las figuras 3D.

### Resultado esperado de la siguiente tarea

- Cada referencia tiene una relación confirmada o un pendiente explícito.
- Los siete edificios existentes conservan sus IDs y las 151 salas correctas.
- No se crean edificios para simples zonas, conexiones o dependencias sin validar.
- Las fichas muestran solo información confirmada y campos reales de la API.
- La ruka continúa asociada al número 14; el 17 permanece independiente.

## Fuentes para retomar

- [Resultado estructurado de la auditoría](auditoria-datos-campus-juan-pablo-ii.json):
  IDs, valores observados y comparación exacta con el CSV.
- `src/mobile/uct_jp2_coordenadas_actualizado/edificios_pendientes.csv` y
  `salas_documento.csv`, junto con su `LEEME.txt`.
- `BuildingDTO.cs`, `StructureDTO.cs` y configuraciones de persistencia de
  Campus, consultados exclusivamente en lectura.
- `uct_campus_db`: edificios, salas, estructuras y categorías del campus.
  `uct_schedule_db`: dos bloques de atención y dos reuniones; cada tabla tiene una única
  referencia de ubicación. Esos registros
  no aportan las fichas de edificios faltantes ni justifican nuevas salas.

Esta entrega agrega únicamente el informe y su resultado JSON en
`src/mobile/docs/`. No cambia código de aplicación, bases de datos, backend,
frontend, configuración compartida, rama ni índice de Git. No se ejecutaron
pruebas Flutter porque no hubo cambios de código; se validaron las consultas,
el cruce con los CSV y el formato del JSON generado.
