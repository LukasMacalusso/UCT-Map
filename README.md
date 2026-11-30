# UCT-Map (Taller de Integración 4 - Aplicación Móvil)

Aplicación móvil y web multiplataforma desarrollada en Flutter para la navegación interactiva de campus, localización de edificios, salas y estructuras, directorio y reserva de atención docente, y gestión de incidencias y objetos perdidos en la Universidad Católica de Temuco (UCT).

---

## Flujo de Trabajo, Calidad y Evidencia de Entrega

- **Evidencia Consolidada de Entrega**: Consulta el resumen técnico, métricas de cobertura, suites de pruebas y artefactos en [docs/DELIVERY_EVIDENCE.md](docs/DELIVERY_EVIDENCE.md).
- **Condiciones de Apruebo y Rechazo de Merge**: Normativa obligatoria en [docs/MERGE_CONDITIONS.md](docs/MERGE_CONDITIONS.md).
- **Pruebas de Integración y Regresión**: Documentación de escenarios E2E y ejecución headless en [docs/INTEGRATION_TESTS.md](docs/INTEGRATION_TESTS.md).
- **Plantilla de Pull Request**: Checklist de validación en [.github/pull_request_template.md](.github/pull_request_template.md).
- **Propietarios de Código (Code Owners)**: Definidos en [.github/CODEOWNERS](.github/CODEOWNERS).
- **Pipeline de CI/CD**: Automatizado con GitHub Actions en [.github/workflows/flutter-ci.yml](.github/workflows/flutter-ci.yml) y [.github/workflows/pr-merge-gate.yml](.github/workflows/pr-merge-gate.yml).

---

## Tecnologías y Arquitectura

- **Framework**: Flutter (Dart `^3.13.1`)
- **Mapas y Rutas**: Mapbox Maps SDK (`mapbox_maps_flutter`) y geolocalización (`geolocator`)
- **Autenticación y Seguridad**: JWT con validación de claims (`iss`, `aud`, `exp`, roles), OAuth 2.0 con PKCE (`oauth2`, `flutter_web_auth_2`) y almacenamiento seguro (`flutter_secure_storage`)
- **Arquitectura**: Clean Architecture dividida en `core`, `domain`, `data`, `application` y `presentation`
- **Métricas de Calidad**: Cobertura LCOV y JaCoCo XML (`coverage/jacoco.xml`, umbral objetivo 90 %), formato (`dart format`) y análisis estático (`flutter analyze --no-fatal-infos`)

---

## Instrucciones de Inicio

### Requisitos previos

- Flutter SDK con Dart compatible con `uct_map/pubspec.yaml` (`^3.13.1`).
- Google Chrome para ejecución web, o un emulador/dispositivo configurado para Android, iOS o Linux desktop.
- Docker y Docker Compose si se desea levantar el API Gateway y los microservicios localmente.
- Un **token público de Mapbox** (`pk.`) con acceso a estilos de mapa y Directions API. Nunca utilices un token secreto (`sk.`) en el cliente.

Verifica tu entorno ejecutando:

```bash
flutter doctor
flutter devices
```

### 1. Levantar los servicios de backend (entorno local integrado)

Si dispones de los microservicios en `src/backend/`, crea la configuración local desde la raíz del repositorio:

```bash
cp .env.example .env
# Configura POSTGRES_PASSWORD, MONGO_PASSWORD y UCT_JWT_KEY en .env
docker compose up -d --build
docker compose ps
```

El API Gateway queda expuesto en `http://localhost:8080` (o en el puerto configurado en `API_BASE_URL`). Para detener los contenedores conservando los volúmenes:

```bash
docker compose stop
```

### 2. Configurar variables de entorno de la aplicación

Crea el archivo `uct_map/.env` (que no debe subirse al repositorio). Para desarrollo local:

```dotenv
API_BASE_URL=http://localhost:8080
MAPBOX_TOKEN=PEGA_AQUI_TU_TOKEN_PUBLICO
JWT_ISSUER=https://identity-api
JWT_AUDIENCE=api-gateway
```

- En **Chrome / Desktop**: usa `API_BASE_URL=http://localhost:8080`.
- En **Emulador Android oficial**: usa `API_BASE_URL=http://10.0.2.2:8080`.
- En **Dispositivo físico**: usa la dirección IP LAN del equipo donde corre el Gateway.
- El SDK nativo/web de Mapbox recibe el token en tiempo de compilación mediante `--dart-define=ACCESS_TOKEN=...`.

### 3. Ejecutar en Chrome (Web)

```bash
cd uct_map
flutter pub get
flutter run -d chrome --dart-define="ACCESS_TOKEN=$(sed -n 's/^MAPBOX_TOKEN=//p' .env | tail -n 1)"
```

También puedes pasar el token directamente:

```bash
flutter run -d chrome --dart-define=ACCESS_TOKEN=TU_TOKEN_PUBLICO
```

### 4. Ejecutar en Android, iOS o Linux Desktop

```bash
cd uct_map
flutter pub get
flutter devices
flutter run -d ID_DEL_DISPOSITIVO --dart-define="ACCESS_TOKEN=$(sed -n 's/^MAPBOX_TOKEN=//p' .env | tail -n 1)"
```

---

## Pruebas, Análisis Estático y Cobertura

### 1. Verificación de formato y análisis estático

```bash
cd uct_map
dart format --output=none --set-exit-if-changed .
flutter analyze --no-fatal-infos
```

### 2. Pruebas unitarias, de widgets y de regresión con cobertura JaCoCo

Se recomienda fijar la zona horaria `TZ=America/Santiago` para ejecutar de forma determinista las validaciones de horario civil y cambio de hora en el módulo de agenda docente:

```bash
cd uct_map
TZ=America/Santiago flutter test --coverage
dart run tool/generate_jacoco_report.dart
```

Esto genera:
- `uct_map/coverage/lcov.info`: trazas de cobertura por línea.
- `uct_map/coverage/jacoco.xml`: reporte estándar JaCoCo XML por paquete y clase.

Para ejecutar únicamente la batería de regresión por módulo:

```bash
cd uct_map
TZ=America/Santiago flutter test test/regression/
```

### 3. Pruebas de integración E2E (Headless / Dispositivo)

```bash
cd uct_map
TZ=America/Santiago flutter test integration_test/app_integration_test.dart -d linux
```

En servidores de integración continua sin entorno gráfico activo:

```bash
cd uct_map
TZ=America/Santiago xvfb-run -a flutter test integration_test/app_integration_test.dart -d linux
```

---

## Compilación y Despliegue

### 1. Compilación Web de Producción

```bash
cd uct_map
flutter build web --release --dart-define=ACCESS_TOKEN=TU_TOKEN_PUBLICO
```

El bundle estático optimizado se genera en `uct_map/build/web/` y puede desplegarse en cualquier servidor HTTP/HTTPS o CDN con soporte para SPA (redirigiendo rutas a `index.html`).

### 2. Compilación Android (APK)

Para validación e integración continua (Debug APK):

```bash
cd uct_map
flutter build apk --debug --dart-define=ACCESS_TOKEN=TU_TOKEN_PUBLICO
```

Para distribución de lanzamiento (Release APK):

```bash
cd uct_map
flutter build apk --release --dart-define=ACCESS_TOKEN=TU_TOKEN_PUBLICO
```

El artefacto APK queda disponible en `uct_map/build/app/outputs/flutter-apk/`.

### 3. Artefactos Publicados por el Pipeline CI/CD

En cada Pull Request o push hacia `taller-4` y `main`, el workflow `.github/workflows/flutter-ci.yml` ejecuta y publica automáticamente:

| Job en GitHub Actions | Comando Principal | Artefacto Publicado |
|---|---|---|
| `Code Analysis & Linter` | `dart format` y `flutter analyze --no-fatal-infos` | `flutter-analysis-report` |
| `Unit & Widget Tests` | `TZ=America/Santiago flutter test --coverage` y `generate_jacoco_report.dart` | `jacoco-coverage-report` (`jacoco.xml`, `lcov.info`) |
| `Build Web App` | `flutter build web --release` | `web-release-build` (`uct_map/build/web`) |
| `Build Android APK (Debug)` | `flutter build apk --debug` | `app-debug-apk` (`app-debug.apk`) |
| `Mobile Integration Tests` | `xvfb-run -a flutter test integration_test/app_integration_test.dart -d linux` | `integration-test-report` |

---

## Solución de Problemas Frecuentes

- **Mapa vacío o error de token**: verifica que el token de Mapbox sea público (`pk.`), tenga permisos de estilos y Directions API, y haya sido inyectado con `--dart-define=ACCESS_TOKEN=...`.
- **No cargan campus, edificios o reportes**: comprueba el estado del backend (`docker compose ps`), la URL en `API_BASE_URL` y que la sesión JWT esté activa para las rutas protegidas.
- **Pruebas de horario omitidas por zona horaria**: ejecuta `flutter test` anteponiendo `TZ=America/Santiago` para habilitar las pruebas de transición horaria civil de Chile.
