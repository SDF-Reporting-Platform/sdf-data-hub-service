# 8. Tech stack

**Status: proposal.** The starting tool set for a small team, and the rules for using it.
Pin every version in the repo and update through reviewed PRs.

## Start with the minimum

NestJS microservices (the 12 in [09](09-service-catalog.md)), the gateway with Redis,
PostgreSQL, RabbitMQ, the Data Hub web app, Docker Compose for local development, Docker Swarm for a
single-VPS pilot, GitHub Actions and monitoring. Add MQTT, Kubernetes or extra services **only**
when a requirement, a measured bottleneck or an operations need justifies the cost.

| Layer | Tool | Rule |
|---|---|---|
| Language | TypeScript on the current **Node.js LTS** (Node 26 at the time of writing) | Pin the major in `.nvmrc` and the Docker image; commit the lockfile; `npm ci` in CI. Never a non-LTS Node in production. |
| API | NestJS (REST) + `@nestjs/swagger` | Thin controllers, DTO validation, use cases in services. Swagger UI private or signed-in only in PROD. |
| Data Hub web app | React + TypeScript + Vite | API client typed from the OpenAPI document; accessible charts for approved KPIs only. |
| Database | PostgreSQL, latest major the host supports | Same major locally, in CI and in PROD; keep minor updates current. |
| ORM / migrations | Prisma (current stable major) + reviewed SQL for report views and indexes | Prisma for typed CRUD and migrations; parameterized SQL for complex reports. No pre-release versions in production. |
| Events | Outbox table in each service's database + **RabbitMQ** (private), via `@nestjs/microservices` | Topic exchange `sdf.events`, durable queue per consumer, dead-letter queue, publisher confirms. Consumers are idempotent. Not used for request / reply. |
| Service calls | REST on `/internal/*`, private DNS, client-credentials token | One hop only; timeouts; never a person's token or a shared key. |
| API gateway | `sdf-gateway-service` (NestJS) behind Caddy for TLS; Kong / Traefik as the alternative | JWT access-token check (JWKS), `/auth/refresh` with rotation, rate limits, routing, request IDs. No business rules. See [02](02-architecture.md#the-gateway) and [04](04-security-and-access.md#tokens-access-and-refresh). |
| Redis | Redis (private, password + TLS), from phase 1 | Gateway only at first: rate-limit counters, refresh-token sessions, revoked `jti`s, JWKS cache. Short-lived data only; PostgreSQL stays the record. Later: cache and BullMQ jobs when needed, with eviction, retry and persistence defined first. |
| Operator tooling | Claude Code with an optional, separate MCP server | Private VPN/tunnel only; narrow, allowlisted read-only tools by default. No Docker socket, unrestricted shell, or production secrets. See [12 VPS deployment](12.ready-deploy-vps-cpu4-ram16G.md). |
| Device messages | MQTT (Mosquitto), **only if a device needs it** | Not a business-event bus. Authenticate clients, TLS, topic ownership, QoS; save data before acting on it. |
| Containers | Docker Desktop (Linux containers) + Docker Compose for local development; Docker Swarm for a single-VPS pilot | Build images in CI, pin deployed images by digest, and keep the Swarm manager private. A single-node Swarm is not highly available. |
| CI/CD | GitHub Actions + GitHub Container Registry | See [05](05-git-and-releases.md#build-once-promote-the-same-image). |
| Hosting | One Ubuntu LTS server with Docker Swarm + Caddy for a single-host pilot, or a managed app platform | Pick one and document rollback. Only HTTPS and restricted SSH open; use managed PostgreSQL if budget allows. |
| Production DB | Managed PostgreSQL with point-in-time recovery if budget allows; otherwise a private PostgreSQL server | Separate login per service; encrypted off-server backups; rehearse restore. |
| Files / backups | S3-compatible object storage | Private buckets, scoped keys, lifecycle rules. |
| Monitoring | Prometheus, Grafana, Alertmanager, node-exporter, cAdvisor, Loki, Alloy | Prometheus collects and evaluates metrics; Grafana dashboards/query; Alertmanager routes alerts; Alloy ships logs to Loki. See responsibilities below. |
| Quality | ESLint + Prettier, Jest, Supertest, Playwright | Tests follow requirements and failure cases. |

## Monitoring responsibilities

| Component | Responsibility | SDF operating rule |
|---|---|---|
| Prometheus | Scrape and store time-series metrics; provide PromQL queries; evaluate alert rules. | Scrape node-exporter, cAdvisor, NestJS metrics, and PostgreSQL/RabbitMQ exporters. Set bounded local retention and disk alerts. Treat its TSDB as operational telemetry, not an authoritative business record. |
| Grafana | Dashboards and exploration across Prometheus metrics and Loki logs. | It visualizes and queries data; it is not the metrics collector or source of truth. Keep access private behind VPN/authenticated proxy, use role-based access, and provision dashboard definitions from Git. |
| Alertmanager | Group, deduplicate, silence, and route alerts produced by Prometheus rules. | Own notification routing to the approved on-call channel. Keep tokens in secrets and exclude personal data and report contents from alerts. |
| node-exporter | Host-level CPU, memory, filesystem, network, and related OS metrics. | Expose only on the private monitoring network; do not publish its port. |
| cAdvisor | Container resource and lifecycle metrics. | Scrape privately; monitor container CPU/memory and restart patterns. |
| Alloy + Loki | Alloy collects/ships logs; Loki stores and queries logs. | Bound retention and label cardinality. Use request/correlation IDs; never log passwords, access tokens, or trainee personal data. |
| DigitalOcean agent (if DigitalOcean is selected) | Independent provider-level host metrics and alerts. | Use as a second host-monitoring layer. It complements Prometheus and application metrics; it does not replace them. |

**Ownership:** DevOps owns monitoring availability, host/container/database/broker infrastructure alerts, and shared dashboards.
Each service owner owns its application metrics, error/latency indicators, and alert thresholds.
The reporting owner defines report-freshness targets; operations alerts when those targets are missed.
Start with Prometheus rules and Alertmanager routing so there is one clear alert path.

## Local setup (Windows)

1. Install `nvm-windows`; in a **new PowerShell** window: `nvm install 26` and `nvm use 26`.
   (`nvm-windows` does not support Git Bash for switching versions.)
2. Install Docker Desktop (Linux containers) and start PostgreSQL, RabbitMQ and Redis from `api.deploy/` (`make infra`).
3. VS Code with ESLint, Prettier, Docker, GitLens and a PostgreSQL extension; REST Client for `.http` files.
4. Each repo has `.nvmrc`, `.env.example`, `.gitignore` and a lockfile. Real `.env` files are never committed.

If you use WSL instead, keep Node, `node_modules` and the project **all inside WSL** — never mix
a Windows Node with WSL `node_modules`.

## NestJS rules

- One service = one business area. Inside it, organize by feature, not by one global folder of controllers.
- Every service starts from the same repo shape ([09](09-service-catalog.md#inside-every-service-repo)).
- Validate every request at the edge; check sign-in, permission and scope before reading data
  ([04](04-security-and-access.md)); validate config at startup.
- Review the OpenAPI document with the Data Hub team before changing a public API; version breaking changes.
- JSON logs, health and readiness endpoints, graceful shutdown, request IDs, timeouts, bounded retries.
  Never retry a non-idempotent call without an idempotency key.
- Each service's outbox publisher and event consumers run as their own process; handlers are
  idempotent and expose queue lag and failure metrics.

## Database rules

1. Develop on a database you can recreate — never on production.
2. A service's migration touches only its own tables; Data Hub migrations touch only Data Hub tables.
3. Read the generated SQL of every migration; add backfill and rollback / forward-fix notes to the PR.
4. Money: `numeric` (or integer minor units) **with** a currency code. Write time zone and fiscal-year rules down.
5. Logins: migration owner, app runtime (only what it needs), Data Hub API (SELECT only),
   worker (writes Data Hub tables only). See [`002-data-hub-roles.sql`](../api.deploy/sql/002-data-hub-roles.sql).
6. `psql` for repeatable work; DBeaver or pgAdmin are fine, never over the public internet.
7. Check slow queries with `EXPLAIN (ANALYZE, BUFFERS)` on real-like non-production data before adding an index.

Local seed data: one enrollment, one cancellation, one funding contribution, one monthly report.

## Upkeep calendar

| When | Do |
|---|---|
| Every change | Review PR, migration, API / event compatibility, secrets, CI; update docs and links |
| Weekly, or on a security notice | Dependency and image updates, GitHub security alerts, failed jobs, disk trends, backups, alerts. Patch through DEV and UAT before PROD |
| Monthly | Access review and stale credentials, database growth and slow queries, rejected events, reconciliation, retention. Check Node and PostgreSQL are still supported |
| Quarterly, or after a big infrastructure change | Restore a backup to an isolated environment; check startup, migrations, Data Hub UI and recovery time; review capacity and on-call |

## Official docs

- [Node.js releases](https://nodejs.org/en/about/previous-releases) ·
  [PostgreSQL versions](https://www.postgresql.org/support/versioning/)
- NestJS: [validation](https://docs.nestjs.com/techniques/validation),
  [OpenAPI](https://docs.nestjs.com/openapi/introduction), [Prisma](https://docs.nestjs.com/recipes/prisma)
- GitHub: [repository roles](https://docs.github.com/en/organizations/managing-user-access-to-your-organizations-repositories/managing-repository-roles/repository-roles-for-an-organization),
  [protected branches](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches),
  [deployment environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)
- [Docker Swarm mode](https://docs.docker.com/engine/swarm/) ·
  [Docker Compose in production](https://docs.docker.com/compose/how-tos/production/) ·
  [Redis persistence](https://redis.io/docs/latest/management/persistence/) ·
  [Mosquitto](https://mosquitto.org/documentation/)
- Prometheus: [overview](https://prometheus.io/docs/introduction/overview/), [alerting rules](https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/), and [Alertmanager](https://prometheus.io/docs/alerting/latest/alertmanager/).
- Grafana: [data sources](https://grafana.com/docs/grafana/latest/datasources/); [Alloy collection](https://grafana.com/docs/alloy/latest/collect/).
- [Telegram Bot API](https://core.telegram.org/bots/api)
- [React](https://react.dev/) · [Vite](https://vite.dev/guide/)
