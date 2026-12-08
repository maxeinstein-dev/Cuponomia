# Cuponomia Microservices

Cuponomia is a coupon platform built as a small event-driven microservices system. It separates coupon administration from checkout validation, publishes coupon changes through Kafka, and keeps a local coupon projection in the validation service so checkout can stay fast and resilient.

## Live Demo Flow

The project is designed to be explored through Swagger:

- Management API Swagger: `http://localhost:8081/swagger-ui.html`
- Validation API Swagger: `http://localhost:8082/swagger-ui.html`
- Root redirects: `http://localhost:8081/` and `http://localhost:8082/` open each service's Swagger UI.
- Recruiter guide: [docs/DEMO_GUIDE.md](docs/DEMO_GUIDE.md)
- The published Swagger includes links back to this README and the demo guide, so reviewers can move between the live API and documentation quickly.

### Public Demo (Planned)

The public demo will run the full stack, Kafka included, on an ARM64 virtual machine behind a Cloudflare Tunnel. The planned domain is `cuponomia.maxsueleinstein.dev`; it is **not online yet**. Until it is, use the local stack below. See [Production Environment](#production-environment-full-stack-with-kafka) for how the stack is packaged.

Both Swagger UIs include ready-to-run request examples. The quickest path is:

1. Open the management Swagger and create a coupon.
2. Apply that coupon at checkout in the validation Swagger. It becomes available there once the coupon event travels through Kafka, usually in under a second.
3. Compare successful, invalid, inactive, and expired coupon scenarios.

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

The Docker stack starts with empty databases: the seeded demo coupons (`MAX50`, `BEMVINDO25`, ...) only exist in the `dev` profile with H2. Create a coupon through the management API first, as in [Example Requests](#example-requests).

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

## Production Environment (Full Stack With Kafka)

`docker-compose.prod.yml` runs the whole system on a single ARM64 host (for example a 2 OCPU / 12 GB Ampere A1 VM):

| Service | Image | Notes |
| --- | --- | --- |
| `kafka` | `apache/kafka:4.3.2` | Single KRaft node, heap `-Xms256m -Xmx256m`, retention 7 days or 256 MB per partition. |
| `postgres` | `postgres:16-alpine` | One instance with two databases, `coupon_management` and `coupon_validation`, each owned by its own user. Created by [docker/postgres/init](docker/postgres/init) on the first start of the volume. |
| `coupon-management-service` | `ghcr.io/maxeinstein-dev/cuponomia-coupon-management-service` | `JAVA_OPTS=-Xmx256m -XX:MaxMetaspaceSize=128m` |
| `coupon-validation-service` | `ghcr.io/maxeinstein-dev/cuponomia-coupon-validation-service` | `JAVA_OPTS=-Xmx256m -XX:MaxMetaspaceSize=128m` |

No service publishes a port on the host. Everything runs on the Docker network `cuponomia`; public traffic is expected to come in through a Cloudflare Tunnel (`cloudflared`) attached to that network, pointing at `http://coupon-management-service:8081` and `http://coupon-validation-service:8082`.

On the host:

```bash
cp .env.example .env   # then replace every password with a strong value
docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml up -d
```

Variables (see [.env.example](.env.example)):

| Variable | Purpose |
| --- | --- |
| `POSTGRES_USER`, `POSTGRES_PASSWORD` | Postgres superuser, for administration only. |
| `MANAGEMENT_DB_PASSWORD` | Password of the `coupon_management` user. |
| `VALIDATION_DB_PASSWORD` | Password of the `coupon_validation` user. |
| `CUPONOMIA_IMAGE_TAG` | Image tag to run: `latest` or `sha-<short commit>`. |

The per-service passwords are applied only when the Postgres volume is created. To change them later, use `ALTER ROLE` inside Postgres.

Images are built for `linux/arm64` by the [Docker Images workflow](.github/workflows/docker-images.yml) on a native ARM runner and pushed to GHCR on every push to `master`. Pull requests build the images without publishing them. GHCR packages start private: make them public in the package settings, or run `docker login ghcr.io` on the host, before the first `pull`.

## Main Endpoints

Management service, port `8081`:

| Method | Path | Description |
| --- | --- | --- |
| `POST` | `/api/v1/coupons` | Create coupon |
| `GET` | `/api/v1/coupons` | List coupons |
| `GET` | `/api/v1/coupons/{code}` | Get coupon by code |
| `PATCH` | `/api/v1/coupons/{code}/deactivate` | Deactivate coupon |

Demo checkout endpoint kept in the management service (from the earlier single-service demo; the full stack uses the validation service for checkout):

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
