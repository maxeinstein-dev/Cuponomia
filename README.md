# Cuponomia Microservices

Cuponomia is a coupon platform built as a small event-driven microservices system. It separates coupon administration from checkout validation, publishes coupon changes through Kafka, and keeps a local coupon projection in the validation service so checkout can stay fast and resilient.

## Demo Flow

The demo runs locally with Docker Compose (see [Run Locally](#run-locally)) and is explored through Swagger:

- Management API Swagger: `http://localhost:8081/swagger-ui.html`
- Validation API Swagger: `http://localhost:8082/swagger-ui.html`
- Root redirects: `http://localhost:8081/` and `http://localhost:8082/` open each service's Swagger UI.
- Recruiter guide: [docs/DEMO_GUIDE.md](docs/DEMO_GUIDE.md)
- Each Swagger includes links back to this README and the demo guide.

Both Swagger UIs include ready-to-run request examples. The quickest path is:

1. Open the management Swagger and create a coupon.
2. Apply that coupon at checkout in the validation Swagger. It becomes available there once the coupon event travels through Kafka, usually in under a second.
3. Compare successful, invalid, inactive, and expired coupon scenarios.

### Earlier Render Demo (Outdated)

An earlier hosted demo ran only `coupon-management-service` on Render's free plan, with Kafka disabled (`CUPONOMIA_KAFKA_ENABLED=false`) and a demo checkout endpoint added to the management Swagger. That setup is outdated and is no longer documented or maintained here; there is currently no hosted demo.

## What This Project Demonstrates

- Domain-first design with coupon rules isolated from Spring and persistence.
- Two Spring Boot services with independent databases.
- Kafka-based event propagation from coupon management to checkout validation.
- Local read model/projection in the validation service.
- Swagger examples and a demo guide aimed at hands-on technical review.
- Resilience work around checkout timeout behavior.

## Modules

| Module | Responsibility |
| --- | --- |
| `coupon-management-service` | Creates, lists, retrieves, and deactivates coupons. Persists the source of truth and publishes coupon change events. |
| `coupon-validation-service` | Applies coupons during checkout using its own local projection and coupon usage records. |
| `coupon-contracts` | Shared Kafka event contracts between services. |

## Architecture

Each service follows a layered structure:

- `interfaces`: REST controllers and HTTP exception handlers.
- `application`: use cases, DTOs, mappers, and application ports.
- `domain`: coupon model, value objects, validation rules, and domain exceptions.
- `infrastructure`: JPA persistence, Kafka integration, OpenAPI configuration, and adapters.

```text
.
|-- coupon-contracts
|   `-- src/main/java/.../contracts/event
|-- coupon-management-service
|   |-- src/main/java/.../application
|   |-- src/main/java/.../domain
|   |-- src/main/java/.../infrastructure
|   `-- src/main/java/.../interfaces
|-- coupon-validation-service
|   |-- src/main/java/.../application
|   |-- src/main/java/.../domain
|   |-- src/main/java/.../infrastructure
|   `-- src/main/java/.../interfaces
|-- docs
|   `-- DEMO_GUIDE.md
|-- docker
|   `-- postgres/init
|-- docker-compose.yml
|-- docker-compose.prod.yml
|-- Dockerfile
`-- pom.xml
```

## Stack

- Java 25
- Spring Boot 4.0.6
- Maven multi-module build
- Apache Kafka 4.3 (official `apache/kafka` image, KRaft mode, no ZooKeeper)
- PostgreSQL: one database per service
- H2 for local/test profiles where applicable
- Springdoc OpenAPI / Swagger UI

## Run Locally

Create your local `.env` (it is ignored by Git; the example only holds development values) and start the full stack:

```bash
cp .env.example .env
docker compose up --build
```

Services:

- Management API: `http://localhost:8081`
- Validation API: `http://localhost:8082`
- Kafka (host listener): `localhost:9092`
- Management Postgres: `localhost:5432`, database `coupon_management`
- Validation Postgres: `localhost:5433`, database `coupon_validation`

On startup the management service creates the demo coupons `MAX50`, `BEMVINDO25`, `EXPIRADO20` and `INATIVO30` (when they do not exist yet) through its own use cases, so the coupon events reach the validation service through Kafka as well. Set `CUPONOMIA_SEED_DEMO_COUPONS=false` to start with empty databases. Coupons that already exist are left untouched across restarts.

Run all tests:

```bash
./mvnw test
```

Check the Compose files and the end-to-end event flow (management -> Kafka -> validation). Both scripts need Docker and PowerShell (`pwsh` on Linux/macOS):

```powershell
./scripts/test-compose.ps1
./scripts/test-event-flow.ps1 -Build
./scripts/test-event-flow.ps1 -ComposeFile docker-compose.prod.yml -ProjectName cuponomia-prod -Build
```

`test-event-flow.ps1` starts the stack, creates a coupon in the management service, waits until the validation service can apply it (which only happens after the event arrives through Kafka), and tears the stack down.

Run one module locally:

```bash
./mvnw -pl coupon-management-service -am spring-boot:run
./mvnw -pl coupon-validation-service -am spring-boot:run
```

## Hardened Compose Variant

`docker-compose.prod.yml` runs the same system with tighter settings, for a host where nothing but the services themselves should be reachable:

| Service | Image | Notes |
| --- | --- | --- |
| `kafka` | `apache/kafka:4.3.2` | Single KRaft node, heap `-Xms256m -Xmx256m`, retention 7 days or 256 MB per partition. |
| `postgres` | `postgres:16-alpine` | One instance with two databases, `coupon_management` and `coupon_validation`, each owned by its own user. Created by [docker/postgres/init](docker/postgres/init) on the first start of the volume. |
| `coupon-management-service` | built locally from the `Dockerfile` | `JAVA_OPTS=-Xmx256m -XX:MaxMetaspaceSize=128m` |
| `coupon-validation-service` | built locally from the `Dockerfile` | `JAVA_OPTS=-Xmx256m -XX:MaxMetaspaceSize=128m` |

No service publishes a port on the host. Everything runs on the Docker network `cuponomia`; to reach a service, join that network, for example `docker run --rm --network cuponomia curlimages/curl http://coupon-management-service:8081/api/v1/coupons`.

```bash
cp .env.example .env   # replace the password placeholders
docker compose -f docker-compose.prod.yml up -d --build
```

Variables (see [.env.example](.env.example)):

| Variable | Purpose |
| --- | --- |
| `POSTGRES_USER`, `POSTGRES_PASSWORD` | Postgres superuser, for administration only. |
| `MANAGEMENT_DB_PASSWORD` | Password of the `coupon_management` user. |
| `VALIDATION_DB_PASSWORD` | Password of the `coupon_validation` user. |

The per-service passwords are applied only when the Postgres volume is created. To change them later, use `ALTER ROLE` inside Postgres.

The [Compose Checks workflow](.github/workflows/compose-checks.yml) validates both Compose files and runs the end-to-end event flow against each of them on every pull request. No image is published to a registry.

## Main Endpoints

Management service, port `8081`:

| Method | Path | Description |
| --- | --- | --- |
| `POST` | `/api/v1/coupons` | Create coupon |
| `GET` | `/api/v1/coupons` | List coupons |
| `GET` | `/api/v1/coupons/{code}` | Get coupon by code |
| `PATCH` | `/api/v1/coupons/{code}/deactivate` | Deactivate coupon |

Demo checkout endpoint kept in the management service (from the earlier Render demo; the full stack uses the validation service for checkout):

| Method | Path | Description |
| --- | --- | --- |
| `POST` | `/api/v1/checkout/apply-coupon` | Validate and apply a coupon against the management database |

Validation service, port `8082`:

| Method | Path | Description |
| --- | --- | --- |
| `POST` | `/api/v1/checkout/apply-coupon` | Validate and apply coupon |

## Example Requests

Create a coupon:

```bash
curl -X POST http://localhost:8081/api/v1/coupons \
  -H "Content-Type: application/json" \
  -d '{
    "code": "RECRUITER50",
    "description": "50% discount for a recruiter demo checkout.",
    "discountType": "PERCENTAGE",
    "discountValue": 50,
    "rules": {
      "minimumOrderValue": 16000.00,
      "expiresAt": "2027-12-31T23:59:59",
      "singleUsePerClient": true,
      "maxUsages": 10
    }
  }'
```

Apply it in the validation service, after the coupon event arrives through Kafka:

```bash
curl -X POST http://localhost:8082/api/v1/checkout/apply-coupon \
  -H "Content-Type: application/json" \
  -d '{
    "couponCode": "RECRUITER50",
    "clientId": "recruiter-demo",
    "orderTotal": 16000.00
  }'
```

## Development Notes

The repository includes a pre-commit hook that runs affected tests before accepting commits.

Enable it after cloning:

```bash
git config core.hooksPath .githooks
```

On Windows:

```powershell
./scripts/install-git-hooks.ps1
```

More context on design decisions is available in [DESENVOLVIMENTO.md](DESENVOLVIMENTO.md).

## Author

Built by [Maxsuel Einstein](https://github.com/maxeinstein-dev).
