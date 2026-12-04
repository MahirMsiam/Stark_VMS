# Non-functional requirements

Targets for the seven quality attributes, the workload they assume, how each is checked, and which
infrastructure pieces are needed. Targets match what the current hosting can actually deliver; none is promised
beyond that.

## Workload assumptions

| Item | Assumption | Source |
|---|---|---|
| Users | 1–10 internal staff, at most ~5 signed in at once | Single admin today; internal fleet tool |
| Requests | Peak ~5 requests/s (page loads + saves) | 5 users × a few clicks per second at most |
| Data | ≤ 5,000 vehicles (~1 MB) and ≤ 1,000 drivers; the assignment history adds about two rows per driver change (a few thousand a year); maintenance perhaps 10 records per vehicle per year (≤ 50,000 a year); documents about 6 per vehicle, most under 2 MB, capped at 1 GB of files in total; audit events about one per change or download (≤ 50,000 a year, ~150 bytes each, kept indefinitely: < 10 MB a year). All grow slowly | Company fleet size (assumed) |
| Hosting | Render free web service (512 MB, 1 instance, sleeps when idle) · Cloudflare static assets · TiDB Cloud Starter (MySQL-compatible) | README → Deployment |

If any of these is exceeded by 10×, revisit the targets and the "N/A" decisions below.

## Targets (SLOs) and how they are checked

| Attribute | Target (SLO) | Measured by (SLI) | Acceptance check |
|---|---|---|---|
| **Performance** | `GET /api/vehicles` with 5,000 vehicles: p95 < 500 ms on a warm instance; save/delete p95 < 300 ms | Response time from the browser network tab or `curl -w '%{time_total}'` | Manual check after deploy with seeded data; frontend shows data within 2 s of opening the list. **Measured 2026-12-03** on a local MySQL 8.4.9 with 5,007 vehicles, warm API: list page, search and sort p95 14–17 ms, summary p95 7 ms (20 requests each, `curl`, same machine). **NOT VERIFIED on Render / the hosted database** (different CPU, network and cold starts). **Drivers change (2026-12-03): the driver endpoints and the vehicle list's driver join (one extra query per page) were not re-timed at 5,000 rows: NOT VERIFIED**. **Documents (2026-12-04):** upload and download time on Render is NOT VERIFIED (it depends on the user's connection; up to 5 MB each way). **Dashboard (2026-12-04):** `GET /api/dashboard` p95 < 500 ms warm at the workload; **measured** p95 216 ms (p50 208 ms) on local MySQL 8.4.9 with 5,002 vehicles, 1,000 drivers, 30,002 documents, 50,000 maintenance records and ~50,000 events; a vehicle's activity page p95 10 ms. NOT VERIFIED on Render / TiDB |
| **Scalability** | Handle the workload above on one instance; the API stays stateless (except R3 throttle counters) so it can run as N instances later | Instance memory < 75 % of 512 MB under load | No server sessions (`STATELESS`), JWT auth; `LoginThrottle` and `UploadThrottle` documented as the only per-process state. A file is held in memory whole while it is uploaded or downloaded (≤ 5 MB each); 5 parallel 5 MB transfers ran with a 384 MB heap locally without running out (2026-12-04). **NOT VERIFIED on Render** |
| **Availability** | Best effort on the free plan: no availability guarantee. Health check reports `DOWN`/503 when the DB is unreachable | `/actuator/health` (keep-alive job every 10 min) | Keep-alive workflow runs green; a failed run emails the owner |
| **Reliability** | No data loss or duplicate vehicles under concurrent saves; no lost updates when two people edit one vehicle; DB errors never surface as wrong data | Unique key violations → 409, stale-version edits → 409 `STALE_VERSION`, never 500 | `MySqlMigrationTests` (4 parallel creates → exactly 1 row); `VehicleServiceTests`; `VehicleRepositoryTests.databaseRefusesASaveMadeFromAnOlderVersion` (real DB refuses the stale save); stale/duplicate 409s in `VehicleControllerTests`; `AssignmentConcurrencyTests` (4 concurrent requests for one driver, one winner), and by hand on MySQL 8.4.9 with 4 truly parallel requests (1 × `200`, 3 × `409`) |
| **Security** | Zero open Critical/High findings on `main`; every control in SECURITY.md verified or a documented accepted risk | CI security jobs | CI green on every merge (see SECURITY.md severity policy) |
| **Accessibility & Usability** | Every control reachable by keyboard and named for screen readers; no information by color alone; list and forms usable at phone (390 px) and tablet (800 px) width | Semantic labels/tooltips on actions (`Edit <number>`, `Next page`), status shown as text + color, widget tests at 390 and 800 px | `widget_test.dart` (phone- and tablet-width tests, labelled controls; the phone tests have not run yet). **NOT VERIFIED:** no screen-reader or automated contrast audit has been run |
| **Maintainability** | Every change passes `./mvnw verify` + `flutter analyze` + `flutter test`; layers stay separate (controller → service → repository; screens → repository interface) | CI | CI green; no screen imports HTTP code; no controller holds business rules |

Cold start: the first request after the free instance sleeps can take **over 100 s** (seen twice on 2026-12-04, measured
at **147 s** for the health check at 21:24 UTC on 2026-12-03; ~60 s was assumed before). This is a hosting limit, not an application SLO. The keep-alive job does not reliably prevent it:
GitHub's run list showed only a few scheduled runs over several days, far fewer than one every 10 minutes.

## Infrastructure decisions

**Required** = in place now · **Optional** = add when the trigger happens · **N/A** = not needed for this system.

| Capability | Decision | Why / trigger |
|---|---|---|
| HTTPS/TLS | Required ✅ | Render + Cloudflare terminate TLS; HSTS set |
| Health / readiness probes | Required ✅ | `/actuator/health`, `/liveness`, `/readiness` |
| Centralized error handling | Required ✅ | `GlobalExceptionHandler` (ProblemDetail) |
| Request IDs + structured logs | Required ✅ | `X-Request-Id`, ECS JSON logs in the container |
| Rate limiting | Required ✅ (login and uploads) | Login: the only public, guessable endpoint. Uploads: the only requests that store megabytes (20 per user per 10 minutes). Optional for the rest: add if abuse is seen |
| Timeouts | Required ✅ | Frontend: **180 s** for an ordinary call and **240 s** for uploads and downloads, covering both the wait for the answer and reading it (fixed 2026-12-04; before, the wait was not covered at all). Long on purpose: a cold start took 147 s, and a shorter limit would turn a slow first sign-in into an error. Server: upload limits stop large bodies early; DB pool (HikariCP) default timeouts |
| DB migrations + rollback | Required ✅ | Flyway, forward-only; rollback = a new migration that reverses the change |
| Connection pooling | Required ✅ | HikariCP (Spring Boot default) |
| Indexing | Required ✅ | Unique index on `vehicle_number` and `users.email`; indexes on `status`, `type` and (via its foreign key) `company` for the list filters and the per-status counts. Search is a "contains" match that no ordinary index serves: it scans, measured at ~15 ms for 5,000 rows. Drivers: unique `licence_number`, indexes on `status` and `licence_expiry`; `vehicles.driver_id` is unique (one vehicle per driver); history: `(vehicle_id, assigned_at)` and `(driver_id, assigned_at)`; audit events: `(vehicle_id, occurred_at)` for a vehicle's activity and `(occurred_at)` for the newest across the fleet |
| Docker | Required ✅ | Render runs the image; digest-pinned, non-root |
| Automated deploy + CI gate | Required ✅ | From `main`: Render auto-deploys the API (set it to *After CI Checks Pass*, README); a CI job publishes the frontend to Cloudflare after every other job passes |
| Uptime monitoring | Required ✅ (basic) | Keep-alive workflow emails on failure. Optional: an external monitor with alerts |
| Backups | Required ⚠️ | Manual `mysqldump --hex-blob` before each release (restore into MySQL tested, with files); restore into TiDB outstanding (SECURITY.md R5) |
| File storage | Required ✅ (in the database) | Document files are `MEDIUMBLOB` rows in their own table, so one backup holds everything and no second service or secret is needed. Limits: 5 MB per file (TiDB's 6 MiB row limit), 1 GB in total (the free database quota). Revisit object storage (e.g. S3-compatible) if files must exceed 5 MB or the total must exceed ~1 GB |
| Staging environment | Optional | Add when more than one person deploys or real data is in production |
| Paging / search on the list | Required ✅ | Done server-side (page ≤ 100 rows, allow-listed sort, escaped search). Revisit full-text search if the fleet passes ~50,000 vehicles |
| Concurrency control on edits | Required ✅ | Optimistic locking: a `version` column on vehicles and drivers; a save from an older version gets 409. Assigning a driver also checks the vehicle's version, and `UNIQUE(vehicles.driver_id)` is the final guard when two requests claim one driver. Chosen over row locks because edits are rare and a form can stay open for minutes |
| Business time zone | Required ✅ | "Today" for licence and document expiry comes from one injected `Clock` in `APP_TIME_ZONE` (default `Asia/Dhaka`). Servers run in UTC, so using the server's own date would flip expiry six hours off. Timestamps in the history are stored in UTC and shown in the viewer's own zone |
| Money | Required ✅ | `DECIMAL(12,2)` / `BigDecimal`, summed by the database. The Flutter app only displays and sends amounts, never adds them |
| Maintenance totals and reminders | Required ✅ | Computed per vehicle on each read (`SUM` and one `NOT EXISTS` query over the `(vehicle_id, service_date)` index); no cached counters to drift. Not timed with large histories: NOT VERIFIED |
| Test database parity | Required ✅ (with a known gap) | Tests run on H2 in `MODE=MySQL` (the migrations use MySQL/TiDB types such as `DATETIME(6)`), on real MySQL in CI (Docker) and, for risky migrations, by hand on a throwaway MySQL 8.4 with a restored copy of the production dump. **Production is TiDB**: it is verified only by running the backend against a TiDB branch. Until that is done for a release, TiDB behaviour is **NOT VERIFIED** |
| Caching | N/A | Data changes on every save and is small; caching would add invalidation bugs for no gain |
| Load balancer / horizontal scaling | N/A | One instance meets the workload; the app is stateless enough to add it later (move R3 counters first) |
| API gateway / reverse proxy | N/A | Render's edge already proxies and terminates TLS; one API, one client |
| CDN / edge caching | N/A (provided) | Cloudflare serves the frontend from its edge; no long caching, because `main.dart.js` keeps its name between releases |
| Message queue / workers / webhooks / DLQ | N/A | No async work, no third-party callbacks |
| Retries with backoff / circuit breaker | N/A | No outbound service calls. The frontend does not auto-retry saves (a retried POST could duplicate; the user retries) |
| Idempotency keys | N/A | Duplicate creates are rejected by the unique vehicle number (409) |
| Distributed tracing | N/A | Single service; request IDs are enough |
| Distributed cache | N/A | Nothing to share between instances (one instance) |
| Microservices | N/A | One small domain |
| Infrastructure as code | Optional | Hosting is set up in two dashboards; add a `render.yaml` if environments multiply |
| API versioning | Optional | **Decision 2026-12-03:** the vehicle-list upgrade is a breaking change (array → page, new status values) shipped **without** `/api/v2`: there is exactly one client, built and deployed together with the API, and the status rename would break an old client even behind `/v2`. Cost: a few minutes of mismatch between the frontend and Render deploys (see README → Deployment). Add `/api/v2` when a second client or a staggered release appears |

## Design patterns in use (and why)

| Pattern | Where | Problem it solves |
|---|---|---|
| Dependency injection / composition root | Spring constructor injection; Flutter `main.dart` | Classes depend on abstractions; tests swap in fakes |
| Factory method | `Vehicle.create`, `AppUser.create`, `VehicleResponse.from` | Entities are never half-built; mapping lives in one place |
| Builder | `JwtClaimsSet.builder()` (framework) | Many optional token claims |
| Repository | Spring Data repositories; Flutter `VehicleRepository` | Screens and services don't know storage details |
| Strategy (framework) | `PasswordEncoder` (delegating), `AuthenticationEntryPoint` | Swap hashing algorithm / error format without touching callers |
| Specification | `VehicleSpecifications` | The list's search and filters are optional and combine freely; one builder instead of a query method per combination, values always bound as parameters |
| Single writer + invariant | `AssignmentService` | The assignment history and `vehicles.driver_id` must never disagree: one service writes both in one transaction, a database unique key backs it up under concurrency, and a test asserts the invariant after every step |
| Chain of responsibility (framework) | Servlet filters (`RequestIdFilter`, security chain) | Cross-cutting concerns outside the controllers |

Not used on purpose: Singleton as a global (Spring manages bean lifecycles), Abstract Factory/Prototype (no families
of objects or costly clones to justify them).
