# SDF Data Hub Platform

A proposal for how SDF can produce trusted monthly and annual reports while each business
service keeps owning its own data. Nothing here is deployed yet: hostnames, services and
tools are proposals until the CTO and business owners approve them.

```
SDF-Data-Hub-Architecture/
├── README.md                     start here
├── docs/                         the handbook, numbered in reading order (docs/README.md)
│   ├── solution-architecture.md  the short brief for the CTO: picture, demo, decisions, phases
│   ├── 02-architecture.md        services, gateway + Redis, data flow, environments, hostnames, folders
│   ├── 03-reporting-data.md      Data Hub tables, KPI rules, events, historical load
│   ├── 04-security-and-access.md sign-in, JWT access / refresh tokens, roles, scopes, endpoints
│   ├── 05-git-and-releases.md    branches, DEV → UAT → PROD, release checklist, operations
│   ├── 06-way-of-working.md      Scrum board, team roles, from idea to release
│   ├── 07-requirements.md        how business and tech write one requirement, with an example
│   ├── 08-tech-stack.md          tools, local setup, coding and database rules, upkeep
│   ├── 09-service-catalog.md     the 12 microservices: ports, databases, routes, events, repo shape
│   ├── 10. deployment-and-data-flow.md request and Data Hub paths, environments and data handling
│   ├── 11. database-ownership-and-responsibilities.md service ownership and Data Hub events
│   └── 12.ready-deploy-vps-cpu4-ram16G.md  4-vCPU / 16-GB Swarm, MCP, Prometheus, Grafana, Telegram alerts
├── api.deploy/
│   ├── api/
│   │   ├── cron-internal/
│   │   ├── data-hub/
│   │   ├── notification/
│   │   ├── ticket/
│   │   └── user/
│   └── sql/
│       ├── 001-data-hub-schema.sql    Data Hub tables (PostgreSQL)
│       └── 002-data-hub-roles.sql     owner / writer / reader roles and grants
```

## Reading order

| You are | Read |
|---|---|
| CTO, business owner | [Solution Architecture](docs/solution-architecture.md), then the decisions at its end |
| Tech lead, developer | [Solution architecture](docs/solution-architecture.md), [02 Architecture](docs/02-architecture.md), [09 Service catalog](docs/09-service-catalog.md), [03 Data Hub data](docs/03-reporting-data.md), [04 Security](docs/04-security-and-access.md), [08 Tech stack](docs/08-tech-stack.md) |
| DevOps, release owner | 02, [05 Git and releases](docs/05-git-and-releases.md), 08, [12 VPS deployment](docs/12.ready-deploy-vps-cpu4-ram16G.md) |
| Product owner, QA | 01, [06 Way of working](docs/06-way-of-working.md), [07 Requirements](docs/07-requirements.md) |
| Database admin | 03, [`api.deploy/sql/`](api.deploy/sql/) |

## Rules for this folder

- `sdf.app` is an **example** domain. Use the domain SDF owns before creating any DNS record.
- Mark anything not yet live as **proposal**; never present a box in a diagram as running without proof.
- Update a doc in the same change that makes it untrue, and write the date the facts were checked.
