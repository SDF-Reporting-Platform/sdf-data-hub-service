# 4. Security and access

**Status: proposal.** Role names and scopes are for the business owner and data owner to approve.

## Four separate ideas

| Idea | Example | Gives access? |
|---|---|---|
| **User type** — who the person is | staff, executive, QA tester | **No.** Description only. |
| **Role** — the job assigned to them | Program Manager | Yes, through its permissions |
| **Permission** — one action | `reports.trainees.read` | Yes |
| **Scope** — which data | program `P-100`, project `S4C-ADB` | Limits every permission |

A person can hold several roles; their permissions are the union, always limited by scope.
GitHub access and app roles are separate too: repo access gives no SDF data, and an app role
gives no repo or deploy rights (see [05 Git and releases](05-git-and-releases.md#who-may-do-what)).

## Rules

- **Deny by default.** Every route, export and admin endpoint needs a permission.
- The identity provider (OIDC) proves who the person is. NestJS checks the token with a
  standard guard; **never** trust a role, user type or scope sent by the client.
- Check the permission (role guard) **and** the scope (scope policy) on every request.
- Put the scope in the database query itself (`WHERE program_code = ANY(:scopes)`). A filter in
  the UI is not security. Do not reveal whether out-of-scope records exist.
- `401` = no or bad sign-in. `403` = signed in but no permission or out of scope.
- The Data Hub returns approved aggregates only — never trainee names or contact details.
- Log access denials and privileged changes, without personal data.
- Separate logins for people, services, migrations and deployments. No shared superuser.
- Do not build password handling; use the organization's identity provider.

## Where roles and scopes live

- The **identity provider** keeps passwords and proves who the person is.
- **`sdf-user-service`** keeps SDF roles, permissions and program / project scopes, and the
  approval of role requests. It is the only place they are changed.
- On every change it updates the person's claims in the identity provider, so the next access
  token carries them (within ~15 minutes). It also sends `user.roles.changed` / `user.disabled`,
  and the gateway ends that person's sessions at once when access is removed.
- Other services read roles and scopes **only from the verified token** — they never call
  `sdf-user-service` on each request.

## Tokens: access and refresh

Sign-in uses the OIDC **authorization code flow with PKCE**: the app sends the person to the
identity provider, gets back a code, and the gateway's `/auth` endpoints swap it for tokens.

| Token | Lives | Kept where | Used for |
|---|---|---|---|
| **Access token** (JWT, signed by the identity provider) | ~15 minutes | Web: in memory only (never `localStorage`). Phone: in memory | `Authorization: Bearer …` on every API call. Checked by the gateway and again by the service |
| **Refresh token** | ~8 hours idle / 7 days max (to agree) | Web: `httpOnly`, `Secure`, `SameSite=Strict` cookie sent only to `/auth/*`. Phone: Keychain (iOS) / Keystore (Android). Server side: a session in Redis | Getting a new access token from `POST /auth/refresh` |
| **ID token** | Short | Not sent to APIs | Showing the person's name in the app |

```mermaid
sequenceDiagram
  autonumber
  participant App as Browser / phone
  participant GW as API gateway
  participant R as Redis
  participant IdP as Identity provider
  participant S as Service
  App->>IdP: sign in (code flow + PKCE)
  IdP-->>App: code
  App->>GW: POST /auth/callback (code)
  GW->>IdP: swap code for tokens
  GW->>R: save refresh-token session
  GW-->>App: access JWT + refresh cookie
  App->>GW: GET /reports/trainees (Bearer JWT)
  GW->>R: rate limit + revoked jti?
  GW->>S: forward with request ID
  S-->>App: 200 (after its own permission + scope check)
  Note over App,GW: access token expired → 401
  App->>GW: POST /auth/refresh (cookie)
  GW->>R: rotate: old refresh token dead, new one saved
  GW-->>App: new access JWT + new refresh cookie
```

**Rules**

- **Rotate on every use.** If an old refresh token is used again, treat it as stolen: delete the
  whole session (all its tokens) and make the person sign in again.
- **Sign out and disabling a user** delete the Redis session at once. For urgent cases the
  access token's `jti` goes on the revoked list until it expires, so access ends immediately.
- Role or scope changes take effect at the next refresh (within ~15 minutes); for urgent removals, revoke.
- Access tokens carry only what services need (`sub`, roles, permissions, scopes, `aud`,
  `exp`, `jti`) — no personal data.
- Machine-to-machine calls (worker, cron) use the **client credentials** flow with their own
  identity, never a person's token, and have no refresh token.
- Never log tokens or cookies; never put a token in a URL.

## App roles

| Role | Can | Cannot |
|---|---|---|
| **Executive Viewer** | Read approved organization-wide data in the Data Hub and published reports | Edit anything; see trainee-level data |
| **Program Manager** | Read metrics, training activity, provider performance, achievements for assigned programs | Other programs; finance edits; identity records |
| **Finance Analyst** | Read budget, spending and cost-share reports for assigned projects | Change finance records through the Data Hub (fixes are made in Finance) |
| **Data Steward** | Review data-quality issues, reconciliation results, import status; start a reconciliation run | Edit report rows or source records directly |
| **Content Editor** / **Publisher** | Draft and edit achievements / approve and publish them | An editor cannot publish if approval separation is required |
| **QA Tester** | Read test reports in DEV / UAT | Any PROD access by default |
| **App Administrator** | Assign roles to users | Gets no finance, trainee, GitHub or server rights from this role |

## Role → permission → endpoint

| Role | Permission | Endpoint | Scope |
|---|---|---|---|
| Executive Viewer | `reports.dashboard.read`, `reports.published.read` | `GET /v1/reports/summary`, `GET /v1/reports/published` | Whole organization, aggregates only |
| Program Manager | `reports.trainees.read`, `reports.programs.read` | `GET /v1/reports/trainees`, `GET /v1/reports/programs/:programId` | Assigned `programId`s |
| Finance Analyst | `reports.finance.read` | `GET /v1/reports/finance/budgets`, `GET /v1/reports/finance/cost-shares` | Assigned `projectCode`s |
| Data Steward | `reports.data-quality.read`, `reports.reconciliation.run` | `GET /v1/admin/data-quality`, `POST /v1/admin/reconciliation-runs` | Assigned data areas |
| Content Editor / Publisher | `achievements.write`, `achievements.publish` | `POST /v1/achievements`, `POST /v1/achievements/:id/publish` | Assigned programs |
| App Administrator | `users.roles.manage` | `GET/POST /v1/users/:id/roles` (`sdf-user-service`) | Role assignment only |
| Data Hub worker (service, not a person) | `reporting.events.consume` | Internal consumer, no HTTP route | Private network, own credentials, no Data Hub sign-in |

Write each route's rule in its OpenAPI description, like this:

```text
GET /v1/reports/trainees?period=2026-10&programId=P-100
  sign-in:     required (OIDC access token)
  permission:  reports.trainees.read
  scope:       programId must be in the caller's program scopes
  returns:     aggregates only, never names or contact details
  errors:      401 not signed in · 403 no permission or out of scope
```

Example token claims (exact names depend on the identity provider):

```json
{
  "sub": "user-123",
  "roles": ["program_manager"],
  "permissions": ["reports.trainees.read"],
  "program_scopes": ["P-100"],
  "environment": "uat"
}
```

## Data protection

- Trainee identity stays in Training. Events carry a pseudonymous `reportingPersonKey`.
- Classify the data of every new feature during discovery ([07 Requirements](07-requirements.md)).
- Do not copy production personal data into DEV or local databases.
- Never log tokens, connection strings or trainee details.
