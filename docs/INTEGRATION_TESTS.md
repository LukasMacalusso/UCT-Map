# Pruebas de Integracion y Regresion de la Aplicacion Movil (UCT-Map)

Este documento describe la arquitectura, diseno y ejecucion de las pruebas de integracion end-to-end (E2E) y de la suite de regresion funcional para la aplicacion movil UCT-Map.

---

## 1. Objetivos

1. Validar el ciclo de vida completo de la aplicacion movil en un entorno de ejecucion real y en servidores CI headless.
2. Comprobar la navegacion interactiva y el cambio entre las pantallas principales del sistema segun el rol autenticado.
3. Verificar la integracion del menu lateral institucional (`CustomDrawer`) y las guardas de permisos (`SessionRequiredView` y `AppPermission`).
4. Asegurar la ausencia de regresiones en flujos criticos: autenticacion JWT/OAuth PKCE, directorio y reservas de citas docentes, busqueda y filtros de campus, publicacion/eliminacion de objetos perdidos e incidencias, y paneles administrativos.

---

## 2. Estructura de Suites de Prueba

- `src/mobile/integration_test/app_integration_test.dart`: Suite principal de pruebas de integracion E2E bajo el paquete `integration_test` de Flutter.
- `src/mobile/test_driver/integration_test.dart`: Script host de Flutter Driver (`integrationDriver()`) para ejecuciones automatizadas en dispositivos.
- `src/mobile/test/regression/`: Suite modular de regresion del sprint que valida contratos de sesion, OAuth PKCE, control de acceso por rol, disponibilidad y reserva de citas, agendas de estudiante y docente, dashboards diarios y administrativos, publicacion de objetos y herramientas de reportes.
- `src/mobile/test/`: Pruebas unitarias y de widgets por servicio y capa arquitectonica (`api_network_test.dart`, `campus_service_test.dart`, `schedule_service_test.dart`, `incident_service_test.dart`, `lost_objects_test.dart`, `tickets_test.dart`, `navigation_test.dart`, `profile_screen_test.dart`, `admin_buildings_test.dart`, `admin_campus_permissions_test.dart`, `walking_directions_test.dart`).

---

## 3. Escenarios E2E Cubiertos (`integration_test/`)

### Flujo 1: Inicio de app y navegacion completa entre tabs
- Carga de `UctMapApp` con `SessionController` aislado y verificacion del AppBar institucional.
- Comprobacion de presencia de los destinos de navegacion (`Mapa`, `Buscar`, `Objetos`, `Reportes`, `Inicio`) y acceso a `Ver perfil`.
- Transicion secuencial entre las pantallas y verificacion de vistas publicas frente a vistas protegidas por sesion.

### Flujo 2: Menu lateral CustomDrawer e interaccion institucional
- Despliegue del Drawer lateral a traves del logotipo institucional (`UctLogo`).
- Verificacion de los encabezados institucionales (`UCT Map` y `Universidad Catolica de Temuco`) y accesos rapidos.
- Cierre del menu lateral y retorno al flujo principal.

### Flujo 3: Proteccion de sesion, navegacion a Login y autenticacion
- Intento de acceso a secciones protegidas (`Reportes` / `Objetos`) sin sesion activa.
- Validacion de `SessionRequiredView` y transicion hacia `LoginPage`.
- Autenticacion mediante `signInReal` con JWT valido, desbloqueo automatico de la vista protegida y cierre limpio de sesion (`signOut`).

---

## 4. Ejecucion Local

### Pruebas unitarias, de widgets y de regresion con cobertura

Se debe definir `TZ=America/Santiago` para evaluar de manera determinista las reglas de horario civil y saltos de hora en la agenda docente:

```bash
cd src/mobile
TZ=America/Santiago flutter test --coverage
dart run tool/generate_jacoco_report.dart
```

### Pruebas de integracion E2E en Linux Desktop

```bash
cd src/mobile
TZ=America/Santiago flutter test integration_test/app_integration_test.dart -d linux
```

Ejecucion headless (sin servidor X11 fisico):

```bash
cd src/mobile
TZ=America/Santiago xvfb-run -a flutter test integration_test/app_integration_test.dart -d linux
```

Ejecucion mediante Flutter Driver:

```bash
cd src/mobile
flutter drive \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/app_integration_test.dart
```

---

## 5. Integracion Continua (CI Pipeline)

En `.github/workflows/flutter-ci.yml`:
- El job `unit-tests` ejecuta la totalidad de `test/` y `test/regression/` con `TZ=America/Santiago`, genera `coverage/lcov.info` y `coverage/jacoco.xml`, publica el resumen de cobertura en `$GITHUB_STEP_SUMMARY` y sube el artefacto `jacoco-coverage-report`.
- El job `integration-tests` instala las dependencias nativas de Linux (`clang`, `cmake`, `ninja-build`, `libgtk-3-dev`, `libsecret-1-dev`, `libjsoncpp-dev`, `xvfb`) y ejecuta `xvfb-run -a flutter test integration_test/app_integration_test.dart -d linux`, publicando el resultado en el resumen del workflow.
