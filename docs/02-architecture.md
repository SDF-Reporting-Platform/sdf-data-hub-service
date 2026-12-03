# 2. Architecture

**Status: proposal.** How SDF splits into microservices, how a request and a report figure
travel, the gateway, environments, hostnames and the folder layout.

## Microservices

SDF is built as **12 small NestJS services**, one per business area plus a few shared helpers.
Each has its own git repo, database, login, Docker image and port, and is the only one allowed
to change its data. The full list — ports, databases, routes, events — is in the
[09 Service catalog](09-service-catalog.md).

| Group | Services |
|---|---|
| **Edge** | `sdf-gateway-service` (+ Redis) |
| **People and access** | `sdf-user-service` |
| **Business** | `sdf-training-service`, `sdf-provider-service`, `sdf-finance-service`, `sdf-outreach-service`, `sdf-achievement-service`, `sdf-ticket-service` |
| **Reporting** | `sdf-reporting-service` |
| **Private helpers** | `sdf-notification-service`, `sdf-audit-service`, `sdf-cron-service` |
| **Shared infrastructure** | PostgreSQL (one database per service), RabbitMQ (events), Redis (gateway only) |

**Rules**

- A service reads and writes **only its own database**. No shared tables, no cross-database joins.
- IDs such as `providerId` or `projectCode` travel as plain references, not foreign keys.
- Need another service's data? Use its events (keep a local copy) or, if the answer is needed
  now, one call to its `/internal/*` API with a service token. Reporting uses **events only**.
- Training never sends trainee names or contact details anywhere; events carry a pseudonymous
  `reportingPersonKey`.

## The whole picture

```mermaid
flowchart TB
  IdP["Identity provider<br/>OIDC sign-in"]

  subgraph Clients
    direction LR
    Web["app.client/dashboard"]
    Phone["Phone app"]
  end

  subgraph Edge["Edge — the only public door"]
    direction LR
    GW["<b>sdf-gateway-service</b><br/>TLS · CORS · limits<br/>JWT access-token check<br/>/auth/refresh · rate limit<br/>routing · request ID · logs"]
    Redis[("<b>Redis</b><br/>rate limits · sessions<br/>revoked tokens · JWKS")]
    GW <--> Redis
  end

  subgraph Biz["Business services — each with its own database + outbox"]
    direction LR
    U["<b>sdf-user-service</b><br/>users · roles · scopes"]
    T["<b>sdf-training-service</b><br/>enrollments"]
    P["<b>sdf-provider-service</b><br/>providers · courses"]
    F["<b>sdf-finance-service</b><br/>budgets · cost share"]
    O["<b>sdf-outreach-service</b><br/>activities · social"]
    A["<b>sdf-achievement-service</b><br/>stories · publish"]
    K["<b>sdf-ticket-service</b><br/>support tickets"]
  end

  MQ{{"<b>RabbitMQ</b><br/>sdf.events"}}

  subgraph Rep["Reporting — read-only copy"]
    direction LR
    R["<b>sdf-reporting-service</b><br/>worker · report API"]
    RDB[("sdf_reporting")]
    R --> RDB
  end

  subgraph Priv["Private helpers — no public address"]
    direction LR
    N["<b>sdf-notification-service</b>"]
    AU["<b>sdf-audit-service</b>"]
    C["<b>sdf-cron-service</b>"]
  end

  Web & Phone -. sign in .-> IdP
  Web & Phone ==>|HTTPS + JWT| GW
  GW -. public keys .-> IdP
  GW ==> Biz
  GW ==>|/reports| R
  Biz -->|events from outbox| MQ
  C -->|cron.job.due| MQ
  MQ --> R
  MQ --> N
  MQ --> AU
  MQ -.->|user.disabled| GW

  classDef edge fill:#e0f2fe,stroke:#0284c7,color:#0c2a3f
  classDef svc fill:#ecfdf5,stroke:#059669,color:#064e3b
  classDef rep fill:#fef9c3,stroke:#ca8a04,color:#422006
  classDef priv fill:#f5f5f4,stroke:#a8a29e,color:#292524
  classDef mq fill:#fff7ed,stroke:#ea580c,color:#431407
  class GW,Redis edge
  class U,T,P,F,O,A,K svc
  class R,RDB rep
  class N,AU,C,IdP priv
  class MQ mq
```

### 1. Request path

Browser or phone → gateway checks the access token, rate limit and route → the owning service
checks the token again, then the permission and scope → reads or writes **its own** database.
The gateway holds no business rules and never touches a business database.

### 2. Reporting path

1. The service saves its business change **and** an outbox row in one transaction.
2. Its publisher sends committed outbox rows to RabbitMQ, then marks them sent (retries on failure).
3. `sdf-reporting-service` takes the event from its own queue, records its ID (duplicates are
   skipped) and updates the report table — all in one transaction.
4. The report API reads only `sdf_reporting`. Reports trail the source by a short, agreed delay.

Event format and steps: [03 Reporting data](03-reporting-data.md#events). Every event and who
reads it: [09 Service catalog](09-service-catalog.md#event-catalog).

## The gateway

| Job | How | Fails with |
|---|---|---|
| HTTPS, CORS, limits | TLS at the edge; CORS allows only `app.sdf.app` (and DEV / UAT copies); max body size; upstream timeouts | `413`, `504` |
| Check the access token | JWT signature against the identity provider's public keys (JWKS, cached in Redis); `exp`, `iss`, `aud`; `jti` not on the revoked list | `401` |
| Renew the access token | `POST /auth/refresh` takes the refresh token, **rotates** it (old one stops working) and returns a new access token | `401` → sign in again |
| Sign out | `POST /auth/logout` deletes the refresh-token session and adds the access token's `jti` to the revoked list until it expires | — |
| End sessions | On `user.disabled` or a removed role, deletes that user's sessions in Redis | — |
| Rate limit | Counters in Redis per user and per IP; tighter on `/auth/*` and exports | `429` + `Retry-After` |
| Route | `api.sdf.app/<area>/*` → the owning service; only listed paths and methods pass; `/internal/*` is never routed from outside | `404` |
| Trace | Adds `X-Request-ID`; JSON access log (no tokens, no personal data); latency and error metrics | — |

The gateway **does not** decide permissions or scopes — the owning service does, because only
it knows its data. Each service verifies the same JWT again and never trusts identity headers
from the client.

**Build choice (proposal):** a small NestJS app, so the team uses one language; Kong or
Traefik with JWT and Redis rate-limit plugins is the off-the-shelf alternative.

**Redis** and **RabbitMQ** are private (no public DNS, password + TLS). Redis holds only
short-lived gateway data: if it is lost, rate limits reset and people sign in again. RabbitMQ
queues are durable; if it is down, events wait in each service's outbox and are sent later.

## Environments

| | Local | DEV | UAT | PROD |
|---|---|---|---|---|
| Purpose | Build and try a change | Check merged work together | Business tests a release candidate | Real users |
| Deployed from | your branch | `development` (automatic) | `release/x.y` | version tag on `main` |
| Databases | Docker PostgreSQL, one database per service | own DEV databases | own UAT databases | production databases |
| RabbitMQ / Redis | Docker | DEV vhost / instance | UAT vhost / instance | PROD instance |
| Data | made-up | made-up or scrubbed | approved real-like data | real |
| Secrets | `.env` (never committed) | DEV secrets | UAT secrets | PROD secrets, deploy job only |

- Each environment has its **own** databases, broker, Redis, secrets and identity-provider client.
  DEV and UAT never point at PROD, and UAT writes never reach PROD.
- One PostgreSQL server may host all services' databases at first; every service still has its
  own database and login.
- Locally, run only the services you are working on plus the gateway; `make start` runs them all.

## Hostnames

**Recommended:** one API hostname with paths. Fewer certificates and DNS records, simpler CORS.

| Hostname | What | Access |
|---|---|---|
| `app.sdf.app` | Dashboard (web UI) | Public HTTPS, sign-in required |
| `api.sdf.app/auth/*`, `/users/*`, `/training/*`, `/providers/*`, `/finance/*`, `/outreach/*`, `/achievements/*`, `/tickets/*`, `/reports/*` | All public APIs, through the gateway | Public HTTPS, token + permission + scope |
| `dev-app.sdf.app`, `dev-api.sdf.app`, `uat-app.sdf.app`, `uat-api.sdf.app` | DEV and UAT copies | Restricted to the team |
| `<name>.svc.sdf.internal` (every service, `/internal/*`) | Service-to-service calls | Private DNS only |

Never point public DNS at a container or database. PostgreSQL, Redis, RabbitMQ, Prometheus,
Loki and exporters get **no** public DNS record. Create records only after SDF controls the
domain and the HTTPS edge is ready.

## Folder layout

The same shape as the Jalat workspace: a plain parent folder (not a git repo), one git repo
per service named `sdf-<name>-service`, client apps under `app.client/`, local infrastructure
under `app.deploy/`, and tests and the team handbook under `app.test/`. Inside each repo:
[09 Service catalog](09-service-catalog.md#inside-every-service-repo).

```
sdf-apps/                            parent folder, not a git repo
├── Makefile                         make start (all), make <name>, make infra, make pull
├── sdf-gateway-service/             3000  edge: JWT check, /auth, rate limit, routing (Redis)
├── sdf-user-service/                3001  users, roles, permissions, scopes
├── sdf-training-service/            3002  programs, enrollments, attendance, completion
├── sdf-provider-service/            3003  providers, approved courses
├── sdf-finance-service/             3004  budgets, spending, cost share
├── sdf-outreach-service/            3005  outreach activities, social figures
├── sdf-achievement-service/         3006  achievement stories, publish workflow
├── sdf-reporting-service/           3007  event worker, report tables, read-only report API
├── sdf-ticket-service/              3008  support tickets
├── sdf-notification-service/        3009  email / SMS / in-app (private)
├── sdf-audit-service/               3010  append-only audit (private)
├── sdf-cron-service/                3011  schedules → cron.job.due events (private)
├── app.client/
│   └── dashboard/                   git repo: React + Vite dashboard
├── app.deploy/                      local only
│   ├── docker-compose.yml           PostgreSQL, RabbitMQ, Redis
│   ├── init/                        creates one database + login per service
│   └── sql/                         reviewed SQL (reporting schema, roles)
└── app.test/                        not a git repo
    ├── docs/                        this handbook
    ├── services/<service>/api/      .http requests per service
    └── system/<service>/uat/        UAT plans and test cases per feature
```

Each service repo owns its startup, config, Docker image, health checks and database login.
Do not import another service's code or ORM models. Event schemas live with the service that
sends them; consumers copy the version they support.
