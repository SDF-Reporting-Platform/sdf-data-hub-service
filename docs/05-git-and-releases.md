# 5. Git and releases

**Status: proposal.** Branches, how code moves DEV → UAT → PROD, who may do what, and how
production is watched and backed up. Same conventions as the Jalat services.

## Branches

| Branch | From | Merges into | Deploys to | Owner |
|---|---|---|---|---|
| `<type>/<kebab-name>` (e.g. `feat/trainee-kpi`, `fix/budget-rounding`) | `development` | `development` by PR | optional preview | Developer |
| `development` | — | `release/x.y` | **DEV**, automatically | Dev team (protected) |
| `release/<major>.<minor>` | `development` | `main` | **UAT** | Release owner |
| `main` | — | — | **PROD**, from tag `vX.Y.Z` | Release owner (protected) |
| `hotfix/<name>` | the PROD tag | `main`, then back to `development` | UAT smoke check, then PROD | On-call developer |

- Branch types: `feat`, `fix`, `chore`, `docs`, `refactor`, `test`.
- Commits follow Conventional Commits: `feat(data-hub): add trainee KPI`.
- Every PR links its Issue and has three parts: **What**, **Before deploying** (SQL, settings), **Tests**.
- Fixes made on a release branch also go back to `development`.

```mermaid
%%{init: {"theme": "base", "themeVariables": {"git0": "#16803C", "git1": "#2563EB", "git2": "#94A3B8", "git3": "#D97706"}}}%%
gitGraph
  commit id: "v1.0.0" tag: "v1.0.0"
  branch development
  commit id: "work"
  branch feat/trainee-kpi
  commit id: "KPI"
  checkout development
  merge feat/trainee-kpi id: "DEV deploy"
  branch release/1.1
  commit id: "QA + business UAT"
  checkout main
  merge release/1.1 id: "PROD deploy" tag: "v1.1.0"
  checkout development
  merge main id: "sync"
```

Branch colors: **green** = `main` / PROD, **blue** = `development` / DEV,
**amber** = `release/*` / UAT, and **gray** = feature work.

## Build once, promote the same image

1. A PR runs CI: install from the lockfile, lint, type-check, tests, migration check on a
   throwaway PostgreSQL, image build.
2. After merge, build the image **once** and push it to the registry.
3. Promote the **same image digest** DEV → UAT → PROD. Never rebuild between environments.
   Settings and secrets are injected at deploy time.
4. Migrations run as their own deploy step, not on app startup, and must work with the app
   version already running: **add → deploy code → backfill → remove old parts in a later release**.

## Who may do what

| GitHub user | Repo role | DEV | UAT | PROD |
|---|---|---|---|---|
| Developer | Write | Merge reviewed PRs; read logs | Help QA with a test account; no secrets or DB | No deploy, no database |
| Tech lead | Write / Maintain | Review design, contracts, PRs | Review candidate | Approves code through PR rules; cannot bypass gates alone |
| QA | Read / Triage | Run checks, file defects | Test and record evidence | None |
| Product / business owner | Read / Triage | See progress | Sign off UAT | View reports by app role only |
| DBA / data owner | Write (migrations) | Manage schemas, test data | Rehearse migrations | Migrations only through the approved job or an audited break-glass |
| Release owner / DevOps | Maintain (Admin for 1–2 people only) | Run DEV | Promote candidate | Run the tag deploy, watch, roll back |

| Environment | Deploys from | API base URL | Approval | Data and secrets |
|---|---|---|---|---|
| DEV | `development` | `https://api-dev.<your-domain>` | Automatic after CI | Made-up data; DEV secrets only |
| UAT | `release/*` | `https://api-uat.<your-domain>` | QA evidence + business sign-off (record both in the release Issue if GitHub allows only one reviewer) | UAT secrets; approved real-like data |
| PROD | Version tag on `main` | `https://api.<your-domain>` | Release owner, green CI, recorded UAT sign-off | PROD secrets, available to the deploy job only |

Replace `<your-domain>` with the registered domain (for example, `example.com`).
Configure DNS, TLS certificates, ingress/host routing, and each deploy target so the
three hostnames reach their matching environment; branch names alone do not create or
route these domains.

Protect `development`, `release/*` and `main` (PR review + required checks), limit which
branches each GitHub Environment accepts, block self-approval of protected deploys, and audit
any emergency bypass. Environment approvals for private repos depend on the GitHub plan —
check before relying on them.

## Release checklist

**Before**
- [ ] UAT signed off; QA evidence attached to the release Issue.
- [ ] Image digest to deploy = the one UAT approved.
- [ ] Migrations reviewed, ordered, backward-compatible; backup taken for risky changes.
- [ ] PROD secrets, firewall rules and service logins checked.
- [ ] Release notes, rollback / forward-fix steps and on-call contact ready.

**During**
- [ ] Run migrations, then deploy; watch health checks.
- [ ] Smoke test: sign in, open the Data Hub, check one KPI against its source.

**After**
- [ ] Watch errors, latency, event lag and report freshness for the agreed window.
- [ ] Record tag, image digest, migration version and approvals on the release Issue.

A **hotfix** may shorten discovery and UAT, but keeps review, CI, PROD approval, a patch tag,
monitoring and the merge back to `development` and any open release branch.

## Running production

**Watch:** API errors and latency, database health and size, event lag and rejected events,
report freshness, reconciliation differences, backup success. Logs carry request and event IDs,
never personal data or secrets.

**Back up:** source databases and the Data Hub database, encrypted and off the server, with
restricted credentials. A disk snapshot alone is not a database backup. The Data Hub can be
rebuilt from events only if the sources keep them — otherwise back the Data Hub up too.

**Restore:** set retention and recovery targets (decision 5 in [Solution Architecture](solution-architecture.md#decisions-needed)),
and rehearse a restore into an isolated environment every quarter.
