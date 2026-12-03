-- SDF Reporting: tables of the Reporting database (PostgreSQL 13+).
-- Status: proposal. Run from the migration job with: psql -v ON_ERROR_STOP=1 -f 001-reporting-schema.sql
-- Safe to run twice (IF NOT EXISTS). Rules and table meanings: docs/03-reporting-data.md
--
-- Reporting holds copies and calculations only; each source service stays the truth.
-- IDs from other services (provider_id, project_code ...) are plain references, not foreign keys.
-- Every projected row keeps (source_service, source_event_id) = the event that last wrote it.

CREATE SCHEMA IF NOT EXISTS reporting;

-- One row per accepted event: de-duplication, tracing and replay.
CREATE TABLE IF NOT EXISTS reporting.source_event (
    source_service   text        NOT NULL,
    event_id         text        NOT NULL,
    event_type       text        NOT NULL,
    event_version    integer     NOT NULL DEFAULT 1 CHECK (event_version > 0),
    source_entity_id text,
    occurred_at      timestamptz NOT NULL,
    accepted_at      timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (source_service, event_id)
);

CREATE INDEX IF NOT EXISTS source_event_accepted_at_idx
    ON reporting.source_event (accepted_at);

-- Latest display details of one provider (keeps names stable in old reports).
CREATE TABLE IF NOT EXISTS reporting.provider_snapshot (
    provider_id       text        PRIMARY KEY,
    provider_name     text        NOT NULL,
    provider_category text,
    provider_status   text,
    updated_at        timestamptz NOT NULL DEFAULT now(),
    source_service    text        NOT NULL,
    source_event_id   text        NOT NULL,
    FOREIGN KEY (source_service, source_event_id)
        REFERENCES reporting.source_event (source_service, event_id) ON DELETE RESTRICT
);

-- One enrollment, current state. Updated in place by (source_service, source_enrollment_id).
-- No names or contact details: reporting_person_key is pseudonymous.
CREATE TABLE IF NOT EXISTS reporting.training_participation (
    participation_id     bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_service       text        NOT NULL,
    source_event_id      text        NOT NULL,
    source_enrollment_id text        NOT NULL,
    reporting_person_key text        NOT NULL,
    program_code         text        NOT NULL,
    program_name         text,
    course_id            text,
    provider_id          text,
    provider_name        text,
    project_code         text,
    enrolled_on          date        NOT NULL,
    completed_on         date,
    gender_code          text        NOT NULL DEFAULT 'unknown',
    status               text        NOT NULL,
    recorded_at          timestamptz NOT NULL DEFAULT now(),
    UNIQUE (source_service, source_enrollment_id),
    UNIQUE (source_service, source_event_id),
    FOREIGN KEY (source_service, source_event_id)
        REFERENCES reporting.source_event (source_service, event_id) ON DELETE RESTRICT,
    CHECK (completed_on IS NULL OR completed_on >= enrolled_on)
);

CREATE INDEX IF NOT EXISTS training_participation_date_program_idx
    ON reporting.training_participation (enrolled_on, program_code);
CREATE INDEX IF NOT EXISTS training_participation_provider_idx
    ON reporting.training_participation (provider_id, enrolled_on);
CREATE INDEX IF NOT EXISTS training_participation_person_idx
    ON reporting.training_participation (reporting_person_key, enrolled_on);

-- One funding contribution. Never overwritten: corrections arrive as new rows (reversal / adjustment).
CREATE TABLE IF NOT EXISTS reporting.cost_share (
    cost_share_id          bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_service         text          NOT NULL,
    source_event_id        text          NOT NULL,
    source_contribution_id text          NOT NULL,
    delivery_id            text,
    program_code           text,
    project_code           text,
    provider_id            text,
    funder_code            text          NOT NULL,
    amount                 numeric(18,2) NOT NULL CHECK (amount >= 0),
    currency_code          char(3)       NOT NULL,
    contributed_on         date          NOT NULL,
    UNIQUE (source_service, source_contribution_id),
    UNIQUE (source_service, source_event_id),
    FOREIGN KEY (source_service, source_event_id)
        REFERENCES reporting.source_event (source_service, event_id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS cost_share_date_project_idx
    ON reporting.cost_share (contributed_on, project_code, funder_code);

-- One project x fiscal year x month x currency. as_of_month = 1st of the month; values are "through month end".
CREATE TABLE IF NOT EXISTS reporting.project_budget_monthly (
    budget_snapshot_id bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_service     text          NOT NULL,
    source_event_id    text          NOT NULL,
    project_code       text          NOT NULL,
    fiscal_year        integer       NOT NULL,
    as_of_month        date          NOT NULL CHECK (EXTRACT(DAY FROM as_of_month) = 1),
    planned_amount     numeric(18,2) NOT NULL CHECK (planned_amount >= 0),
    actual_amount      numeric(18,2) NOT NULL CHECK (actual_amount >= 0),
    currency_code      char(3)       NOT NULL,
    UNIQUE (source_service, source_event_id),
    UNIQUE (project_code, fiscal_year, as_of_month, currency_code),
    FOREIGN KEY (source_service, source_event_id)
        REFERENCES reporting.source_event (source_service, event_id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS project_budget_year_month_idx
    ON reporting.project_budget_monthly (fiscal_year, as_of_month, project_code);

-- One outreach activity type x month.
CREATE TABLE IF NOT EXISTS reporting.outreach_monthly (
    outreach_monthly_id bigint  GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_service      text    NOT NULL,
    source_event_id     text    NOT NULL,
    activity_code       text    NOT NULL,
    period_month        date    NOT NULL CHECK (EXTRACT(DAY FROM period_month) = 1),
    activity_count      integer NOT NULL CHECK (activity_count >= 0),
    UNIQUE (source_service, source_event_id),
    UNIQUE (activity_code, period_month),
    FOREIGN KEY (source_service, source_event_id)
        REFERENCES reporting.source_event (source_service, event_id) ON DELETE RESTRICT
);

-- One platform metric on one date. Point-in-time totals: never sum them.
CREATE TABLE IF NOT EXISTS reporting.social_snapshot (
    social_snapshot_id bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_service     text          NOT NULL,
    source_event_id    text          NOT NULL,
    platform_code      text          NOT NULL,
    metric_code        text          NOT NULL,
    captured_on        date          NOT NULL,
    metric_value       numeric(20,2) NOT NULL CHECK (metric_value >= 0),
    UNIQUE (source_service, source_event_id),
    UNIQUE (platform_code, metric_code, captured_on),
    FOREIGN KEY (source_service, source_event_id)
        REFERENCES reporting.source_event (source_service, event_id) ON DELETE RESTRICT
);

-- One achievement. Reports show published = true only.
CREATE TABLE IF NOT EXISTS reporting.achievement (
    achievement_id  text        PRIMARY KEY,
    source_service  text        NOT NULL,
    source_event_id text        NOT NULL,
    achieved_on     date        NOT NULL,
    title           text        NOT NULL,
    summary         text        NOT NULL,
    outcome         text,
    program_code    text,
    project_code    text,
    published       boolean     NOT NULL DEFAULT false,
    updated_at      timestamptz NOT NULL DEFAULT now(),
    UNIQUE (source_service, source_event_id),
    FOREIGN KEY (source_service, source_event_id)
        REFERENCES reporting.source_event (source_service, event_id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS achievement_date_idx
    ON reporting.achievement (achieved_on, published);

-- One figure copied from an old (PDF) report. Never mixed into the row-level tables above.
-- period_start = 1st of a month, period_end = last day of a month.
CREATE TABLE IF NOT EXISTS reporting.historical_report_snapshot (
    snapshot_id     bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    import_key      text          NOT NULL,
    source_document text          NOT NULL,
    metric_code     text          NOT NULL,
    period_start    date          NOT NULL,
    period_end      date          NOT NULL,
    temporal_scope  text          NOT NULL CHECK (temporal_scope IN ('period', 'cumulative')),
    dimensions      jsonb         NOT NULL DEFAULT '{}'::jsonb,
    metric_value    numeric(20,2) NOT NULL,
    currency_code   char(3),
    verified        boolean       NOT NULL DEFAULT false,
    verified_by     text,
    verified_at     timestamptz,
    imported_at     timestamptz   NOT NULL DEFAULT now(),
    UNIQUE (source_document, import_key),
    CHECK (period_start <= period_end),
    CHECK (EXTRACT(DAY FROM period_start) = 1),
    CHECK (period_end = (date_trunc('month', period_end) + interval '1 month - 1 day')::date),
    CHECK (NOT verified OR (verified_by IS NOT NULL AND verified_at IS NOT NULL))
);

CREATE INDEX IF NOT EXISTS historical_snapshot_period_metric_idx
    ON reporting.historical_report_snapshot (period_start, period_end, metric_code, temporal_scope);
