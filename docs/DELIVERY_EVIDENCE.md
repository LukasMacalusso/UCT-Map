# Evidencia Consolidada de Entrega - Taller de Integracion 4 (UCT-Map)

Este documento consolida la evidencia tecnica de desarrollo, pruebas automatizadas, cobertura de codigo, pipeline de integracion continua y compilacion de artefactos de la aplicacion movil **UCT-Map** en la rama `taller-4`.

---

## 1. Resumen Arquitectonico y Alcance Funcional

La aplicacion **UCT-Map** sigue **Clean Architecture** (`core`, `domain`, `data`, `application`, `presentation`) y se integra con los cuatro microservicios del backend a traves del API Gateway:

| Microservicio | Prefijo en API Gateway | Funcionalidades Integradas en la App Movil |
|---|---|---|
| **Identity Service** | `/api/identity` | Inicio de sesion con credenciales y OAuth 2.0 PKCE, validacion estricta de JWT (`iss`, `aud`, `exp`, roles), perfil de usuario, directorio administrativo de cuentas, cambio de rol y suspension de usuarios. |
| **Campus Service** | `/api/campus` | Listado y seleccion de campus, mapa interactivo Mapbox 2D/3D, edificios y salas por piso, estructuras, categorias, rutas peatonales (`WalkingDirections`) y administracion CRUD de campus, edificios, salas, estructuras y categorias. |
| **Schedule Service** | `/api/schedule` | Directorio docente, horarios de atencion (`OfficeHour`), calculo de disponibilidad e intervalos ocupados (`BookingInterval`), solicitud de citas (`ScheduleMeeting`), agenda del estudiante, agenda y carga horaria del profesor (`TeacherWorkload`). |
| **Incident Service** | `/api/incident` | Reportes de incidencias (`Ticket`) y objetos perdidos (`LostObject`), filtros por campus/ubicacion/estado, seguimiento de aportes propios, actualizacion de estados por funcionarios, eliminacion autorizada y mapas de calor administrativos. |

### Roles Soportados y Control de Acceso (`UserRole` / `AppPermission`)

- **Invitado**: Exploracion del mapa del campus, busqueda de edificios/salas/estructuras, consulta de detalles publicos y acceso a inicio de sesion.
- **Estudiante (`Student`)**: Reserva de citas de atencion docente, gestion de sus citas (`Mis citas`), publicacion y seguimiento de reportes y objetos perdidos.
- **Docente (`Teacher`)**: Gestion de horarios de atencion y citas agendadas (`Mis horarios y citas`), confirmacion/cancelacion/cierre de reuniones y resumen diario de carga.
- **Funcionario de Objetos (`ObjectsOfficer`)**: Panel de gestion de objetos perdidos, actualizacion de estados (`Pending`, `In_Process`, `Resolved`, `Canceled`), eliminacion y mapa de calor de objetos.
- **Funcionario de Quejas (`ComplaintsOfficer`)**: Panel de gestion de incidencias, actualizacion de estados de tickets y quejas (`Pending`, `In_Process`, `Resolved`, `Dismissed`), eliminacion y mapa de calor de incidencias.
- **Administrador (`Admin`)**: Dashboard global de metricas, administracion de usuarios/roles/suspensiones, administracion cartografica de campus/edificios/salas/estructuras/categorias y acceso a mapas de calor.

---

## 2. Inventario de Suites de Pruebas Automatizadas

La verificacion automatizada cubre todas las capas de la arquitectura mediante pruebas unitarias, de widgets, de regresion y de integracion E2E:

| Categoria | Ubicacion | Alcance Verificado |
|---|---|---|
| **Red, Configuracion y Seguridad** | `src/mobile/test/api_network_test.dart`, `src/mobile/test/env_config_test.dart`, `src/mobile/test/regression/authentication_test.dart`, `src/mobile/test/regression/oauth_test.dart`, `src/mobile/test/regression/session_test.dart` | `ApiConfig`, `ApiEndpoints`, `AuthenticatedClient`, `ApiClient`, `ApiClientProvider`, jerarquia `ApiException`, `ProblemDetailsException` (RFC 7807), `EnvConfig`, `OAuthConfig`, flujo PKCE y expiracion/revocacion de sesion JWT. |
| **Campus, Mapa y Busqueda** | `src/mobile/test/campus_service_test.dart`, `src/mobile/test/campus_search_test.dart`, `src/mobile/test/campus_filter_dialog_test.dart`, `src/mobile/test/campus_report_location_test.dart`, `src/mobile/test/walking_directions_test.dart`, `src/mobile/test/regression/campus_controls_test.dart`, `src/mobile/test/regression/campus_search_flow_test.dart`, `src/mobile/test/regression/search_filters_test.dart` | Modelos y datasources de campus, edificios, salas, estructuras y categorias, busqueda filtrada, calculo de rutas peatonales y navegacion hacia coordenadas del mapa. |
| **Directorio y Agenda Docente** | `src/mobile/test/schedule_service_test.dart`, `src/mobile/test/booking_duration_test.dart`, `src/mobile/test/regression/ampliacion_schedule_test.dart`, `src/mobile/test/regression/booking_availability_test.dart`, `src/mobile/test/regression/consultation_booking_test.dart`, `src/mobile/test/regression/student_meetings_test.dart`, `src/mobile/test/regression/teacher_agenda_test.dart` | Disponibilidad docente en hora civil de Santiago (`TZ=America/Santiago`), prevencion de solapamientos, reserva con recuperacion ante respuestas inciertas, agenda estudiantil y agenda docente. |
| **Incidencias y Objetos Perdidos** | `src/mobile/test/incident_service_test.dart`, `src/mobile/test/lost_objects_test.dart`, `src/mobile/test/tickets_test.dart`, `src/mobile/test/regression/object_publication_test.dart`, `src/mobile/test/regression/report_tools_test.dart`, `src/mobile/test/regression/contributions_test.dart`, `src/mobile/test/regression/deletion_test.dart`, `src/mobile/test/regression/officer_actions_test.dart` | Validacion de DTOs, paginacion, creacion vinculada de objetos y reportes, persistencia de pendientes, cambio de estado por rol y eliminacion de registros. |
| **Dashboards, Roles y Administracion** | `src/mobile/test/admin_buildings_test.dart`, `src/mobile/test/admin_campus_permissions_test.dart`, `src/mobile/test/profile_screen_test.dart`, `src/mobile/test/navigation_test.dart`, `src/mobile/test/regression/role_access_test.dart`, `src/mobile/test/regression/admin_home_test.dart`, `src/mobile/test/regression/admin_directory_test.dart`, `src/mobile/test/regression/officer_home_test.dart`, `src/mobile/test/regression/student_home_test.dart`, `src/mobile/test/regression/daily_dashboard_test.dart` | Guardas de ruta por permiso, dashboards por rol, administracion de usuarios y CRUD administrativo de campus, edificios, salas, estructuras y categorias. |
| **Integracion E2E Movil** | `src/mobile/integration_test/app_integration_test.dart` | Inicio completo de `UctMapApp`, navegacion entre los 5 destinos principales, menu lateral institucional (`CustomDrawer`), barrera de sesion y autenticacion JWT. |

---

## 3. Pipeline de CI/CD y Control de Calidad

El repositorio cuenta con dos workflows principales para la validacion continua hacia `taller-4` y `main`:

### 3.1 Gatekeeper de Pull Requests (`.github/workflows/pr-merge-gate.yml`)
1. **Validacion de Titulo (Conventional Commits)**: Exige el patron `^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([a-zA-Z0-9_\/\-]+\))?(!)?: .+$`.
2. **Deteccion de Archivos Sensibles**: Bloquea cualquier PR que incluya archivos `.env` (excepto `.env.example`), `.pem`, `.key`, `id_rsa`, `.pfx` o `.keystore`.
3. **Verificacion de Plantilla de PR**: Comprueba que la descripcion del PR este documentada conforme a `.github/pull_request_template.md`.

### 3.2 Pipeline Movil Flutter (`.github/workflows/flutter-ci.yml`)
1. **Code Analysis & Linter (`lint-and-analyze`)**: Ejecuta `dart format --output=none --set-exit-if-changed .` y `flutter analyze --no-fatal-infos` (0 errores, 0 warnings).
2. **Unit & Widget Tests (`unit-tests`)**: Ejecuta `TZ=America/Santiago flutter test --coverage`, transforma `coverage/lcov.info` a `coverage/jacoco.xml` mediante `dart run tool/generate_jacoco_report.dart`, publica la tabla de metricas en `$GITHUB_STEP_SUMMARY` y archiva `jacoco-coverage-report`.
3. **Build Web App (`build-web`)**: Ejecuta `flutter build web --release` y publica el artefacto `web-release-build`.
4. **Build Android APK (`build-android`)**: Configura Java 17 (Temurin), ejecuta `flutter build apk --debug` y publica el artefacto `app-debug-apk`.
5. **Mobile Integration Tests (`integration-tests`)**: Ejecuta `xvfb-run -a flutter test integration_test/app_integration_test.dart -d linux` en entorno headless.

---

## 4. Protocolo de Verificacion Reproducible para Evaluacion

Para reproducir localmente todas las verificaciones de entrega desde la raiz del repositorio:

```bash
# 1. Instalar dependencias del proyecto movil
cd src/mobile
flutter pub get

# 2. Verificar formato y analisis estatico (debe finalizar con 0 errores y 0 warnings)
dart format --output=none --set-exit-if-changed .
flutter analyze --no-fatal-infos

# 3. Ejecutar suite completa de pruebas con cobertura y generar reporte JaCoCo XML
TZ=America/Santiago flutter test --coverage
dart run tool/generate_jacoco_report.dart

# 4. Compilar bundle Web de produccion y APK de Android
flutter build web --release
flutter build apk --debug
```
