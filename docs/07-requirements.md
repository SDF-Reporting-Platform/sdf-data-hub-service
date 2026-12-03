# 7. Requirements

**Status: proposal.** One record for the business requirement (BR) and the technical
requirements (TR) that deliver it. Acceptance criteria (AC) join the two and tell QA what to test.

- **BR** — the problem, the user and the outcome. Owned by the business / product owner.
- **TR** — the system behavior and limits. Owned by the tech lead.
- The business decides **what a number means**; the team decides **how to build it** and
  raises missing data or risks first. Unknowns are written as `TBD (owner, due date)`, never guessed.

## How to run the conversation

1. Who needs the information, for which decision, and when?
2. Define the words: is a "trainee" an enrollment or a person? Which statuses count? Which
   date puts a record in a month? How is unknown gender shown? Cumulative or per period?
3. Which service owns the source data, and who may correct it?
4. Write examples in business language; review them with the tech lead and data owner.
5. Turn them into TRs: event / API, fields and grain, query, access and privacy, backfill,
   freshness and speed, failures and alerts, backup impact.
6. Link BR → TR → Issue → PR → test evidence → release, and keep the links current.

## Template

Copy into the GitHub Issue:

```text
ID / title:
BR / user story / TR IDs:
Business owner / data owner:
Roles that use it:
Problem and decision it supports:
In scope / out of scope:
Definitions and calculation rules:
Source system and owner:
Acceptance criteria (Given / When / Then):
Data class, permission(s), scope, endpoint(s):
Technical requirements (service, event / API, grain, query):
Freshness, speed, availability, retention:
Backfill and reconciliation plan:
Failures, retries, alerts, recovery:
Open questions (owner + due date):
Approvals and links (BR, TR, Issue, PR, tests, release):
```

## Worked example: monthly trainees

**BR-TRAIN-01** — Program managers need trusted monthly participation figures by period,
program and gender to monitor participation and prepare the monthly report in the Data Hub.

**US-TRAIN-01** — As a Program Manager for a program, I want its monthly trainee figures so
that I can monitor participation and prepare the Data Hub report.

**Agreed rules (example — replace with SDF's decision):** count distinct people by
`reporting_person_key` in the period; include enrolled and completed; exclude cancelled and
withdrawn; use the SDF reporting time zone; female % = distinct females ÷ distinct people with
a known gender.

```gherkin
# AC-TRAIN-01A
Scenario: Monthly distinct trainees by program
  Given enrollments for October 2026 are reconciled with Training
  When the user picks October 2026 and a program
  Then each reporting_person_key is counted once for that program and month
  And cancelled and withdrawn enrollments are left out
  And the total matches the approved source total

# AC-TRAIN-01B
Scenario: Female participation
  Given people with a known gender
  When the report shows the female participation rate
  Then the numerator is distinct people with gender "female"
  And the denominator is distinct people with a known gender
  And both numbers are shown next to the percentage

# AC-TRAIN-01C
Scenario: Only assigned programs
  Given the user is Program Manager for "P-100"
  When they ask for "P-100"
  Then they get the figures
  When they ask for "P-200"
  Then they get 403 and no figures

# AC-TRAIN-01D
Scenario: No report permission
  Given the user has no reporting permission
  When they ask for a trainee report
  Then they get 403 and a security audit event is logged without trainee data
```

| TR | Requirement | AC |
|---|---|---|
| `TR-TRAIN-DATA` | Training sends versioned enrollment events with a pseudonymous key and approved fields only; never names or contacts | 01A, 01B |
| `TR-TRAIN-PROJ` | Data Hub de-duplicates events, keeps one current row per enrollment, applies the time zone / status rules, supports reconciliation | 01A, 01B |
| `TR-TRAIN-API` | Read-only `GET /v1/reports/trainees?period=2026-10&programId=P-100`, filtered by the caller's program scope | 01A, 01C |
| `TR-TRAIN-AUTH` | Sign-in and `reports.trainees.read` required; role and scope checked on every request; deny by default; denials audited without personal data | 01C, 01D |
| `TR-TRAIN-OPS` | Measure freshness, API latency / errors and consumer failures; define retries, alerts and recovery | operational ACs in the Issue |

Freshness ("within N minutes of a source change") and speed ("p95 under N seconds for a
12-month range at N users") are agreed with users and operations, then written in the Issue —
there are no default numbers.

## When a definition changes

Record who approved it, when it starts, whether old reports are restated, and how old and new
numbers will be explained. Keep IDs stable (`BR-TRAIN-01`, `TR-TRAIN-01`) so code, database
and the Data Hub implementation keep the same meaning.
