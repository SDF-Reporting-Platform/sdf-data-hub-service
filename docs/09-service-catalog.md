# 9. Service catalog

**Status: proposal.** The complete list of SDF microservices: what each one owns, its database,
routes, events and who may call it. One service = one git repo, one database, one login, one
Docker image. Ports and names are proposals; keep them in step with each repo's `.env.example`.

## The services

| # | Service (repo) | Port | Database | Public routes (via gateway) | Owns — the only service that may change it |
|---|---|---|---|---|---|
| 1 | `sdf-gateway-service` | 3000 | Redis only | `/auth/*` | Sign-in callback, refresh-token sessions, rate limits, routing. **No business data.** |
| 2 | `sdf-user-service` | 3001 | `sdf_user` | `/users/*` | SDF user profiles (linked to the identity provider's `sub`), roles, permissions, program / project scopes, role requests and approvals |
| 3 | `sdf-training-service` | 3002 | `sdf_training` | `/training/*` | Programs, training deliveries, enrollments, attendance, completion, trainee identity and demographics |
| 4 | `sdf-provider-service` | 3003 | `sdf_provider` | `/providers/*` | Providers, categories, approval status, approved courses |
| 5 | `sdf-finance-service` | 3004 | `sdf_finance` | `/finance/*` | Project codes, budgets per fiscal year, spending, funding contributions. The authority for money. |
| 6 | `sdf-outreach-service` | 3005 | `sdf_outreach` | `/outreach/*` | Outreach activities, social-platform figures |
| 7 | `sdf-achievement-service` | 3006 | `sdf_achievement` | `/achievements/*` | Achievement stories, outcomes, draft / approve / publish workflow |
| 8 | `sdf-data-hub-service` | 3007 | `sdf_data_hub` | `/reports/*` (read-only) | Event log, report tables, imported historical figures, reconciliation runs |
| 9 | `sdf-ticket-service` | 3008 | `sdf_ticket` | `/tickets/*` | Support tickets, assignment, comments, status |
| 10 | `sdf-notification-service` | 3009 | `sdf_notification` | — private | Templates, preferences, delivery attempts, retries (email, SMS, in-app) |
| 11 | `sdf-audit-service` | 3010 | `sdf_audit` | — private (search through `/admin/audit` with a privileged role) | Append-only audit records |
| 12 | `sdf-cron-service` | 3011 | `sdf_cron` | — private | Schedules and job-run history. **No business rules**: it only says "job X is due". |

Plus `app.client/data-hub` (React web app) and the phone app — clients, not services.

## How to tell which service owns something

1. Data belongs to the service where it is **created and changed**. Everything else reads a copy.
2. If two services need to **write** the same record, the split is wrong — move the record.
3. If a service needs another's data on every request, keep a **local copy** fed by events
   (e.g. Training keeps a copy of approved courses from `provider.course.changed`), not a live call.
4. Reports never read business services. They are built only from events by `sdf-data-hub-service`.
5. People and permissions live in `sdf-user-service`; passwords live in the identity provider — nowhere else.

## How services talk

```mermaid
flowchart LR
  subgraph Producers
    direction TB
    U[sdf-user-service]
    T[sdf-training-service]
    P[sdf-provider-service]
    F[sdf-finance-service]
    O[sdf-outreach-service]
    A[sdf-achievement-service]
    K[sdf-ticket-service]
    C[sdf-cron-service]
  end
  Broker{{"<b>RabbitMQ</b> · private<br/>exchange sdf.events<br/>one queue per consumer<br/>+ dead-letter queue"}}
  subgraph Consumers
    direction TB
    R[sdf-data-hub-service]
    N[sdf-notification-service]
    AU[sdf-audit-service]
    G[sdf-gateway-service]
    T2[sdf-training-service]
  end
  Producers -->|outbox → publish| Broker --> Consumers
  T -. "GET /internal/courses/:id<br/>(rare, client-credentials token)" .-> P
  K -. "GET /internal/users/:id" .-> U
```

**Events (default).** Each service saves its change and an outbox row in one transaction; its
publisher sends committed rows to RabbitMQ (topic exchange `sdf.events`, routing key = event
type). Each consumer has its **own queue**, handles every event idempotently and sends failures
to a dead-letter queue for replay. Format: [03 Data Hub data](03-reporting-data.md#events).

**Internal API calls (only when an answer is needed now).** Service to service on private DNS
(`<name>.svc.sdf.internal`), under `/internal/*`, with a **client-credentials token** for the
calling service — never a person's token, never a shared key. One hop only: a service called by
another must not call a third. Timeouts and a clear error if the other service is down.

**Never:** read another service's database, share tables, or join across databases.

## Event catalog

| Event (routing key) | Producer | Consumers | Data Hub table |
|---|---|---|---|
| `user.roles.changed` | user | gateway (end sessions on removal) | — |
| `user.disabled` | user | gateway (end all sessions) | — |
| `training.enrollment.changed` | training | data hub | `training_participation` |
| `provider.changed` | provider | data hub, training (local copy) | `provider_snapshot` |
| `provider.course.changed` | provider | training (local copy) | — |
| `finance.contribution.recorded` (incl. reversals) | finance | data hub | `cost_share` |
| `finance.budget.month-closed` | finance | data hub | `project_budget_monthly` |
| `outreach.activity.month-closed` | outreach | data hub | `outreach_monthly` |
| `outreach.social.captured` | outreach | data hub | `social_snapshot` |
| `achievement.changed` (incl. published) | achievement | data hub, notification | `achievement` |
| `ticket.changed` (created, assigned, closed) | ticket | notification | — |
| `notification.delivery.changed` | notification | the service that asked (by `requestedBy`) | — |
| `cron.job.due` | cron | the service named in the job (e.g. finance month close, Data Hub reconciliation) | — |
| `audit.entry` | **every** service, for privileged actions and access denials | audit | — |

New event → add it here, add its JSON Schema to the producer's `docs/events/`, and bump
`eventVersion` for any breaking change.

## Inside every service repo

Same shape as the Jalat service repos:

```
sdf-<name>-service/
├── src/
│   ├── <domain>/            controllers (thin), DTOs, use cases, repository
│   ├── internal/            /internal/* routes for other services (client-credentials only)
│   ├── events/              outbox publisher and / or consumers
│   ├── auth/                JWT guard, permission guard, scope policy
│   └── health/              /health (alive) and /ready (database + broker reachable)
├── prisma/                  schema + migrations for THIS service's database only
├── docs/events/             JSON Schema of every event this service sends
├── test/                    unit + API tests (Jest, Supertest)
├── .env.example             PORT, DATABASE_URL, RABBITMQ_URL, OIDC_ISSUER, OIDC_AUDIENCE
├── .nvmrc · Dockerfile · README.md
└── .github/workflows/       CI: lint, type-check, tests, migration check, image build
```

## Adding or splitting a service

Do it only when one of these is true: a different team owns it, it must scale or stay up on
its own, or its data has different security rules. Then:

1. Write its row in this catalog: owner, database, routes, events in and out.
2. Create the repo from the shape above; give it its own database, login, secrets and port.
3. Move the data with a reviewed migration; the old owner stops writing on the same release.
4. Add its routes to the gateway and its queues to RabbitMQ.
5. Update [02 Architecture](02-architecture.md) and the diagrams in [Solution Architecture](solution-architecture.md).
