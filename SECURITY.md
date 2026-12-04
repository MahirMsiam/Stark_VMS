# Security

How Stark VMS is protected, how that is checked, and which risks are knowingly accepted.
Scope: `vms-backend` (Spring Boot API on Render), `vms_stark` (Flutter Web on Cloudflare), hosted MySQL, GitHub.

## Threat model (short)

| Asset | Who might attack | Main threats |
|---|---|---|
| Vehicle records | Internet strangers, a signed-in user with too much access | Unauthorized read/change/delete, injection |
| Driver personal data (phone, licence number, address) | Internet strangers, a signed-in viewer who should not see contact details | Reading it without permission; recovering a masked value by searching or guessing |
| Maintenance records (costs, workshops, notes) | Internet strangers, a signed-in viewer | Unauthorized change or deletion; reaching a record through another vehicle |
| Admin account | Internet strangers (the login is public) | Password guessing, stolen token |
| Secrets (DB password, `JWT_SECRET`) | Anyone with repo or log access | Leak via git, logs, frontend bundle |
| Availability | Anyone | Request floods against login (BCrypt is CPU-heavy) |

Trust boundaries: browser → API (HTTPS, bearer token), API → MySQL (TLS, `sslMode=REQUIRED`), GitHub → Render and Cloudflare (deploy).

## Security requirements matrix

Status: **PASS** verified by a test or by reading the code/configuration · **FAIL** a control is missing or weak (accepted risks are listed below) · **NOT VERIFIED** no evidence yet, and why · **NOT APPLICABLE** with the reason in the row. **Only the rows added or changed on 2026-12-03 (list query abuse, lost updates, mass assignment, unknown company, MFA, and the SQL-injection wording; later, driver personal data, search as an oracle, the assignment race, referential integrity and date-range validation; on 2026-12-04, maintenance authorization, input and history, audit logging, backups, and the frontend hosting rows: clickjacking, security headers, TLS and the deploy credential; later on 2026-12-04, the document rows: path traversal, file upload, document authorization, upload limits, downloads, audit logging and backups; then the dashboard and activity rows and the stored audit trail) were re-checked in the change that introduced them.** Every other status is carried over from the previous review and was not re-checked: in particular rows whose evidence is a CI job (CodeQL, Trivy, gitleaks, SBOM) and rows that depend on the live hosting setup (TLS/HSTS, `sslMode=REQUIRED`, frontend headers, database grants, backups, the manual audit-log check). CI on a pushed branch re-runs the CI-backed ones; the hosting-backed ones need a check on the deployed system.

| Threat / control | Applicability | Risk | Mitigation | Verification | Status | Owner |
|---|---|---|---|---|---|---|
| SQL injection | All DB access | High | Spring Data JPA derived queries, JPQL with bound parameters and Criteria specifications (`VehicleSpecifications`); no string-built SQL anywhere | CodeQL (CI); code review | PASS | Project owner |
| NoSQL injection | — | — | No NoSQL store | — | NOT APPLICABLE | Project owner |
| XSS | Flutter UI | Medium | Flutter renders text, not HTML; API returns JSON with `CSP: default-src 'none'` | `AuthSecurityTests.responsesCarrySecurityHeaders` | PASS | Project owner |
| CSRF | API | Low | Stateless bearer tokens, no cookies → CSRF not applicable; CSRF filter disabled on purpose | `SecurityConfig` comment | PASS | Project owner |
| Clickjacking | Frontend + API | Low | `frame-ancestors 'none'`, `X-Frame-Options: DENY` (`vms_stark/web/_headers`, API CSP) | Header test (API); `curl -I` of the live Cloudflare site (2026-12-04) | PASS | Project owner |
| SSRF / open redirect | — | — | API makes no outbound calls and has no redirect parameters | Code review | NOT APPLICABLE | Project owner |
| Path traversal / command injection | Document uploads and downloads | High | No file is ever written to disk from a request or read from a path: files are stored as bytes in the database and found by id. The uploaded name is only a label: the last path segment is kept, anything but letters, digits, spaces and `._()-` becomes `_`, at most 100 characters. No shell calls anywhere | `UploadedFileTests.cleansFileNames` (`../../etc/passwd.pdf` → `passwd.pdf`, `C:\x\a.pdf` → `a.pdf`, control characters and quotes replaced); code review; CodeQL (CI) | PASS | Project owner |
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
| Security headers | API + frontend | Medium | API: CSP, HSTS, nosniff, `Referrer-Policy: no-referrer`. Frontend: CSP (partial), XFO, nosniff, Referrer/Permissions-Policy | Header test (API); `curl -I` of `/` and `/main.dart.js` on the live site (2026-12-04); see R4 | PASS (API, frontend headers) · FAIL (frontend CSP, accepted: R4) | Project owner |
| HTTPS / TLS | All traffic | Medium | Render and Cloudflare terminate TLS; HSTS set by the API and by `_headers`; DB URL with `sslMode=REQUIRED` | Deployment checklist (README); `curl -I` of the live frontend (2026-12-04). Plain HTTP is answered, not redirected: browsers force HTTPS for every `.dev` address | PASS | Project owner |
| Encryption at rest | DB | Medium | Provided by the hosted MySQL provider | Provider settings | NOT VERIFIED (R5) | Project owner |
| Secret management | Backend | High | Secrets only in env vars / git-ignored `.env`; nothing secret in the frontend bundle (`API_BASE_URL` is public by design) | gitleaks (CI) | PASS | Project owner |
| Secret rotation | `JWT_SECRET`, DB password | Medium | Rotate by changing the Render env var + redeploy (rotating `JWT_SECRET` signs everyone out) | Runbook below | PASS | Project owner |
| File upload security | `POST /api/vehicles/{id}/documents` | High | Allow-list of three types: the extension, the claimed `Content-Type` and the file's first bytes (`%PDF-`, `FF D8 FF`, PNG signature) must all agree, so a renamed file is refused; empty files refused; 5 MB per file (checked in code and by the server's multipart limit: 5 MB file, 6 MB request); ADMIN only; files are never executed, never served inline and never stored on disk. No malware scanning (R10) | `UploadedFileTests` (allowed types, every mismatch, exactly 5 MiB accepted and one byte more refused), `DocumentControllerTests.invalidUploadsReturnFieldErrors`, `UploadSizeServerTests` (over real HTTP: 7 MiB → `413 FILE_TOO_LARGE` with the connection kept, 5 MiB → `201`, broken multipart → `400`); mutation check: skipping the signature check fails two tests; real browser: a text file renamed `.pdf` refused | PASS · FAIL (malware scanning, accepted: R10) | Project owner |
| PII minimization | Users, drivers | Medium | Users: only email + password hash (passwords never logged; `LoginRequest.toString` masks). Drivers: name, phone, licence number, licence expiry, optional address; **no national ID**; phone and licence number masked and address omitted for non-admins; audit lines hold ids only | `passwordIsStoredOnlyAsBcryptHash`, `viewerSeesMaskedDriverDetailsAndCannotChangeDrivers` | PASS | Project owner |
| Audit logging | Vehicle, driver, assignment, maintenance and document writes, document downloads | Low | **Stored** in `audit_events` (V12) **and** logged as an `AUDIT` line: user, action (`CREATE`, `UPDATE`, `DELETE`, `ASSIGN`, `UNASSIGN`, `DOWNLOAD`), entity, id, vehicle id (documents: never the file name or number); no record contents and no personal data; `X-Request-Id` on every log line. The row is written in the change's own transaction: a refused or rolled-back change leaves none, and a row that cannot be written rolls the change back (fail closed). No foreign keys, so deleting a vehicle keeps its events. The API has no route that edits or deletes events (append-only in the app; R11) | `AuditTrailTests` (every write and a download store exactly one event with actor, action, entity, ids; 400, duplicate 409, stale 409 and viewer 403 store none; deleting a vehicle keeps its events; the repository has no delete/update method); `ActivityControllerTests.eventsCannotBeChangedOrRemoved` (405); `MySqlMigrationTests.downloadStoresAnEventOnMySql` (Docker/CI); by hand on MySQL 8.4.9: a download stores its event, and with the download back in a read-only transaction it fails with "Connection is read-only" (H2 does not show this) | PASS | Project owner |
| Backups / restore | DB | Medium | Manual `mysqldump` of the production TiDB before each release (the free tier has no manual backups); with documents, **`--hex-blob`** so file bytes survive exactly | The 2026-12-04 dump was restored into a throwaway MySQL 8.4.9 and migrated (V8-V11). A `--hex-blob` dump of that copy with 7 files (up to 5 MiB) restored with identical SHA-256 for every file (2026-12-04). Restoring into TiDB has not been tried | NOT VERIFIED (TiDB restore, R5) | Project owner |
| Least privilege (runtime) | Container + DB | Medium | Container runs as uid 1000, JRE only; DB user `vms_app` has rights on `stark_vms` only; CI jobs `contents: read` | Dockerfile, setup SQL | PASS | Project owner |
| Health endpoint exposure | API | Low | Public `/actuator/health` shows only `UP`/`DOWN`; other actuator endpoints not exposed | `HealthCheckTests` | PASS | Project owner |
| SAST | Code | Medium | CodeQL `security-extended` (Java) | CI `codeql` | PASS | Project owner |
| Dependency scanning (SCA) | Maven + pub | Medium | Trivy fs; Dependabot weekly PRs | CI `dependencies` | PASS | Project owner |
| Secret scanning | Whole git history | Medium | gitleaks | CI `secrets` | PASS | Project owner |
| Container scanning | Backend image | Medium | Trivy image; base images pinned by digest | CI `container` | PASS | Project owner |
| IaC scanning | Dockerfile | Low | Trivy misconfig | CI `dependencies` | PASS | Project owner |
| License compliance | Dependencies | Low | Trivy license scanner (fails on restricted licenses) | CI `dependencies` | PASS | Project owner |
| SBOM | Backend | Low | CycloneDX JSON, uploaded as CI artifact | CI `backend` | PASS (backend) · FAIL (frontend, accepted: R6) | Project owner |
| Deploy credential | Cloudflare API token | High | Token limited to *Workers Scripts: Edit* on one account (owner setup); stored in the GitHub `production` environment, which only `main` may use; given to the deploy step only; third-party actions in that job pinned to a commit | Workflow read; GitHub's public API on 2026-12-04 shows `production` limited to `main` (F4). Token scope and where the secrets are stored are visible only to the owner | PASS (branch rule) · NOT VERIFIED (token scope, secret location) · FAIL (unpinned tool dependencies, accepted: R9) | Project owner |
| List query abuse (injection through `sort`/`q`, oversized pages, wildcard scans) | `GET /api/vehicles` | Medium | `sort` is an allow-list (never a field name from the client), `size` ≤ 100, `q` ≤ 30 characters, `%`/`_` escaped, every value bound as a query parameter, bad values → `400` with fixed messages (no class or SQL names) | `VehicleSearchTests` (H2); also run by hand on MySQL 8.4.9 (2026-12-03, scratch instance); mutation check: removing the escaping fails `searchTreatsWildcardCharactersLiterally` | PASS | Project owner |
| Lost updates / concurrent edits | Vehicle `PUT` | Medium | Optimistic locking: `version` column; `PUT` must send the version it read; stale or missing → `409 STALE_VERSION`; the database re-checks at write time | `VehicleServiceTests` (3), `VehicleControllerTests.staleVersion…`, `VehicleRepositoryTests.databaseRefusesASaveMadeFromAnOlderVersion` (real H2), stale `409` by hand on MySQL | PASS | Project owner |
| Mass assignment / over-posting | Vehicle writes | Medium | The request record lists every accepted field; `id` and `version` are never copied onto the entity from the body (`version` is only compared) | `VehicleRequest`, `VehicleControllerTests` | PASS | Project owner |
| Data integrity: unknown company | Vehicle writes | Low | Server checks the company against the `companies` list (stores the list's spelling); a foreign key is the final guard | `VehicleServiceTests`, `VehicleControllerTests.unknownCompany…`; FK refusal seen by hand on MySQL (`ERROR 1452`) | PASS | Project owner |
| Multi-factor authentication for the admin account | Admin login | Medium | Not implemented: password + login throttling only | — | FAIL (accepted: R7) | Project owner |
| Driver personal data shown to the wrong role | `GET /api/drivers`, `/{id}`, list | High | Admins get phone, licence number and address in full; everyone else gets the last four characters and no address. The role is read from the verified token (`CurrentUser`), never from a parameter; with no authentication it fails to "not admin" | `viewerSeesMaskedDriverDetailsAndCannotChangeDrivers` (single read and list) | PASS | Project owner |
| Masked values recovered through search or sorting | `GET /api/drivers` | Medium | A viewer's search covers names only (phone is never searchable); the sort allow-list excludes phone and licence number | Same test (a viewer's search for a full licence number finds nothing); mutation check: removing the restriction fails it | PASS | Project owner |
| Authorization on driver and assignment endpoints (RBAC, BOLA) | `/api/drivers/**`, `/api/vehicles/{id}/driver`, history | High | Writes need ADMIN (`@PreAuthorize`); reads need a token; ids in the URL are looked up server-side (404 if absent), the vehicle version is checked against the stored one | `driverEndpointsRequireAToken`, `assignmentEndpointsRequireAToken`, `viewerCanReadAssignmentHistoryButCannotAssignOrUnassign`, the driver/assignment controller tests | PASS | Project owner |
| Two requests assigning one driver at once | `AssignmentService` | Medium | `UNIQUE(vehicles.driver_id)` is the final guard (one vehicle per driver, whatever each request saw); the history row is written in the same transaction and rolled back with the loser; the vehicle version guards concurrent edits of one vehicle; a lock conflict or deadlock between racing requests (which TiDB may report instead of a duplicate key) is also a `409`, never a `500` | `AssignmentConcurrencyTests` (4 real concurrent requests on H2: exactly one wins; **mutation check:** without the key all 4 "won", 3 runs of 3); by hand on MySQL 8.4.9: 4 parallel requests → 1 `200`, 3 `409`, one open history row | PASS (H2, MySQL 8.4.9) · NOT VERIFIED (TiDB) | Project owner |
| History cannot be destroyed or contradicted | Vehicles, drivers, `vehicle_assignments` | Medium | Foreign keys; a vehicle or driver with any assignment cannot be deleted (409, set Inactive instead); an assigned one cannot be set Inactive; `AssignmentService` is the only writer of the log and of `vehicles.driver_id`, in one transaction | `recordsWithHistoryCannotBeDeletedButOthersCan`, `anAssignedVehicleOrDriverCannotBeSetInactive`, `historyMatchesCurrentAssignmentThroughout` (mutation check: not closing the old assignment fails it); foreign-key refusal seen on MySQL | PASS | Project owner |
| Dates the database cannot store | Driver licence expiry | Low | `@YearBetween` 2000-2100 on the request; otherwise year 9999 would be a server error | `expiryYearMustBeReasonable`, `invalidBodyReturnsFieldErrors` | PASS | Project owner |
| Expiry judged on the wrong day | Licence status, assignment rules | Low | One `ExpiryRules` with an injected clock in `APP_TIME_ZONE` (default Asia/Dhaka); servers run in UTC | `ExpiryRulesTests.expiryIsJudgedInDhakaNotUtc` and the licence filter test with a fixed clock | PASS | Project owner |
| Authorization on maintenance (RBAC, BOLA) | `/api/vehicles/{id}/maintenance/**` | High | Writes need ADMIN; reads need a token; a record is looked up by record id **and** vehicle id, so another vehicle's address gives 404. Viewers can read costs (decision) | `maintenanceEndpointsRequireAToken`, `viewerCanReadMaintenanceButCannotChangeIt`, `recordOfAnotherVehicleIsNotFound` (mutation checks: dropping the vehicle id or a role check fails them) | PASS | Project owner |
| Maintenance input | `MaintenanceRequest`, `MaintenanceService` | Medium | Money is `BigDecimal` / `DECIMAL(12,2)`, non-negative, 2 decimals; lengths match columns; years 2000-2100; no future service date (business time zone); next due after service date; type is an enum | `invalidRecordsReturnFieldErrors`, `datesAreCheckedAgainstTodayAndEachOther`, `totalCostCoversAllPagesAndKeepsCents`, `largestAndZeroCostsAreAccepted` | PASS | Project owner |
| Authorization on documents (RBAC, BOLA) | `/api/vehicles/{id}/documents/**` | High | Upload and delete need ADMIN; list and download need a token (decision: viewers may download, R8); a document is looked up by document id **and** vehicle id, so another vehicle's address gives 404; ids come from the URL and are checked server-side | `documentEndpointsRequireAToken`, `viewerCanListAndDownloadDocumentsButNotChangeThem`, `documentOfAnotherVehicleIsNotFound` (mutation checks: dropping the vehicle id from the lookup or the role check on upload fails them) | PASS | Project owner |
| Resource exhaustion through uploads | Document storage, server memory | Medium | 5 MB per file; 100 documents per vehicle (`409 TOO_MANY_DOCUMENTS`); 1 GB of files in total (`409 STORAGE_FULL`, far below the free database quota, because an instance over quota is restricted as a whole); 20 upload attempts per user per 10 minutes, refused files included (`429` + `Retry-After`); a list never loads file bytes; a delete never loads the file. Limits are checked before writing, so two uploads at the same moment can overshoot a cap by one file each | `DocumentLimitTests` (each cap, deleting frees space, throttle per user), `UploadThrottleTests`, `listNeverCarriesFileBytes` (mutation checks: removing the throttle call or the total cap fails them); 5 parallel 5 MiB uploads and downloads with a 384 MB heap, no `OutOfMemoryError` (local MySQL, not Render) | PASS (single instance; R3) · NOT VERIFIED (Render's 512 MB under load) | Project owner |
| Stored file served as a page, cached, or used for header injection | `GET .../documents/{id}/file` | Medium | Always `Content-Disposition: attachment` with the cleaned name encoded as `filename*=UTF-8''…` (no raw CR/LF possible), the type the bytes proved, `X-Content-Type-Options: nosniff`, `Cache-Control: no-store`, API CSP `default-src 'none'`. The app saves the bytes as `application/octet-stream`, never opens them | `downloadCarriesNosniffAndNoStore`, `downloadIsAnAttachmentWithAnEncodedName`; headers seen over real HTTP and a Bangla file name downloaded under its own name in Chromium (2026-12-04) | PASS | Project owner |
| Authorization on the dashboard and activity (RBAC, data exposure) | `GET /api/dashboard`, `GET /api/vehicles/{id}/activity` | Medium | Both need a token (any role); read only. Admin emails (the `actor`) go to admins only, decided per request on the server (`CurrentUser.isAdmin`); licence items carry name and date only, never licence number or phone; an unknown vehicle gives 404 | `AuthSecurityTests.dashboardAndActivityRequireAToken`; `ActivityControllerTests.viewerSeesNoActor`; `DashboardControllerTests.viewerGetsNoActorAndNoDriverDetails`; real browser as a viewer: no email on the dashboard (2026-12-04) | PASS | Project owner |
| Lost update and lost history in maintenance | `MaintenanceService`, `VehicleService.delete` | Medium | Version check on edit (409); a vehicle with records cannot be deleted (409, foreign key behind it). Admins **can** delete a record (to undo a wrong entry): only the log line remains | `staleOrUnversionedEditIsRefused`, `aVehicleWithMaintenanceCannotBeDeleted` (mutation checks); foreign-key refusal seen on MySQL 8.4.9 | PASS (H2, MySQL 8.4.9) · NOT VERIFIED (TiDB) | Project owner |

## Severity policy

| Severity | Examples | Action |
|---|---|---|
| **Critical** | Leaked secret, exploitable RCE/auth bypass, CRITICAL CVE in a dependency or image | Blocks merge and deploy. Fix or rotate immediately. |
| **High** | HIGH CVE **with a released fix**, restricted license, CodeQL error-level alert | Blocks merge and deploy. Fix before release. |
| **Medium / Low** | MEDIUM/LOW CVEs, HIGH without a fix yet | Does not block. Dependabot PR or next planned update. |

Enforcement: CI fails the job → branch protection blocks the merge → Render "Auto-Deploy: After CI Checks Pass"
blocks the deploy (both settings: see README → Deployment). Branch protection: the `checks` ruleset on `main`, verified active on 2026-12-04 (F5).
**No finding is suppressed** (`.trivyignore`, CodeQL dismissal) without an entry under *Accepted risks* naming the
finding, the reason, the owner and a review date.

## Accepted risks

| ID | Risk | Why accepted now | Owner | Revisit |
|---|---|---|---|---|
| R1 | Token in `sessionStorage` is readable by page scripts; no server-side revocation, so a stolen token works until expiry (≤ 8 h) | Flutter renders no untrusted HTML (low XSS risk); one admin; moving to an HttpOnly refresh cookie + revocation needs a cookie/CSRF design | Project owner | Before adding more users, or 2027-03-01 |
| R3 | Login and upload throttle counters are in memory: reset on restart, not shared across instances. The upload throttle counts what reaches the document service; a form refused by field validation (no file stored or read into memory) is not counted | The API runs as one instance; refused forms are bounded by the 6 MB request limit | Project owner | When scaling beyond one instance |
| R4 | Frontend CSP does not yet restrict `script-src`/`connect-src` | Flutter Web needs a tested policy (CanvasKit, wasm); a wrong CSP breaks the app | Project owner | Next frontend phase |
| R5 | Encryption at rest and backups rely on the database provider (TiDB); document files get no encryption of their own; a restore into TiDB was never tested | Hosted provider handles both; restore into MySQL is tested | Project owner | Before real data goes in |
| R6 | No SBOM for the Flutter app | No mature pub → CycloneDX tool in CI yet | Project owner | Next CI review |
| R7 | No multi-factor authentication for the admin account | One admin account; login is throttled (R3 limits apply) and the seeded password must be 12+ characters; MFA (TOTP) needs enrolment and recovery flows that belong with user management, which is not built yet | Project owner | When user management is added, or before a second admin exists |
| R8 | Driver personal data and the assignment history (names, phones, licence numbers, addresses, and the admin emails that made each change) are kept indefinitely: there is no retention period and no erasure or anonymisation feature. Document scans can also hold personal data (owners' names and addresses) and every signed-in user, viewers included, may download them | A small internal fleet tool; deleting would break the history the assignment log exists to keep, and what must be kept for audit versus erased is a business decision | Project owner | Before real driver data is entered at scale, or 2027-06-01 |
| R10 | Uploaded files are not scanned for malware; a PDF can carry active content | Only admins upload; files are only ever downloaded (never rendered by the app or the API); a scanner needs a service the free hosting does not have | Project owner | Before uploads are opened to more than admins, or 2027-06-01 |
| R11 | The stored audit trail can be changed by anyone who holds the application's own database credentials (the app's DB user can update and delete `audit_events`); events are kept with no retention limit and hold admin emails (see R8) | The API exposes no way to change events and the app never does; a separate insert-only database user is not available in a practical way on TiDB Starter; growth is under 10 MB a year at the NFR workload | Project owner | If the audit trail must stand as evidence against an insider, or 2027-06-01 |
| R9 | The deploy step runs `npx wrangler@<version>`: Wrangler is pinned, its dependencies are resolved at run time with the deploy token in the environment | A lock file would add a Node project to a Flutter app; the token can only edit Workers | Project owner | If the token's scope grows, or 2027-06-01 |

## Findings fixed (2026-12-03)

| ID | Finding | Severity | Root cause and impact | Fix and evidence | Residual risk |
|---|---|---|---|---|---|
| F1 | The API accepted any text as a vehicle's company | Low | `company` was validated only for length. A typo or a request made without the app created a company that exists nowhere else; filtering and reports by company would silently miss those vehicles | Company list in the database, checked on create and update, plus a foreign key. `VehicleServiceTests`, `VehicleControllerTests.unknownCompanyIsRejected…`; FK refusal seen on MySQL 8.4.9 | Existing rows with a company outside the list are kept (the migration adds their names to the list). Company management has no screen yet |
| F2 | Two people editing one vehicle could silently overwrite each other | Medium (integrity) | `PUT` replaced the whole record with no check of what the editor had read | Optimistic locking (see matrix) | A form open for a long time shows a clear "someone else changed this vehicle" message; the user must reload |
| F3 | Masked driver details could have been recovered through search | Medium | Found while writing the viewer test, **before release**: the first design let every signed-in user's search match licence numbers ("contains"), so a viewer could find a hidden number by guessing it character by character | A non-admin's search covers names only (`DriverSpecifications`); sorting by phone or licence number is not offered. The test fails if this is reverted (mutation-checked) | None known |

## Findings fixed (2026-12-04, repository settings)

| ID | Finding | Severity | Root cause and impact | Fix and evidence | Residual risk |
|---|---|---|---|---|---|
| F4 | The `production` environment had no deployment branch rule | Medium | The first deploy run created the environment with no rules, so a workflow on any branch could name it and read the Cloudflare token (needs write access to the repository) | Deployment branches limited to `main`; confirmed by GitHub's public API at 21:16 and 21:19 UTC on 2026-12-03 | That both secrets are environment secrets (not repository secrets) rests on the owner's report; repository admins can bypass environment rules |
| F5 | `main` was not protected | Medium | The `checks` ruleset existed but was disabled, so changes could land without passing CI | Ruleset set to Active: no deletion, no force push, the six CI checks required on an up-to-date branch; confirmed by GitHub's public API at 21:19 UTC on 2026-12-03 | No pull request is required, so a commit that already passed the checks on another branch can be pushed straight to `main` |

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

## Verification record (2026-12-03, drivers and assignments)

| What | Result |
|---|---|
| Backend `./mvnw verify` | 96 run, 0 failed, **1 skipped** (`MySqlMigrationTests`, needs Docker, which is not running here) |
| Flutter `flutter analyze` / `flutter test` / `flutter build web --release` | no issues / 90 passed, 2 skipped (live tests) / builds |
| Live tests against a real backend (in-memory H2, throwaway credentials) | API round trip and every UI journey passed, including the new one: register two drivers, register a vehicle, assign, change, unassign, and the delete refused with the server's reason |
| Migrations V4-V9 on a real MySQL 8.4.9 (throwaway instance, restored copy of the production dump) | applied; Hibernate schema validation passed (including the `DATETIME(6)` history columns) |
| MySQL behaviour (same instance) | 4 parallel assignment requests for one driver → exactly one `200` and three `409 DRIVER_ALREADY_ASSIGNED`, one vehicle with the driver and one open history row in the database; times stored as UTC and returned with `Z`; the three refusals; a foreign key stopped a direct `DELETE` of a driver with history |
| Mutation checks | removing the unique key (all 4 racers won, 3 runs of 3), not closing the old assignment on a change, removing the viewer's search restriction, narrowing the lock-conflict catch back to optimistic-lock failures only, and restoring the old "every 409 is a duplicate number" mapping in the app: each made its test fail |
| **NOT VERIFIED** | CI (including the Docker MySQL test); **TiDB v8.5.3** (migrations V8-V9, the foreign keys and the unique key with several NULLs: a TiDB branch test is still to be run by the owner); the hosted production database and Render/Netlify; a real browser run; screen-reader and contrast audit |

## Verification record (2026-12-04, maintenance)

| What | Result |
|---|---|
| Backend `./mvnw clean verify` | 110 run, 0 failed, **1 skipped** (`MySqlMigrationTests`, needs Docker) |
| `flutter analyze` | no issues |
| `flutter test` | **NOT VERIFIED locally**: Windows Application Control on this PC blocks `flutter_tester.exe` (it also blocked the unchanged `main`). The new widget and API tests have never run; CI is their first run |
| Maintenance API mapping and money formatting | 16 checks passed in a throwaway script run by the plain Dart VM (not a substitute for the test suite) |
| `flutter build web --release` | builds with `--no-tree-shake-icons` (the icon tool is blocked by the same policy; Netlify builds on Linux) |
| Real browser (Chromium via Playwright) against a local backend on in-memory H2 | add record with the status box ticked, total and badge, vehicle became Maintenance, delete of the vehicle refused with the reason, edit, delete record with confirmation, delete vehicle; overdue badge; phone-width layout |
| Migrations V8-V10 on MySQL 8.4.9 (throwaway instance, restored 2026-12-04 production dump) | applied; the app started with schema validation; totals, reminders, stale edit 409, delete refusals, foreign key |
| Mutation checks | removing the vehicle id from the record lookup, the delete rule, the role check on add, the version check, the per-type rule of the reminder, or the future-date check each failed its test |
| **NOT VERIFIED** | CI; **TiDB v8.5.3** (V10, its foreign key, the reminder subquery); hosted production; a viewer's screens in a browser; screen-reader and contrast audit; timing with large histories |

## Verification record (2026-12-04, frontend on Cloudflare)

| What | Result |
|---|---|
| CI on `main` at `75a3cb0` (PR #12), including the deploy | all seven jobs succeeded, after a first run that stopped because `API_BASE_URL` was not set |
| Live site `https://stark-vms.starkgroup-vms.workers.dev` | six security headers with the intended values; `max-age=0, must-revalidate`; `/_headers` 404; build contains the maintenance code and the Render API address; CORS preflight 200; login page renders without console errors |
| Sign-in and maintenance on the live site | works (owner's report) |
| `flutter test` and CI for maintenance | passed on PR #11 (corrects the maintenance record above, written before they ran) |
| **NOT VERIFIED** | the token's scope; Render's Auto-Deploy setting; a rollback; TiDB beyond what the owner used |

## Verification record (2026-12-04, documents)

| What | Result |
|---|---|
| Backend `./mvnw verify` | 135 run, 0 failed, **2 skipped** (`MySqlMigrationTests`, including the new 5 MiB round trip on real MySQL: needs Docker) |
| `flutter analyze` / `flutter build web --release` | no issues / builds (with `--no-tree-shake-icons`, see the maintenance record) |
| `flutter test` | **NOT VERIFIED locally** (Application Control blocks `flutter_tester.exe`). The new widget, client and repository tests have never run; CI is their first run. Plain-Dart stand-in checks of the client and repository (16 checks, run by `dart.exe`): the timeout check failed on the old client and passes now; two mutants were caught |
| Migrations V8-V11 on MySQL 8.4.9 (throwaway instance, restored 2026-12-04 production dump) | applied; schema validation passed (MEDIUMBLOB maps on both H2 and MySQL) |
| Over real HTTP on that copy | exactly 5 MiB: `201`, downloaded with the same SHA-256; one byte more: `413 FILE_TOO_LARGE`; a Bangla file name kept and returned as `filename*=UTF-8''…`; 5 parallel 5 MiB uploads then downloads with `-Xmx384m`: all succeeded, bytes identical, no `OutOfMemoryError`; deleting the vehicle: `409 VEHICLE_HAS_HISTORY` |
| Backup | `mysqldump --hex-blob` of that copy restored with identical files (7 of 7, SHA-256) |
| Real browser (Chromium via Playwright, local H2 backend, release build) | cancel the picker (nothing chosen); 5 MiB + 1 byte refused in the dialog with no request sent; text renamed `.pdf` refused by the server with the dialog, file and typed number kept; 5 MiB file with a Bangla name uploaded, listed with expiry and Valid badge, downloaded with identical bytes and name; delete asks first, cancel keeps it; 800 px layout |
| Mutation checks | lookup without the vehicle id, upload without the role check, no signature check, no throttle call, no total cap, no vehicle delete rule: each failed its test |
| **NOT VERIFIED** | CI (including the Docker MySQL test and the Flutter tests); **TiDB v8.5.3** (V11, `MEDIUMBLOB` with a 5 MiB row, storage use); Render's memory with real uploads; a viewer's screens in a browser; screen-reader and contrast audit |

## Verification record (2026-12-04, dashboard and activity)

| What | Result |
|---|---|
| Backend `./mvnw verify` | 157 run, 0 failed, **3 skipped** (`MySqlMigrationTests`, including the new download-audit test: needs Docker) |
| `flutter analyze` / `flutter build web` | no issues / builds (`--no-tree-shake-icons`) |
| `flutter test` | **NOT VERIFIED locally** (Application Control still blocks `flutter_tester.exe`). The new widget tests have never run; CI is their first run. The dashboard repository's contract test passed 3/3 in a plain-Dart stand-in run by `dart.exe` (control: the maintenance repository test, 5/5) |
| Migrations V8-V12 on MySQL 8.4.9 (throwaway schema, restored latest local backup of production, schema V7) | applied, data kept, indexes present |
| Dashboard on MySQL 8.4.9 with 5,002 vehicles, 1,000 drivers, 30,002 documents, 50,000 maintenance records, ~50,000 events | correct counts; `GET /api/dashboard` p95 **216 ms**, activity page p95 10 ms (20 warm calls each, same machine) |
| Real browser (system Chrome driven by Playwright, release build, that MySQL backend) | sign-in opens the dashboard; counts, "Showing 20 of", chart amounts as text; an expired document opens its vehicle; an upload appears in the vehicle's Activity at once; a viewer sees "Someone", no admin email; 800 px layout; no console errors. Found and fixed: each dashboard card was exposed to screen readers as one header holding all its text |
| Mutation checks | download back in a read-only transaction (fails on MySQL; **H2 passes it**, so the guard is the MySQL test); the replaced-document rule removed from the dashboard query (`renewedDocumentIsNotExpired` failed) |
| **NOT VERIFIED** | CI (the Flutter tests and the Docker MySQL test); **TiDB v8.5.3** (V12, the dashboard queries, timing); Render; a screen-reader run; five older section titles (Driver, Assignment history ×2, Maintenance, Documents) use the same header pattern that was fixed on the dashboard: not changed here |

## Runbook: secret leaked or suspected

1. Rotate it: new value in Render → Environment (`JWT_SECRET`, `DB_PASSWORD` + change it in MySQL) → redeploy.
2. If it was in git: rotating is the fix (history is public); then remove it from the files.
3. Check the logs for the period (`AUDIT` lines, unusual `X-Request-Id` patterns, `429` bursts).
4. Cloudflare token: delete it in Cloudflare, create a new one, update the secret in the GitHub `production` environment, and check the Worker's version history for uploads you did not make.

## Reporting a vulnerability
Open a private security advisory on the GitHub repository (Security → Advisories). Do not open a public issue.
