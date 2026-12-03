# 6. Way of working

**Status: proposal.** How the team plans and tracks work, who does what, and the path from an
idea to a supported release.

## Scrum and the board

Two-week sprints to start; adjust to the team's capacity. One GitHub Project, linked to the
repos' Issues and PRs.

```mermaid
flowchart LR
  B[Backlog] --> R[Ready] --> I[In progress] --> V[In review] --> Q[QA] --> D[Done]
  I -. blocked .-> X[Blocked] -. cleared .-> I
```

| Field | Values |
|---|---|
| Status | Backlog, Ready, In progress, In review, QA, Done, Blocked |
| Environment | Not deployed, DEV, UAT, PROD (tracked apart from Status) |
| Also | Sprint, Priority, Estimate, Service / area, Release, Assignee, Requirement ID |

Issue types: `Feature`, `Bug`, `Task`, `Spike`. Labels: the service (`training`, `finance`,
`data-hub`, `outreach`, `providers`, `ops`) and the concern (`database`, `security`, `migration`).

**Ready** — outcome and acceptance criteria are clear; owner, priority and estimate set;
dependencies known; data owner approvals and UAT users named.

**Done** — merged; checks pass; API / event / migration docs updated; acceptance criteria met;
UAT evidence recorded when needed. Done does **not** mean deployed to PROD.

## Team roles

The path Business Owner → Product Owner → Tech Lead is a **handoff of decisions**, not a chain
of command. Acceptance stays with the business.

| Role | Owns | Hands over |
|---|---|---|
| **Business owner** | Outcomes, policy, KPI meaning, final business acceptance | Approved definitions; UAT go / no-go |
| **Product owner** | Backlog order, scope, acceptance criteria | Ready Issues with requirement ID, examples, priority |
| **Scrum master** | Ceremonies, flow, removing blockers | Visible board; retrospective actions |
| **Tech lead** | Service boundaries, contracts, security design, technical trade-offs | Design notes, review criteria, estimate support |
| **UX / UI** | User journeys, screens, accessibility, empty / loading / error states | Reviewed prototype linked to the Issue |
| **Developer** | APIs, workers, integrations, tests and migrations for their change | PR linked to the Issue, with docs and deploy notes |
| **DBA / data owner** | Schema standards, indexes, logins, migration safety, backups, data quality | Reviewed migrations and grants; reconciliation rules |
| **QA** | Test scenarios with the PO, regression, evidence | Pass / fail per release candidate; defects with steps |
| **Release owner / DevOps** | CI/CD, images, environments, secrets, monitoring, rollback | Deploy record: image digest, migration version, approvals |

## From idea to release

| # | Step | Who | Leaves behind | Gate |
|---|---|---|---|---|
| 1 | **Discover** | PO, business / data owner | Problem, user, KPI meaning, data class, success measure | PO accepts the problem |
| 2 | **Refine** | PO, team | Issue with story, criteria, priority, estimate ([07](07-requirements.md)) | Ready |
| 3 | **Design** | Tech lead, data owner, security as needed | Contract, data model, access rules, migration and rollback plan; a short decision record when boundaries change | Design review passed |
| 4 | **Build** | Developer | Code, migration, events, logs / metrics, docs on a `<type>/<name>` branch | Linked PR |
| 5 | **Review + CI** | Reviewer | Approved PR, green checks, no secrets or personal data in code | Merge to `development` |
| 6 | **DEV** | Team, QA | Health, event flow, duplicate test, Data Hub queries checked | No blockers |
| 7 | **UAT** | Release owner, QA, PO | Candidate on UAT, regression, monthly totals reconciled | Signed off; image digest noted |
| 8 | **PROD** | Release owner, on-call | Tag, same image, migrations, monitoring ([05](05-git-and-releases.md#release-checklist)) | Health and KPI checks pass |
| 9 | **Run and improve** | Service owners, PO | Incidents and feedback become Issues | Restore drills on schedule |

Defects found in UAT go back to the backlog; review comments go back to Build.

**Always, at every step:** link the requirement, design, PR, migration and release so any
number shown in the Data Hub can be traced to the decision behind it.
