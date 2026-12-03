# 1. Solution Architecture: one set of numbers SDF can trust

**Status: proposal for approval.** Nothing here is deployed yet. Hostnames and service names are examples.

## In one minute

**The problem.** SDF's monthly and annual figures — trainees, programs, providers, cost share,
budgets, outreach, achievements — are put together by hand from different places. The same
question can get two answers, and nobody can easily show where a number came from.

**The proposal.** Each team keeps owning its own data. Every time it saves a change, it also
records a small **event** in the same step. The **Data Hub** collects those
events and builds the report tables. The Data Hub web app reads approved reports from this service.

**What SDF gets.**

| | Today | With this design |
|---|---|---|
| Where numbers come from | Spreadsheets and PDFs | The system that owns the data, automatically |
| Same question, same answer | Not guaranteed | One written rule per KPI, one source |
| Proof | Hard to trace | Every number traces back to the events behind it |
| Who sees what | By file sharing | By role and program, checked on the server |
| Personal data in reports | Possible | Never: reports use a pseudonymous key, no names or contacts |
| Risk to daily work | Reports and operations mixed | Reports cannot change or slow down business data |

## How it works

SDF is built as **12 small services**. Each one has its own folder (git repo), its own database
and one job. The full list is in [09 Service catalog](09-service-catalog.md).

```mermaid
flowchart TB
  IdP["🔑 Identity provider<br/>OIDC sign-in"]

  subgraph L1["1 · Clients"]
    direction LR
    Web["<b>app.client/data-hub</b><br/>web · React"]
    Phone["<b>Phone app</b><br/>Android · iOS"]
  end

  subgraph L2["2 · Edge — public door"]
    direction LR
    GW["<b>sdf-gateway-service</b><br/>HTTPS · CORS · size limits<br/>checks JWT access token<br/>/auth/refresh → new token<br/>rate limit per user + IP<br/>routes · request ID · logs"]
    Redis[("<b>Redis</b> · private<br/>rate-limit counters<br/>refresh-token sessions<br/>revoked tokens")]
  end

  subgraph L3["3 · Business services — each with its own database + outbox"]
    direction LR
    subgraph R2[" "]
      direction TB
      O["<b>sdf-outreach-service</b><br/>activities · social"]
      A["<b>sdf-achievement-service</b><br/>stories · publish"]
      K["<b>sdf-ticket-service</b><br/>support tickets"]
    end
    subgraph R1[" "]
      direction TB
      U["<b>sdf-user-service</b><br/>users · roles · scopes"]
      T["<b>sdf-training-service</b><br/>programs · enrollments"]
      P["<b>sdf-provider-service</b><br/>providers · courses"]
      F["<b>sdf-finance-service</b><br/>budgets · cost share"]
    end
  end

  MQ{{"<b>4 · RabbitMQ</b> · private<br/>events: change saved → event sent"}}

  subgraph L5["5 · Data Hub — read-only copy"]
    direction LR
    R["<b>sdf-data-hub-service</b><br/>check · skip duplicates · build<br/>read-only Data Hub API"]
    RDB[("<b>sdf_data_hub</b><br/>report tables")]
  end

  subgraph L6["Private helpers — no public address"]
    direction LR
    N["<b>sdf-notification-service</b><br/>email · SMS · in-app"]
    AU["<b>sdf-audit-service</b><br/>append-only log"]
    C["<b>sdf-cron-service</b><br/>scheduled jobs"]
  end

  Web & Phone -. sign in .-> IdP
  Web & Phone ==>|"HTTPS + JWT"| GW
  GW <--> Redis
  GW ==> L3
  GW ==>|/reports| R
  L3 -->|events| MQ
  C -.->|job due| MQ
  MQ --> R
  R --> RDB
  MQ -.-> N & AU

  classDef client fill:#eef2ff,stroke:#4f46e5,color:#1e1b4b
  classDef edge fill:#e0f2fe,stroke:#0284c7,color:#0c2a3f,stroke-width:2px
  classDef svc fill:#ecfdf5,stroke:#059669,color:#064e3b
  classDef db fill:#f8fafc,stroke:#64748b,color:#0f172a
  classDef mq fill:#fff7ed,stroke:#ea580c,color:#431407,stroke-width:2px
  classDef rep fill:#fef9c3,stroke:#ca8a04,color:#422006
  classDef priv fill:#f5f5f4,stroke:#a8a29e,color:#292524,stroke-dasharray:4 3
  class Web,Phone client
  class GW,Redis edge
  class U,T,P,F,O,A,K svc
  class RDB db
  class MQ mq
  class R rep
  class N,AU,C,IdP priv
  style L1 fill:#ffffff,stroke:#c7d2fe
  style L2 fill:#f0f9ff,stroke:#7dd3fc
  style L3 fill:#ffffff,stroke:#a7f3d0
  style R1 fill:none,stroke:none
  style R2 fill:none,stroke:none
  style L5 fill:#fffbeb,stroke:#fde68a
  style L6 fill:#fafaf9,stroke:#d6d3d1,stroke-dasharray:4 3
```

| Layer | Folder | What happens |
|---|---|---|
| **1 · Clients** | `app.client/data-hub`, phone app | The person signs in with the organization's identity provider and gets a short **JWT access token** plus a **refresh token**. |
| **2 · Edge** | `sdf-gateway-service` + Redis | The only public door. It checks the access token, gives a new one through `/auth/refresh` when it expires, slows down abusive callers and sends each call to the right service. Redis is its fast memory — counters, sessions, revoked tokens — never business data. |
| **3 · Business services** | `sdf-user-service`, `sdf-training-service`, `sdf-provider-service`, `sdf-finance-service`, `sdf-outreach-service`, `sdf-achievement-service`, `sdf-ticket-service` | The owning service checks the person's permission and program scope, then does the work — e.g. Training enrolls a trainee. It saves the record **and** an "enrollment changed" event in one step, in **its own** database: if the save fails there is no event; if it succeeds the event cannot be lost. |
| **4 · Events** | RabbitMQ | Carries each saved event to every service that needs it. If it is down, events wait safely in the outbox. |
| **5 · Data Hub** | `sdf-data-hub-service` | Checks each event, skips duplicates and updates the report tables. The Data Hub web app reads only here — a heavy report can never slow daily work. Reports trail the source by a short, agreed delay. |
| **Private helpers** | `sdf-notification-service`, `sdf-audit-service`, `sdf-cron-service` | Send messages, keep the audit log, and say when scheduled jobs are due. No public address. |

No service reads another service's database. Thick arrows are user calls; thin arrows are
events; dotted arrows are background work. Full detail: [02 Architecture](02-architecture.md).

## Who sees what

People sign in with the organization's identity provider. Their **role** decides what they
may do; their **scope** decides which programs or projects they see. The server checks both on
every request.

After sign-in the app holds two keys: a **JWT access token** that works for about 15 minutes,
and a **refresh token** that quietly gets a new one. Signing out, or disabling a user, cancels
the refresh token at once, so access ends within minutes.

> A Program Manager for program **P-100** sees P-100's figures. Asking for **P-200** is
> refused (`403`) — even if they edit the web address.

Detail: [04 Security and access](04-security-and-access.md).

## Demo script (about 6 minutes)

| # | Show | Point to make |
|---|---|---|
| 1 | Sign in on a laptop and a phone; open the Data Hub | One sign-in, any device |
| 2 | Program Manager account: open P-100, then try P-200 | Access is enforced by the server, per program |
| 3 | Add a demo enrollment in Training | The record and its event are saved together |
| 4 | Watch the Data Hub update | It is fed by events, never by reading Training's database |
| 5 | Filter by month and program; open the KPI definition | Every number has a written rule and matches its source |
| 6 | Health page, event delay, logs, last backup, DEV → UAT → PROD | It can be run, watched and restored |

If steps 3–6 are not built yet, present them as the **planned** flow and say so clearly.

## Decisions we need from you

| # | Decision | Recommendation | Owner |
|---|---|---|---|
| 1 | Who owns each data area and each KPI | Name one data owner per area | Business owners |
| 2 | Microservices: the 12 services and who owns each | **Approve the service list** ([09](09-service-catalog.md)); build them in the order of the delivery plan below | CTO, tech lead |
| 3 | Identity provider, role names, who approves access | Use the organization's existing sign-in (OIDC) | CTO, business owners |
| 4 | Domain and public routes | Two public names: `app.` for the Data Hub, `api.` for all APIs | CTO, DevOps |
| 5 | Report freshness, uptime, backup retention, recovery time | Agree numbers before UAT | CTO, business owners |
| 6 | KPI rules: enrollments vs people, female %, cancellations, fiscal year, time zone, currency | Agree before building each KPI | Business owner, data owner |
| 7 | Which 2018–2026 historical figures are verified, cumulative or PDF-only | Keep PDF figures separate from live data | Data owner |

## Delivery plan

| Phase | What we deliver | Finished when |
|---|---|---|
| 1. Foundation | Repo template, `sdf-gateway-service` + Redis, `sdf-user-service` (roles, scopes), access + refresh tokens, PostgreSQL, RabbitMQ, CI, DEV environment | A signed-in user calls one API on DEV and sees only their scope |
| 2. Data Hub pilot | `sdf-training-service` → RabbitMQ → `sdf-data-hub-service` → **one** KPI in the Data Hub, with access rules | That KPI matches Training's own total for one month |
| 3. Production ready | UAT with real-like data, backups and a restore drill, monitoring, release approvals | UAT signed off; restore rehearsed |
| 4. Grow | Provider, finance, outreach, achievement, ticket, notification, audit and cron services; more KPIs | Each has an owner, a catalog row, events and alerts |

**Ask:** approve decisions 1–4 so phase 1 can start, and name the business owner for the pilot KPI.
