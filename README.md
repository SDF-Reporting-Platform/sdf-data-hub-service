# SDF Reporting Platform

A proposal for how SDF can produce trusted monthly and annual reports while each business
service keeps owning its own data. Nothing here is deployed yet: hostnames, services and
tools are proposals until the CTO and business owners approve them.

```
SDF-Reporting-Architecture/
├── README.md                     start here
├── docs/                         the handbook, numbered in reading order (docs/README.md)
│   ├── 01-cto-demo.md            the short brief for the CTO: picture, demo, decisions, phases
│   ├── 02-architecture.md        services, gateway + Redis, data flow, environments, hostnames, folders
│   ├── 03-reporting-data.md      reporting tables, KPI rules, events, historical load
│   ├── 04-security-and-access.md sign-in, JWT access / refresh tokens, roles, scopes, endpoints
│   ├── 05-git-and-releases.md    branches, DEV → UAT → PROD, release checklist, operations
│   ├── 06-way-of-working.md      Scrum board, team roles, from idea to release
│   ├── 07-requirements.md        how business and tech write one requirement, with an example
│   ├── 08-tech-stack.md          tools, local setup, coding and database rules, upkeep
│   └── 09-service-catalog.md     the 12 microservices: ports, databases, routes, events, repo shape
├── app.deploy/
│   └── sql/
│       ├── 001-reporting-schema.sql   reporting tables (PostgreSQL)
│       └── 002-reporting-roles.sql    owner / writer / reader roles and grants
└── exports/
    └── SDF-CTO-Demo.pdf          01-cto-demo.md as a PDF to send (re-export after editing 01)
```

## Reading order

| You are | Read |
|---|---|
| CTO, business owner | [01 CTO demo](docs/01-cto-demo.md), then the decisions at its end |
| Tech lead, developer | 01, [02 Architecture](docs/02-architecture.md), [09 Service catalog](docs/09-service-catalog.md), [03 Reporting data](docs/03-reporting-data.md), [04 Security](docs/04-security-and-access.md), [08 Tech stack](docs/08-tech-stack.md) |
| DevOps, release owner | 02, [05 Git and releases](docs/05-git-and-releases.md), 08 |
| Product owner, QA | 01, [06 Way of working](docs/06-way-of-working.md), [07 Requirements](docs/07-requirements.md) |
| Database admin | 03, [`app.deploy/sql/`](app.deploy/sql/) |

## Rules for this folder

- `sdf.app` is an **example** domain. Use the domain SDF owns before creating any DNS record.
- Mark anything not yet live as **proposal**; never present a box in a diagram as running without proof.
- Update a doc in the same change that makes it untrue, and write the date the facts were checked.
