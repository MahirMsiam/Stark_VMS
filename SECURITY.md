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

Status: ✅ done · ⚠️ partial / accepted risk (see below) · ➖ not applicable.

| Threat / control | Applicability | Mitigation | Verification | Status |
|---|---|---|---|---|
| SQL injection | All DB access | Spring Data JPA derived queries only (parameterized); no string-built SQL | CodeQL (CI); code review | ✅ |
| NoSQL injection | — | No NoSQL store | — | ➖ |
| XSS | Flutter UI | Flutter renders text, not HTML; API returns JSON with `CSP: default-src 'none'` | `AuthSecurityTests.responsesCarrySecurityHeaders` | ✅ |
| CSRF | API | Stateless bearer tokens, no cookies → CSRF not applicable; CSRF filter disabled on purpose | `SecurityConfig` comment | ✅ |
| Clickjacking | Frontend + API | `frame-ancestors 'none'`, `X-Frame-Options: DENY` (Netlify `netlify.toml`, API CSP) | Header test (API); check headers after Netlify deploy | ✅ |
| SSRF / open redirect | — | API makes no outbound calls and has no redirect parameters | Code review | ➖ |
| Path traversal / command injection | — | No file paths or shell calls from user input | Code review, CodeQL | ➖ |
| IDOR / BOLA | Vehicles | Vehicles are company-wide (no per-user ownership); access is by role | `viewerCanReadButNotChangeVehicles` | ✅ |
| Authentication | API | JWT HS256, issuer + expiry checked, key ≥ 32 bytes enforced at startup | `forgedOrExpiredTokensAreRejected` | ✅ |
| Authorization (RBAC) | Vehicle writes | `ADMIN` writes, `VIEWER` reads (`@PreAuthorize`); roles in token claim | `viewerCanReadButNotChangeVehicles` | ✅ |
| Row-level security | — | Not needed: no per-user data | — | ➖ |
| Brute force / login throttling | Login | 5 failures per email+address, 20 per address, per 15 min → `429` + `Retry-After`; keyed on address so the admin cannot be locked out by strangers | `repeatedFailedLoginsAreThrottled` | ✅ (single instance, see R3) |
| Account enumeration | Login | Same `401` message for unknown email and wrong password | `wrongPasswordAndUnknownEmailGetTheSame401` | ✅ |
| Password storage | Users | BCrypt via delegating encoder (`{bcrypt}` prefix allows upgrades); 12+ chars for the seeded admin | `passwordIsStoredOnlyAsBcryptHash` | ✅ |
| Password reset | — | No self-service reset (admin sets passwords) | — | ➖ |
| Session / token storage | Frontend | Token in `sessionStorage` (per tab, cleared on close) | — | ⚠️ R1 |
| Token revocation | API | None: tokens are valid until expiry (`JWT_TTL`, default 8 h) | — | ⚠️ R1 |
| Cookie flags | — | No cookies used | — | ➖ |
| Server-side validation | All inputs | Bean Validation on DTOs, enums parsed strictly, DB constraints as final guard | `VehicleRequestValidationTests`, `MySqlMigrationTests` | ✅ |
| Safe error handling | API | One ProblemDetail shape; no stack traces/SQL in responses; `requestId` links to the log | `GlobalExceptionHandlerTests` | ✅ |
| CORS | API | Explicit origins (`CORS_ALLOWED_ORIGINS`), methods and headers | `CorsConfigTests`, preflight test | ✅ |
| Security headers | API + frontend | API: CSP, HSTS, nosniff, `Referrer-Policy: no-referrer`. Frontend: CSP (partial), XFO, nosniff, Referrer/Permissions-Policy | Header test; see R4 | ⚠️ R4 |
| HTTPS / TLS | All traffic | Render and Netlify terminate TLS; HSTS; DB URL with `sslMode=REQUIRED` | Deployment checklist (README) | ✅ |
| Encryption at rest | DB | Provided by the hosted MySQL provider | Provider settings | ⚠️ R5 |
| Secret management | Backend | Secrets only in env vars / git-ignored `.env`; nothing secret in the frontend bundle (`API_BASE_URL` is public by design) | gitleaks (CI) | ✅ |
| Secret rotation | `JWT_SECRET`, DB password | Rotate by changing the Render env var + redeploy (rotating `JWT_SECRET` signs everyone out) | Runbook below | ✅ |
| File upload security | — | No uploads | — | ➖ |
| PII minimization | Users | Only email + password hash stored; passwords never logged (`LoginRequest.toString` masks) | `passwordIsStoredOnlyAsBcryptHash` | ✅ |
| Audit logging | Vehicle writes | `AUDIT` log line: user, action, id (no record contents); `X-Request-Id` on every line | Manual log check | ✅ |
| Backups / restore | DB | Hosted MySQL provider backups | Restore test not yet done | ⚠️ R5 |
| Least privilege (runtime) | Container + DB | Container runs as uid 1000, JRE only; DB user `vms_app` has rights on `stark_vms` only; CI jobs `contents: read` | Dockerfile, setup SQL | ✅ |
| Health endpoint exposure | API | Public `/actuator/health` shows only `UP`/`DOWN`; other actuator endpoints not exposed | `HealthCheckTests` | ✅ |
| SAST | Code | CodeQL `security-extended` (Java) | CI `codeql` | ✅ |
| Dependency scanning (SCA) | Maven + pub | Trivy fs; Dependabot weekly PRs | CI `dependencies` | ✅ |
| Secret scanning | Whole git history | gitleaks | CI `secrets` | ✅ |
| Container scanning | Backend image | Trivy image; base images pinned by digest | CI `container` | ✅ |
| IaC scanning | Dockerfile | Trivy misconfig | CI `dependencies` | ✅ |
| License compliance | Dependencies | Trivy license scanner (fails on restricted licenses) | CI `dependencies` | ✅ |
| SBOM | Backend | CycloneDX JSON, uploaded as CI artifact | CI `backend` | ✅ (frontend: R6) |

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

## Runbook: secret leaked or suspected

1. Rotate it: new value in Render → Environment (`JWT_SECRET`, `DB_PASSWORD` + change it in MySQL) → redeploy.
2. If it was in git: rotating is the fix (history is public); then remove it from the files.
3. Check the logs for the period (`AUDIT` lines, unusual `X-Request-Id` patterns, `429` bursts).

## Reporting a vulnerability
Open a private security advisory on the GitHub repository (Security → Advisories). Do not open a public issue.
