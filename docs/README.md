# SDF Data Hub handbook

How SDF will build, secure, ship and run the Data Hub and its reporting capabilities. Written 4 Dec 2026 as a
**proposal** for the CTO and business owners; nothing here is deployed yet.

| # | Doc | For | In short |
|---|---|---|---|
| 1 | [Solution Architecture](solution-architecture.md) | CTO, business owners | Architecture overview, decisions needed, phases |
| 2 | [Architecture](02-architecture.md) | Tech lead, developers, DevOps | Who owns what data, request and Data Hub flows, environments, hostnames, folder layout |
| 3 | [Data Hub data](03-reporting-data.md) | Developers, DBA, data owner | Data Hub tables and their grain, KPI rules, event format, ingestion steps, historical load |
| 4 | [Security and access](04-security-and-access.md) | Whole team | Sign-in, roles, permissions, program / project scopes, endpoint rules |
| 5 | [Git and releases](05-git-and-releases.md) | Developers, DevOps, QA | Branches, DEV → UAT → PROD, who may deploy, release checklist, monitoring, backups |
| 6 | [Way of working](06-way-of-working.md) | Whole team | Scrum board, Ready / Done, team roles, from idea to release |
| 7 | [Requirements](07-requirements.md) | PO, business analyst, tech lead, QA | One template for business + technical requirements, worked example |
| 8 | [Tech stack](08-tech-stack.md) | Developers, DevOps, DBA | Tools, local setup, NestJS and PostgreSQL rules, upkeep calendar |
| 9 | [Service catalog](09-service-catalog.md) | Tech lead, developers, DevOps | The 12 microservices: what each owns, port, database, routes, events, internal calls, repo shape |
| 10 | [Deployment and data flow](10.%20deployment-and-data-flow.md) | Tech lead, developers, DevOps | Request and Data Hub flows, environment topology, data handling |
| 11 | [Database ownership and responsibilities](11.%20database-ownership-and-responsibilities.md) | Developers, data owners | Service ownership boundaries and Data Hub events |
| 12 | [Ready deployment: 4-vCPU, 16-GB VPS](12.ready-deploy-vps-cpu4-ram16G.md) | DevOps, release owner | Single-node Swarm pilot with Claude Code MCP, Prometheus/Grafana, and Telegram alerts |

The database files are in [`../api.deploy/sql/`](../api.deploy/sql/).

## Words used in every doc

| Word | Means |
|---|---|
| **Source service** | The service that owns a record and is the only one allowed to change it (`sdf-training-service`, `sdf-finance-service` …). |
| **Data Hub** | A read-only copy of approved facts, built from events, used for reports and analytics. |
| **Outbox** | A table in the source database; a business change and its event are saved in one transaction. |
| **Projection** | A reporting row built from one or more events. Can be rebuilt by replaying events. |
| **Role / permission / scope** | Job given to a person / one action it allows / which programs or projects it covers. |
| **Proposal** | Not agreed or not deployed yet. |
