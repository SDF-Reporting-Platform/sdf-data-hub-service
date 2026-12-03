# 3. Reporting data

**Status: proposal.** The Reporting database: what each table holds, how KPIs are counted,
what events look like and how they are applied. Tables: [`001-reporting-schema.sql`](../app.deploy/sql/001-reporting-schema.sql);
logins: [`002-reporting-roles.sql`](../app.deploy/sql/002-reporting-roles.sql).

Everything here belongs to `sdf-reporting-service` and its database `sdf_reporting`; it is fed
only by events from RabbitMQ. Reporting holds **copies and calculations only**. The source service stays the truth. Any
report can be rebuilt from dated source facts, written KPI rules and a chosen period.

## Tables

```mermaid
erDiagram
  SOURCE_EVENT ||--o| PROVIDER_SNAPSHOT : wrote
  SOURCE_EVENT ||--o| TRAINING_PARTICIPATION : wrote
  SOURCE_EVENT ||--o| COST_SHARE : wrote
  SOURCE_EVENT ||--o| PROJECT_BUDGET_MONTHLY : wrote
  SOURCE_EVENT ||--o| OUTREACH_MONTHLY : wrote
  SOURCE_EVENT ||--o| SOCIAL_SNAPSHOT : wrote
  SOURCE_EVENT ||--o| ACHIEVEMENT : wrote

  SOURCE_EVENT {
    text source_service PK
    text event_id PK
    text event_type
    int event_version
    timestamptz occurred_at
  }
  TRAINING_PARTICIPATION {
    text source_enrollment_id UK
    text reporting_person_key
    text program_code
    date enrolled_on
    text gender_code
    text status
  }
  COST_SHARE {
    text source_contribution_id UK
    text funder_code
    numeric amount
    char currency_code
    date contributed_on
  }
  HISTORICAL_REPORT_SNAPSHOT {
    text source_document
    text metric_code
    date period_start
    text temporal_scope
    numeric metric_value
    boolean verified
  }
```

| Table | One row = | Used for |
|---|---|---|
| `source_event` | One accepted event | De-duplication, tracing, replay |
| `provider_snapshot` | Latest display details of one provider | Provider counts by category; stable names in old reports |
| `training_participation` | One enrollment (current state) | Enrollments, distinct trainees, gender, program, course, provider, project |
| `cost_share` | One funding contribution | Contributions by funder, period, program, project |
| `project_budget_monthly` | One project × fiscal year × month × currency | Planned vs actual, budget use. `as_of_month` = 1st of the month; values are "through month end" |
| `outreach_monthly` | One activity type × month | Proposals, meetings and other outreach counts |
| `social_snapshot` | One platform metric on one date | Followers, subscribers, visits (point-in-time, not additive) |
| `achievement` | One achievement | Dated stories and outcomes; reports show `published` only |
| `historical_report_snapshot` | One figure from an old PDF report | Keeps 2018–2026 PDF-only figures without inventing detail rows |

Every projected row stores `source_service` + `source_event_id` of the event that last wrote it.

## KPI rules to agree first

The business owner decides what a number **means**; the team decides how to build it.
Do not settle a business question silently in SQL.

| KPI | Proposed rule | Still to decide |
|---|---|---|
| Enrollments | Count enrollment rows in the period | Are cancelled / withdrawn excluded? |
| Distinct trainees | Distinct `reporting_person_key` in the period | — Never add monthly distinct counts to get a year: one person can appear in many months |
| Female participation | Show numerator, denominator and % | Female enrollments ÷ all enrollments, or distinct females ÷ distinct people with known gender? |
| Cost share | Sum contributions per funder **and currency** | Reporting currency and dated exchange rate before mixing currencies |
| Budget use | Actual to the as-of date ÷ approved budget, same project, fiscal year and currency | Do commitments count as actual? Paid, accrued or committed? |
| Social figures | Latest snapshot in the period, or change from the previous one | — Never sum snapshots |
| Cumulative totals | Computed from row-level history where it exists | Imported PDF cumulative figures stay separate so they are not counted twice |

Also agree: fiscal-year calendar, report time zone, when a month is closed.

## Events

Every event uses the same envelope and carries only fields a consumer needs:

```json
{
  "eventId": "uuid-from-producer",
  "eventType": "training.enrollment.changed",
  "eventVersion": 1,
  "occurredAt": "2026-10-31T16:00:00Z",
  "producer": "training",
  "entityId": "enrollment-id",
  "data": {
    "reportingPersonKey": "stable-pseudonymous-key",
    "programCode": "JOINT_TRAINING",
    "providerId": "provider-id",
    "projectCode": "S4C-ADB",
    "enrolledOn": "2026-10-01",
    "completedOn": null,
    "genderCode": "female",
    "status": "enrolled"
  }
}
```

- `eventId` is unique per producer. A breaking change to `data` means a new `eventVersion`;
  the worker supports the old version until every producer has moved.
- `eventType` is also the RabbitMQ routing key. All events and their consumers: [09 Service catalog](09-service-catalog.md#event-catalog).
- Each service keeps its event schemas in `docs/events/` of its own repo.

### How the worker applies an event

1. Check the version and required fields. A bad event is **kept** with its reason and raises
   an alert — never dropped silently. Bad events wait in a dead-letter list for replay.
2. In **one** Reporting transaction: insert `(source_service, event_id)` into `source_event`;
   if it already exists, skip — it is a duplicate. Then insert or update the report row.
   If the update fails, the whole transaction rolls back and the event is retried.
3. Current-state data (enrollment status) is **updated in place** by its source ID; `source_event`
   keeps the history.
4. Money is **never overwritten**: Finance sends reversals or adjustments as new contributions.
5. Every month, reconcile key totals against each source service. Fix a difference by
   replaying or correcting source events — never by editing report rows by hand.

## Historical figures (2018–2026)

- Prefer source-system records. Check totals by month, program, provider and currency before
  switching users to the new reports.
- If only a PDF figure exists, put it in `historical_report_snapshot` with period, `period` or
  `cumulative` scope, dimensions (JSON), source document and verification status.
- **Never** invent enrollments or transactions from a chart total.

## Putting the schema on a database

1. Create the `sdf_reporting` database in the target environment.
2. Run the files in order from a reviewed migration job — never from a developer PC against UAT or PROD:

   ```sh
   psql "$REPORTING_DATABASE_URL" -v ON_ERROR_STOP=1 -f app.deploy/sql/001-reporting-schema.sql
   psql "$REPORTING_DATABASE_URL" -v ON_ERROR_STOP=1 -f app.deploy/sql/002-reporting-roles.sql
   ```

3. Create one **login** per program and grant it a group role: the migration job →
   `reporting_owner`, the worker → `reporting_writer`, the Reporting API → `reporting_reader`.
   Passwords live in the environment's secret store.
4. Deploy the worker, then the Reporting API behind the gateway.
5. On DEV: send one test event → one row appears; send it again → nothing changes.
6. Reconcile one month against the source before turning on the production dashboard.
