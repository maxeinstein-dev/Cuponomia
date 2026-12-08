# Cuponomia Demo Guide

This guide is the fastest way to evaluate Cuponomia from a browser using Swagger UI.

## Full Demo With Kafka

Cuponomia is implemented as two services, and the demo runs both of them:

- `coupon-management-service`: creates and manages coupons, publishes coupon events to Kafka.
- `coupon-validation-service`: consumes coupon events into its own projection and validates checkout usage.

Each service owns its database. A coupon created in the management service reaches the validation service only through a Kafka event, so the demo shows the event-driven flow end to end.

The public demo is planned at `cuponomia.maxsueleinstein.dev`, running the same stack on an ARM64 virtual machine behind a Cloudflare Tunnel. **It is not online yet.** Until it is, run the stack locally as described below; the steps are the same.

## 1. Start The Stack

```bash
cp .env.example .env
docker compose up --build
```

This starts Kafka (official `apache/kafka` image, KRaft mode), one PostgreSQL per service, and both services. Wait until both services log `Started`.

The Docker stack starts with empty databases. The seeded coupons listed in step 3 only exist when the services run with the `dev` profile (H2), for example with `./mvnw -pl coupon-management-service -am spring-boot:run`.

## 2. Open Swagger

Management service:

- Root URL: `http://localhost:8081/`
- Swagger URL: `http://localhost:8081/swagger-ui.html`

Validation service:

- Root URL: `http://localhost:8082/`
- Swagger URL: `http://localhost:8082/swagger-ui.html`

The root URL of each service redirects to its Swagger UI, so reviewers can open the service base URL without memorizing the Swagger path.

## 3. Inspect Coupons

Open the management Swagger and run:

```http
GET /api/v1/coupons
```

With the `dev` profile, these seeded coupons are available:

| Code | Scenario |
| --- | --- |
| `MAX50` | Valid recruiter demo coupon, 50% discount, minimum order `16000.00`. |
| `BEMVINDO25` | Fixed discount coupon. |
| `EXPIRADO20` | Expired coupon scenario. |
| `INATIVO30` | Inactive coupon scenario. |

With Docker Compose the list starts empty; create a coupon in the next step.

## 4. Create A Coupon

In the management Swagger, run:

```http
POST /api/v1/coupons
```

Use the request example already available in Swagger:

```json
{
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
}
```

If you run this request more than once, change `code` to a new value because coupon codes are unique.

The management service saves the coupon and publishes a `CouponChangedEvent` to the `coupon.events` topic. The validation service consumes it and stores the coupon in its own database, usually in under a second.

## 5. Apply The Coupon At Checkout

In the validation Swagger, run:

```http
POST /api/v1/checkout/apply-coupon
```

Use the coupon you just created:

```json
{
  "couponCode": "RECRUITER50",
  "clientId": "recruiter-demo",
  "orderTotal": 16000.00
}
```

Expected result:

- `valid`: `true`
- `discountApplied`: `8000.00`
- `finalTotal`: `8000.00`

A `404` here means the event has not been consumed yet: wait a moment and try again.

The same flow is automated in `scripts/test-event-flow.ps1`, which runs it against `docker-compose.yml` or `docker-compose.prod.yml` and is part of CI.

## 6. Try Failure Scenarios

Use the same checkout endpoint with these variations:

| Payload Change | Expected Result |
| --- | --- |
| `"orderTotal": 100.00` | Invalid because the order total is below the minimum value. |
| Reuse `RECRUITER50` with the same `clientId` | Invalid because the coupon is single-use per client and the first use was persisted. |
| Deactivate the coupon with `PATCH /api/v1/coupons/{code}/deactivate` in the management Swagger, then apply it again | Invalid because the coupon is inactive, once the deactivation event reaches the validation service. |
| Create a coupon with `expiresAt` in the past, then apply it | Invalid because the coupon is expired. |

With the `dev` profile, `EXPIRADO20` and `INATIVO30` cover the expired and inactive scenarios directly.

## 7. What To Discuss In An Interview

- Why the management service does not call the validation service directly.
- How eventual consistency affects a newly created coupon.
- Why each service owns its database.
- How coupon rules are modeled as isolated domain rules.
- What happens if checkout validation receives traffic while the management service is unavailable.
