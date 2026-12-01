# Apariencia de Juan Pablo II — primera versión

Se conserva Mapbox Standard interactivo. La imagen oficial sirve como referencia
visual de paleta y numeración, sin extraer contornos o alturas de sus píxeles.

## Cambios

- Edificios marfil `#F5F2E9`, conservando sus volúmenes y sombras disponibles.
- Vegetación verde `#83B86B`, terreno cálido y caminos blancos.
- Agua azul suave `#8BC9D9`; no se modifica la geometría de la laguna.
- Árboles 3D habilitados donde el mapa base tenga datos.
- Marcadores azules con números blancos, radio 15 y borde blanco.
- Encuadre por defecto más amplio: zoom 16,8 y mínimo 16, con la perspectiva
  existente de 50 grados. Los parámetros explícitos de cámara de Campus Service
  conservan su precedencia. Los límites rectangulares siguen siendo provisionales.

La apariencia se aplica al cargar el estilo y al cambiar de campus. Al salir de
Juan Pablo II se restauran los colores y tamaños anteriores. La paleta afecta
el mapa base visible, incluido el entorno del campus, sin crear una máscara
geográfica. Los cambios no modifican rutas, accesos, coordenadas de edificios,
contornos, alturas, motor de navegación ni registros de grafos.

Las propiedades se aplican individualmente: una opción no soportada por el
SDK no interrumpe las siguientes. Las actualizaciones se serializan y cancelan
si quedan obsoletas por un cambio de campus, recarga del estilo o cierre de la
pantalla. Se utiliza la API de estilo del SDK instalado, sin dependencias nuevas.

## Qué falta comprobar visualmente

Reiniciar Flutter completamente o utilizar **hot restart** (`R` en la terminal),
ya que hot reload puede conservar el estilo nativo ya cargado.

1. Abrir Juan Pablo II y revisar la paleta, marcadores y encuadre general.
2. Alternar 2D/3D y ampliar hasta los edificios para revisar legibilidad.
3. Pulsar un marcador y comprobar su ficha; probar una ruta existente.
4. Cambiar a otro campus y comprobar los colores y marcadores originales;
   regresar a Juan Pablo II y comprobar que recupera la nueva apariencia.
5. Revisar la consola por `Propiedad visual no disponible` si algún color u
   opción no se aplica en el dispositivo.

No se ha validado el resultado cartográfico renderizado en un dispositivo en
esta intervención. Las pruebas de lógica no demuestran que Mapbox disponga de
vegetación o edificios detallados en esta zona. Esta versión aproxima la paleta;
no reproduce fachadas o jardines detallados de la ilustración.

Los edificios 4 y 6 no aparecen automáticamente por cambiar colores. Sus
marcadores y contornos pendientes se revisarán por separado con datos reales.

## Verificación automatizada

- 11 pruebas aprobadas de apariencia, selección inicial y navegación existente.
- Pruebas de apariencia: restauración completa de propiedades del mapa base,
  continuación ante una propiedad incompatible y cancelación de cambios obsoletos.
- Análisis de los archivos afectados: sin errores ni advertencias; los avisos
  de estilo existentes en `campus_map_view.dart` se mantienen.
- `git diff --check` correcto; todas las escrituras de esta etapa se limitaron
  a `src/mobile/`. Sin commits ni cambios de rama.

El archivo nuevo `lib/presentation/screens/map/campuses/campus_map_appearance.dart`
queda ignorado por la regla raíz preexistente `lib/`. Al preparar un commit deberá
incluirse explícitamente; no se modificó el `.gitignore` compartido ni se añadieron
archivos al índice.
