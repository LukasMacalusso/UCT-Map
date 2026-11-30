# Paquete Flutter `uct_map`

Código fuente de la aplicación cliente **UCT-Map** desarrollada en Flutter bajo principios de **Clean Architecture**.

## Estructura de Capas (`lib/`)

- `lib/core/`: Configuración de entorno (`EnvConfig`, `OAuthConfig`), cliente HTTP autenticado (`ApiClient`, `AuthenticatedClient`, `ApiClientProvider`), parseo RFC 7807 (`ProblemDetailsException`), validación de JWT (`parseJwt`), rutas (`AppRoutes`) y tema institucional (`AppColors`).
- `lib/domain/`: Entidades de negocio (`Campus`, `Building`, `Room`, `Structure`, `Category`, `Professor`, `OfficeHour`, `ScheduleMeeting`, `TeacherWorkload`, `Ticket`, `LostObject`, `User`, `UserRole`, `AppPermission`) y contratos de repositorios.
- `lib/data/`: Datasources remotos (`AuthRemoteDataSource`, `CampusRemoteDataSource`, `ScheduleRemoteDataSource`, `ReportsRemoteDataSource`, `LostObjectsRemoteDataSource`, `IncidentRemoteDataSource`), modelos/DTOs, repositorios e implementaciones de almacenamiento seguro (`SecureTokenStorage`, `SecurePendingObjectStorage`).
- `lib/application/`: Casos de uso y controladores de estado (`SessionController`, dashboards por rol, resolución de ubicaciones de campus, filtros de directorio, publicación y eliminación de incidentes, mapas de calor).
- `lib/presentation/`: Pantallas organizadas por módulo (`home`, `map`, `search`, `professors`, `tickets`, `lost_objects`, `profile`, `roles`, `admin`, `login`) y widgets transversales.

## Comandos Rápidos

```bash
# Instalar dependencias
flutter pub get

# Verificar formato y análisis estático
dart format --output=none --set-exit-if-changed .
flutter analyze --no-fatal-infos

# Ejecutar pruebas unitarias, de widgets y regresión con cobertura JaCoCo
TZ=America/Santiago flutter test --coverage
dart run tool/generate_jacoco_report.dart

# Ejecutar pruebas de integración headless en Linux
TZ=America/Santiago xvfb-run -a flutter test integration_test/app_integration_test.dart -d linux

# Compilar artefactos de distribución
flutter build web --release
flutter build apk --debug
```

Consulta la documentación completa en el [README principal](../README.md) y la evidencia consolidada en [docs/DELIVERY_EVIDENCE.md](../docs/DELIVERY_EVIDENCE.md).
