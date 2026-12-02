# Security

How Stark VMS is protected, how that is checked, and which risks are knowingly accepted.
Scope: `vms-backend` (Spring Boot API on Render), `vms_stark` (Flutter Web on Netlify), hosted MySQL, GitHub.

## Threat model (short)

| Asset | Who might attack | Main threats |
|---|---|---|
| Vehicle records | Internet strangers, a signed-in user with too much access | Unauthorized read/change/delete, injection |
| Admin account | Internet strangers (the login is public) | Password guessing, stolen token |
| Secrets (DB password, `JWT_SECRET`) | Anyone with repo or log access | Leak via git, logs, frontend bundle |
| Availability | Anyone | Request floods against login (BCrypt is CPU-heavy) |

Trust boundaries: browser → API (HTTPS, bearer token), API → MySQL (TLS, `sslMode=REQUIRED`), GitHub → Render/Netlify (deploy).

## Security requirements matrix

Status: **PASS** verified by a test or by reading the code/configuration · **FAIL** a control is missing or weak (accepted risks are listed below) · **NOT VERIFIED** no evidence yet, and why · **NOT APPLICABLE** with the reason in the row. **Only the rows added or changed on 2026-12-03 (list query abuse, lost updates, mass assignment, unknown company, MFA, and the SQL-injection wording) were re-checked in that change.** Every other status is carried over from the previous review and was not re-checked: in particular rows whose evidence is a CI job (CodeQL, Trivy, gitleaks, SBOM) and rows that depend on the live hosting setup (TLS/HSTS, `sslMode=REQUIRED`, Netlify headers, database grants, backups, the manual audit-log check). CI on a pushed branch re-runs the CI-backed ones; the hosting-backed ones need a check on the deployed system.

| Threat / control | Applicability | Risk | Mitigation | Verification | Status | Owner |
|---|---|---|---|---|---|---|
| SQL injection | All DB access | High | Spring Data JPA derived queries, JPQL with bound parameters and Criteria specifications (`VehicleSpecifications`); no string-built SQL anywhere | CodeQL (CI); code review | PASS | Project owner |
| NoSQL injection | — | — | No NoSQL store | — | NOT APPLICABLE | Project owner |
| XSS | Flutter UI | Medium | Flutter renders text, not HTML; API returns JSON with `CSP: default-src 'none'` | `AuthSecurityTests.responsesCarrySecurityHeaders` | PASS | Project owner |
| CSRF | API | Low | Stateless bearer tokens, no cookies → CSRF not applicable; CSRF filter disabled on purpose | `SecurityConfig` comment | PASS | Project owner |
| Clickjacking | Frontend + API | Low | `frame-ancestors 'none'`, `X-Frame-Options: DENY` (Netlify `netlify.toml`, API CSP) | Header test (API); check headers after Netlify deploy | PASS | Project owner |
| SSRF / open redirect | — | — | API makes no outbound calls and has no redirect parameters | Code review | NOT APPLICABLE | Project owner |
| Path traversal / command injection | — | — | No file paths or shell calls from user input | Code review, CodeQL | NOT APPLICABLE | Project owner |
| IDOR / BOLA | Vehicles | High | Vehicles are company-wide (no per-user ownership); access is by role | `viewerCanReadButNotChangeVehicles` | PASS | Project owner |
| Authentication | API | High | JWT HS256, issuer + expiry checked, key ≥ 32 bytes enforced at startup | `forgedOrExpiredTokensAreRejected` | PASS | Project owner |
| Authorization (RBAC) | Vehicle writes | High | `ADMIN` writes, `VIEWER` reads (`@PreAuthorize`); roles in token claim | `viewerCanReadButNotChangeVehicles` | PASS | Project owner |
| Row-level security | — | — | Not needed: no per-user data | — | NOT APPLICABLE | Project owner |
| Brute force / login throttling | Login | Medium | 5 failures per email+address, 20 per address, per 15 min → `429` + `Retry-After`; keyed on address so the admin cannot be locked out by strangers | `repeatedFailedLoginsAreThrottled` | PASS (single instance; R3) | Project owner |
| Account enumeration | Login | Low | Same `401` message for unknown email and wrong password | `wrongPasswordAndUnknownEmailGetTheSame401` | PASS | Project owner |
| Password storage | Users | High | BCrypt via delegating encoder (`{bcrypt}` prefix allows upgrades); 12+ chars for the seeded admin | `passwordIsStoredOnlyAsBcryptHash` | PASS | Project owner |
| Password reset | — | — | No self-service reset (admin sets passwords) | — | NOT APPLICABLE | Project owner |
| Session / token storage | Frontend | Medium | Token in `sessionStorage` (per tab, cleared on close) | — | FAIL (accepted: R1) | Project owner |
| Token revocation | API | Medium | None: tokens are valid until expiry (`JWT_TTL`, default 8 h) | — | FAIL (accepted: R1) | Project owner |
| Cookie flags | — | — | No cookies used | — | NOT APPLICABLE | Project owner |
| Server-side validation | All inputs | Medium | Bean Validation on DTOs, enums parsed strictly, DB constraints as final guard | `VehicleRequestValidationTests`, `MySqlMigrationTests` | PASS | Project owner |
| Safe error handling | API | Medium | One ProblemDetail shape; no stack traces/SQL in responses; `requestId` links to the log | `GlobalExceptionHandlerTests` | PASS | Project owner |
| CORS | API | Medium | Explicit origins (`CORS_ALLOWED_ORIGINS`), methods and headers | `CorsConfigTests`, preflight test | PASS | Project owner |
| Security headers | API + frontend | Medium | API: CSP, HSTS, nosniff, `Referrer-Policy: no-referrer`. Frontend: CSP (partial), XFO, nosniff, Referrer/Permissions-Policy | Header test; see R4 | PASS (API) · FAIL (frontend CSP, accepted: R4) | Project owner |
| HTTPS / TLS | All traffic | Medium | Render and Netlify terminate TLS; HSTS; DB URL with `sslMode=REQUIRED` | Deployment checklist (README) | PASS | Project owner |
| Encryption at rest | DB | Medium | Provided by the hosted MySQL provider | Provider settings | NOT VERIFIED (R5) | Project owner |
| Secret management | Backend | High | Secrets only in env vars / git-ignored `.env`; nothing secret in the frontend bundle (`API_BASE_URL` is public by design) | gitleaks (CI) | PASS | Project owner |
| Secret rotation | `JWT_SECRET`, DB password | Medium | Rotate by changing the Render env var + redeploy (rotating `JWT_SECRET` signs everyone out) | Runbook below | PASS | Project owner |
| File upload security | — | — | No uploads | — | NOT APPLICABLE | Project owner |
| PII minimization | Users | Low | Only email + password hash stored; passwords never logged (`LoginRequest.toString` masks) | `passwordIsStoredOnlyAsBcryptHash` | PASS | Project owner |
| Audit logging | Vehicle writes | Medium | `AUDIT` log line: user, action, id (no record contents); `X-Request-Id` on every line | Manual log check | PASS | Project owner |
| Backups / restore | DB | Medium | Hosted MySQL provider backups | Restore test not yet done | NOT VERIFIED (R5) | Project owner |
| Least privilege (runtime) | Container + DB | Medium | Container runs as uid 1000, JRE only; DB user `vms_app` has rights on `stark_vms` only; CI jobs `contents: read` | Dockerfile, setup SQL | PASS | Project owner |
| Health endpoint exposure | API | Low | Public `/actuator/health` shows only `UP`/`DOWN`; other actuator endpoints not exposed | `HealthCheckTests` | PASS | Project owner |
| SAST | Code | Medium | CodeQL `security-extended` (Java) | CI `codeql` | PASS | Project owner |
| Dependency scanning (SCA) | Maven + pub | Medium | Trivy fs; Dependabot weekly PRs | CI `dependencies` | PASS | Project owner |
| Secret scanning | Whole git history | Medium | gitleaks | CI `secrets` | PASS | Project owner |
| Container scanning | Backend image | Medium | Trivy image; base images pinned by digest | CI `container` | PASS | Project owner |
| IaC scanning | Dockerfile | Low | Trivy misconfig | CI `dependencies` | PASS | Project owner |
| License compliance | Dependencies | Low | Trivy license scanner (fails on restricted licenses) | CI `dependencies` | PASS | Project owner |
| SBOM | Backend | Low | CycloneDX JSON, uploaded as CI artifact | CI `backend` | PASS (backend) · FAIL (frontend, accepted: R6) | Project owner |
| List query abuse (injection through `sort`/`q`, oversized pages, wildcard scans) | `GET /api/vehicles` | Medium | `sort` is an allow-list (never a field name from the client), `size` ≤ 100, `q` ≤ 30 characters, `%`/`_` escaped, every value bound as a query parameter, bad values → `400` with fixed messages (no class or SQL names) | `VehicleSearchTests` (H2); also run by hand on MySQL 8.4.9 (2026-12-03, scratch instance); mutation check: removing the escaping fails `searchTreatsWildcardCharactersLiterally` | PASS | Project owner |
| Lost updates / concurrent edits | Vehicle `PUT` | Medium | Optimistic locking: `version` column; `PUT` must send the version it read; stale or missing → `409 STALE_VERSION`; the database re-checks at write time | `VehicleServiceTests` (3), `VehicleControllerTests.staleVersion…`, `VehicleRepositoryTests.databaseRefusesASaveMadeFromAnOlderVersion` (real H2), stale `409` by hand on MySQL | PASS | Project owner |
| Mass assignment / over-posting | Vehicle writes | Medium | The request record lists every accepted field; `id` and `version` are never copied onto the entity from the body (`version` is only compared) | `VehicleRequest`, `VehicleControllerTests` | PASS | Project owner |
| Data integrity: unknown company | Vehicle writes | Low | Server checks the company against the `companies` list (stores the list's spelling); a foreign key is the final guard | `VehicleServiceTests`, `VehicleControllerTests.unknownCompany…`; FK refusal seen by hand on MySQL (`ERROR 1452`) | PASS | Project owner |
| Multi-factor authentication for the admin account | Admin login | Medium | Not implemented: password + login throttling only | — | FAIL (accepted: R7) | Project owner |

## Severity policy

| Severity | Examples | Action |
|---|---|---|
| **Critical** | Leaked secret, exploitable RCE/auth bypass, CRITICAL CVE in a dependency or image | Blocks merge and deploy. Fix or rotate immediately. |
| **High** | HIGH CVE **with a released fix**, restricted license, CodeQL error-level alert | Blocks merge and deploy. Fix before release. |
| **Medium / Low** | MEDIUM/LOW CVEs, HIGH without a fix yet | Does not block. Dependabot PR or next planned update. |

Enforcement: CI fails the job → branch protection blocks the merge → Render "Auto-Deploy: After CI Checks Pass"
blocks the deploy (both settings: see README → Deployment).
**No finding is suppressed** (`.trivyignore`, CodeQL dismissal) without an entry under *Accepted risks* naming the
finding, the reason, the owner and a review date.

## Accepted risks

| ID | Risk | Why accepted now | Owner | Revisit |
|---|---|---|---|---|
| R1 | Token in `sessionStorage` is readable by page scripts; no server-side revocation, so a stolen token works until expiry (≤ 8 h) | Flutter renders no untrusted HTML (low XSS risk); one admin; moving to an HttpOnly refresh cookie + revocation needs a cookie/CSRF design | Project owner | Before adding more users, or 2027-03-01 |
| R3 | Login throttle counters are in memory: reset on restart, not shared across instances | The API runs as one instance | Project owner | When scaling beyond one instance |
| R4 | Frontend CSP does not yet restrict `script-src`/`connect-src` | Flutter Web needs a tested policy (CanvasKit, wasm); a wrong CSP breaks the app | Project owner | Next frontend phase |
| R5 | Encryption at rest and backups rely on the MySQL provider; restore never tested | Hosted provider handles both | Project owner | Before real data goes in |
| R6 | No SBOM for the Flutter app | No mature pub → CycloneDX tool in CI yet | Project owner | Next CI review |
| R7 | No multi-factor authentication for the admin account | One admin account; login is throttled (R3 limits apply) and the seeded password must be 12+ characters; MFA (TOTP) needs enrolment and recovery flows that belong with user management, which is not built yet | Project owner | When user management is added, or before a second admin exists |

## Findings fixed (2026-12-03, vehicle list upgrade)

| ID | Finding | Severity | Root cause and impact | Fix and evidence | Residual risk |
|---|---|---|---|---|---|
| F1 | The API accepted any text as a vehicle's company | Low | `company` was validated only for length. A typo or a request made without the app created a company that exists nowhere else; filtering and reports by company would silently miss those vehicles | Company list in the database, checked on create and update, plus a foreign key. `VehicleServiceTests`, `VehicleControllerTests.unknownCompanyIsRejected…`; FK refusal seen on MySQL 8.4.9 | Existing rows with a company outside the list are kept (the migration adds their names to the list). Company management has no screen yet |
| F2 | Two people editing one vehicle could silently overwrite each other | Medium (integrity) | `PUT` replaced the whole record with no check of what the editor had read | Optimistic locking (see matrix) | A form open for a long time shows a clear "someone else changed this vehicle" message; the user must reload |

## Verification record (2026-12-03, this change)

| What | Result |
|---|---|
| Backend `./mvnw test` | 63 run, 0 failed, **1 skipped** (`MySqlMigrationTests`, needs Docker, which is not running here) |
| Flutter `flutter analyze` / `flutter test` | no issues / 52 passed, 2 skipped (live tests, below) |
| Live tests against a real backend (in-memory H2, throwaway credentials, port 9055) | API round trip and the UI journey (register → duplicate refused → edit by id → delete) passed |
| Migrations V4–V7 on a real MySQL 8.4.9 (separate throwaway instance, legacy rows with old statuses and an unlisted company) | applied; Hibernate schema validation passed; statuses merged, company kept, foreign key and indexes present |
| MySQL-specific behaviour (same instance) | case-insensitive search, literal `%` and `_`, stale `409`, unknown company `400`, canonical spelling of a legacy lower-case company, direct SQL refused by the foreign key |
| Mutation checks | removing the `LIKE` escaping, the stale-answer guard, or `onGenerateInitialRoutes` each made its test fail |
| **NOT VERIFIED** | CI jobs and the CodeQL/Trivy/gitleaks results; the hosted production MySQL and Render/Netlify behaviour; a real browser (Flutter web) run; screen-reader and contrast audit; V4 on production data (back up first, README → Deployment) |

## Runbook: secret leaked or suspected

1. Rotate it: new value in Render → Environment (`JWT_SECRET`, `DB_PASSWORD` + change it in MySQL) → redeploy.
2. If it was in git: rotating is the fix (history is public); then remove it from the files.
3. Check the logs for the period (`AUDIT` lines, unusual `X-Request-Id` patterns, `429` bursts).

## Reporting a vulnerability
Open a private security advisory on the GitHub repository (Security → Advisories). Do not open a public issue.
