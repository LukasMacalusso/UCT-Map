# Pre-Deployment Checklist

Before deploying this project to a production environment, ensure the following technical debt and security configurations are resolved:

### Security & Identity
- [x] **Microservice Authorization (IDOR)**: The Schedule, Incident, Campus, and Identity APIs validate JWT claims (`sub` and `role`), enforcing ownership and role-based access control (`403 Forbidden`).
- [x] **Database Credentials**: Default `rootpassword` credentials removed from `docker-compose.yml`. PostgreSQL and MongoDB require injected secrets (`${POSTGRES_PASSWORD:?...}`, `${MONGO_PASSWORD:?...}`) via `.env` locally, GitHub Actions environment variables in CI, and Kubero secrets in production (see `.env.example`).
- [x] **JWT Secrets**: `JwtConfig__Key` externalized across Identity, Campus, Schedule, and API Gateway via `${UCT_JWT_KEY:?...}` in `docker-compose.yml` and Kubero environment variables in production.

### Docker & Containers
- [x] **Environment Variables**: `ASPNETCORE_ENVIRONMENT` defaults to `Production` in `docker-compose.yml` (and Kubero), with `docker-compose.dev.yml` (`make up-dev`) enabling `Development` for local Swagger debugging, plus `DOTNET_HOSTBUILDER__RELOADCONFIGONCHANGE=false` in all backend Dockerfiles.
- [x] **Prebuilt Images**: `docker-compose.yml` uses pre-built images from GitHub Container Registry (`ghcr.io/lukasmacalusso/uct-*:latest`) published via `.github/workflows/create-packages.yml` (with local `build:` contexts isolated in `docker-compose.dev.yml`).
- [x] **Multi-stage Builds**: All API `Dockerfile`s use multi-stage layered builds to keep production image sizes small and secure.
- [x] **Non-Root Execution**: All backend `Dockerfile`s run under `USER $APP_UID` (non-root) to prevent privilege escalation attacks.

### Networking & Ports
- [x] **Port Redirection**: All .NET 10 APIs standardize on internal port `8080` (`ENV ASPNETCORE_HTTP_PORTS=8080`, `EXPOSE 8080`) and Frontend Nginx on `80`, mapped cleanly in `docker-compose.yml`.
- [x] **Port Assignments**: `docker-compose.yml` isolates all microservices (`identity-api`, `campus-api`, `incident-api`, `schedule-api`) inside `uct_backend_net` without host port bindings, exposing only the API Gateway (`5000:8080`) and Frontend (`3000:80`). Local Swagger/debug ports (`127.0.0.1:5001`–`5004`) are opt-in via `docker-compose.dev.yml` (`make up-dev`).
- [x] **Database Exposure**: Internal databases (`postgres` and `mongodb`) do not publish ports to the host and reside exclusively on the internal `uct_backend_net` network.
- [x] **Network Architecture**: Segmented two-tier Docker network topology in `docker-compose.yml`: `uct_edge_net` (perimeter connecting only `frontend` and `api-gateway`) and `uct_backend_net` (`internal: true`, isolating microservices and databases from direct external/frontend reach), with configurable driver (`${UCT_NETWORK_DRIVER:-bridge}` for single-host or `overlay` for multi-node Swarm) and container healthchecks across all services.

### Databases & Migrations
- [x] **EF Core Auto-Migrations**: Direct `MigrateAsync()` startup calls in `Program.cs` were replaced across all EF Core microservices (`Identity`, `Campus`, `Schedule`) with dedicated initializers (`IdentityDatabaseInitializer`, `CampusDatabaseInitializer`, `ScheduleDatabaseInitializer`) guarded by PostgreSQL session advisory locks (`pg_try_advisory_lock`), `Database__ApplyMigrationsOnStartup` toggles, and dedicated `--migrate` CLI release-step execution.
- [x] **Identity Migrations & Seeding**: Identity runs migrations and seeding through `IdentityDatabaseInitializer`, protected by a PostgreSQL advisory lock so concurrent replicas cannot race. The process is idempotent, fails fast with clear logs, and supports a dedicated release step (`dotnet Identity.API.dll --migrate`) with a separate owner connection string. See [Database Migration & Seeding Procedure](#database-migration--seeding-procedure).
- [x] **Identity Admin Seed Credentials**: The hardcoded initial administrator password was removed from the code. It is injected through `IDENTITY_ADMIN_PASSWORD` (`IdentitySeed__AdminPassword`) and only used when no active administrator exists.
- [x] **Kubero Release Step Readiness**: All relational microservices (`Identity.API`, `Campus.API`, `Schedule.API`) support standalone release jobs (`dotnet <Service>.API.dll --migrate`) with dedicated DDL connection strings (`ConnectionStrings__<Service>DbMigrations`) and `Database__ApplyMigrationsOnStartup=false` for least-privilege multi-replica operation in Kubero.

### API Gateway, Codebase & Architecture
- [x] **CORS Security**: Removed `AllowAnyOrigin()` in API Gateway `Program.cs` and restricted `Cors:AllowedOrigins` in `appsettings.Production.json` exclusively to `https://uctmap.inf.uct.cl` (`FrontendPolicy`).
- [x] **Allowed Hosts**: Removed wildcard `*` in `ApiGateway.API/appsettings.Production.json`, locking `AllowedHosts` to `uctmap.inf.uct.cl;uctmap-api.inf.uct.cl;api-gateway-kuberoapp`.
- [x] **Code Cleanup**: Removed empty placeholder files, unused TypeScript interfaces, redundant `.gitkeep` files, HTML coverage artifacts, and duplicate Dockerfiles; restricted `/showcase` to development builds (`import.meta.env.DEV`); resolved all `MSB3277` and `NU1902`/`NU1903` NuGet vulnerability warnings (`0 Warning(s), 0 Error(s)` across `UCT-Map.slnx`); and hardened `.dockerignore` files.
- [x] **MongoDB Domain Coupling**: Removed `MongoDB.Bson` package and `[BsonElement]` attributes from `Incident.Domain`; all BSON document mappings (`TicketMap`, `LostObjectMap`, `ComplainDetailsMap`, `GeoPointMap`) reside strictly in `Incident.Infrastructure` via `BsonClassMap` (`MongoDbConfiguration.RegisterClassMaps()`).

---

## Database Migration & Seeding Procedure

### What happens during initialization
Each relational microservice (`Identity`, `Campus`, `Schedule`) runs its initializer in order:

1. Creates its target database (`uct_identity_db`, `uct_campus_db`, `uct_schedule_db`) only if it does not exist. Concurrent creation attempts ignore duplicate-database errors safely.
2. Acquires a service-specific PostgreSQL session advisory lock (`pg_try_advisory_lock`: `7139001` Identity, `7139002` Campus, `7139003` Schedule). Concurrent replicas poll every 2 seconds up to `Database__MigrationLockTimeoutSeconds` (default `120`) before failing with `TimeoutException`.
3. Applies only pending EF Core migrations and logs their names.
4. Runs idempotent seeders where applicable:
   - **Campus**: seeds campuses, categories, buildings, rooms, and structures if not already initialized.
   - **Identity**: seeds default roles and creates the initial administrator **only if no active administrator exists** (never overwriting passwords or reactivating suspended accounts).
5. Releases the advisory lock.

Any failure is logged as `Critical` and stops the process: the API does not start with a half-initialized database, and `--migrate` exits with code `1`.

### Configuration

| Variable | Default | Description |
| :--- | :--- | :--- |
| `Database__ApplyMigrationsOnStartup` | `true` | Runs initialization when the API starts. Set to `false` in Production when running `--migrate` as a dedicated release job. |
| `Database__MigrationLockTimeoutSeconds` | `120` | Maximum time an instance waits for the PostgreSQL migration advisory lock. |
| `ConnectionStrings__IdentityDbMigrations` | _(empty)_ | Optional DDL connection string used by `dotnet Identity.API.dll --migrate` (falls back to `ConnectionStrings__IdentityDb`). |
| `ConnectionStrings__CampusDbMigrations` | _(empty)_ | Optional DDL connection string used by `dotnet Campus.API.dll --migrate` (falls back to `ConnectionStrings__CampusDb`). |
| `ConnectionStrings__ScheduleDbMigrations` | _(empty)_ | Optional DDL connection string used by `dotnet Schedule.API.dll --migrate` (falls back to `ConnectionStrings__ScheduleDb`). |
| `IdentitySeed__AdminEmail` / `IDENTITY_ADMIN_EMAIL` | `admin@uct.cl` (compose) | Email of the initial administrator. |
| `IdentitySeed__AdminPassword` / `IDENTITY_ADMIN_PASSWORD` | _required in compose_ | Password of the initial administrator. Inject as a secret and rotate after first login. |

### Local and CI (`docker compose`)
Startup migrations stay enabled (`Database__ApplyMigrationsOnStartup=true`), so `make up` and `make up-dev` work seamlessly. PostgreSQL advisory locks keep concurrent startup safe. `IDENTITY_ADMIN_PASSWORD` must be defined in `.env` (see `.env.example`).

### Production (Kubero)
1. **Database users** (least privilege):
   - `<service>_owner`: database owner used only by the pre-deploy migration job.
   - `<service>_app`: runtime user restricted to DML (`CONNECT`, `USAGE` on `public`, `SELECT, INSERT, UPDATE, DELETE` on tables, `USAGE, SELECT` on sequences).
2. **Release step**: run the corresponding image (`uct-identity-api`, `uct-campus-api`, `uct-schedule-api`) as a pre-deploy job or init container with `--migrate` and `ConnectionStrings__<Service>DbMigrations` (`JwtConfig__*` is not required during `--migrate`). Continue deployment only if exit code is `0`.
3. **API**: set `ConnectionStrings__<Service>Db` to `<service>_app` and `Database__ApplyMigrationsOnStartup=false`.
