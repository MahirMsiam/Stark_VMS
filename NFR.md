# Non-functional requirements

Targets for the seven quality attributes, the workload they assume, how each is checked, and which
infrastructure pieces are needed. Targets match what the current hosting can actually deliver; none is promised
beyond that.

## Workload assumptions

| Item | Assumption | Source |
|---|---|---|
| Users | 1–10 internal staff, at most ~5 signed in at once | Single admin today; internal fleet tool |
| Requests | Peak ~5 requests/s (page loads + saves) | 5 users × a few clicks per second at most |
| Data | ≤ 5,000 vehicles (~1 MB), grows slowly | Company fleet size |
| Hosting | Render free web service (512 MB, 1 instance, sleeps when idle) · Netlify static · hosted MySQL 8 | README → Deployment |

If any of these is exceeded by 10×, revisit the targets and the "N/A" decisions below.

## Targets (SLOs) and how they are checked

| Attribute | Target (SLO) | Measured by (SLI) | Acceptance check |
|---|---|---|---|
| **Performance** | `GET /api/vehicles` with 5,000 vehicles: p95 < 500 ms on a warm instance; save/delete p95 < 300 ms | Response time from the browser network tab or `curl -w '%{time_total}'` | Manual check after deploy with seeded data; frontend shows data within 2 s of opening the list. **Measured 2026-12-03** on a local MySQL 8.4.9 with 5,007 vehicles, warm API: list page, search and sort p95 14–17 ms, summary p95 7 ms (20 requests each, `curl`, same machine). **NOT VERIFIED on Render / the hosted database** (different CPU, network and cold starts) |
| **Scalability** | Handle the workload above on one instance; the API stays stateless (except R3 throttle counters) so it can run as N instances later | Instance memory < 75 % of 512 MB under load | No server sessions (`STATELESS`), JWT auth; `LoginThrottle` documented as the only per-process state |
| **Availability** | Best effort on the free plan: no availability guarantee. Health check reports `DOWN`/503 when the DB is unreachable | `/actuator/health` (keep-alive job every 10 min) | Keep-alive workflow runs green; a failed run emails the owner |
| **Reliability** | No data loss or duplicate vehicles under concurrent saves; no lost updates when two people edit one vehicle; DB errors never surface as wrong data | Unique key violations → 409, stale-version edits → 409 `STALE_VERSION`, never 500 | `MySqlMigrationTests` (4 parallel creates → exactly 1 row); `VehicleServiceTests`; `VehicleRepositoryTests.databaseRefusesASaveMadeFromAnOlderVersion` (real DB refuses the stale save); stale/duplicate 409s in `VehicleControllerTests` |
| **Security** | Zero open Critical/High findings on `main`; every control in SECURITY.md verified or a documented accepted risk | CI security jobs | CI green on every merge (see SECURITY.md severity policy) |
| **Accessibility & Usability** | Every control reachable by keyboard and named for screen readers; no information by color alone; list and forms usable at tablet width (800 px) | Semantic labels/tooltips on actions (`Edit <number>`, `Next page`), status shown as text + color, widget tests at 800 px | `widget_test.dart` (tablet-width test, labelled controls). **NOT VERIFIED:** no screen-reader or automated contrast audit has been run |
| **Maintainability** | Every change passes `./mvnw verify` + `flutter analyze` + `flutter test`; layers stay separate (controller → service → repository; screens → repository interface) | CI | CI green; no screen imports HTTP code; no controller holds business rules |

Cold start: the first request after the free instance sleeps takes up to ~60 s. This is a hosting limit, not an
application SLO; the keep-alive job reduces it.

## Infrastructure decisions

**Required** = in place now · **Optional** = add when the trigger happens · **N/A** = not needed for this system.

| Capability | Decision | Why / trigger |
|---|---|---|
| HTTPS/TLS | Required ✅ | Render + Netlify terminate TLS; HSTS set |
| Health / readiness probes | Required ✅ | `/actuator/health`, `/liveness`, `/readiness` |
| Centralized error handling | Required ✅ | `GlobalExceptionHandler` (ProblemDetail) |
| Request IDs + structured logs | Required ✅ | `X-Request-Id`, ECS JSON logs in the container |
| Rate limiting | Required ✅ (login only) | Login is the only expensive, public endpoint. Optional for the rest: add if abuse is seen |
| Timeouts | Required ✅ | Frontend 15 s per request; DB pool (HikariCP) default timeouts |
| DB migrations + rollback | Required ✅ | Flyway, forward-only; rollback = a new migration that reverses the change |
| Connection pooling | Required ✅ | HikariCP (Spring Boot default) |
| Indexing | Required ✅ | Unique index on `vehicle_number` and `users.email`; indexes on `status`, `type` and (via its foreign key) `company` for the list filters and the per-status counts. Search is a "contains" match that no ordinary index serves: it scans, measured at ~15 ms for 5,000 rows |
| Docker | Required ✅ | Render runs the image; digest-pinned, non-root |
| Automated deploy + CI gate | Required ✅ | Render/Netlify auto-deploy from `main`, gated on CI (README) |
| Uptime monitoring | Required ✅ (basic) | Keep-alive workflow emails on failure. Optional: an external monitor with alerts |
| Backups | Required ⚠️ | Provider backups; restore test outstanding (SECURITY.md R5) |
| Staging environment | Optional | Add when more than one person deploys or real data is in production |
| Paging / search on the list | Required ✅ | Done server-side (page ≤ 100 rows, allow-listed sort, escaped search). Revisit full-text search if the fleet passes ~50,000 vehicles |
| Concurrency control on edits | Required ✅ | Optimistic locking: a `version` column; a save from an older version gets 409. Chosen over row locks because edits are rare and a form can stay open for minutes |
| Caching | N/A | Data changes on every save and is small; caching would add invalidation bugs for no gain |
| Load balancer / horizontal scaling | N/A | One instance meets the workload; the app is stateless enough to add it later (move R3 counters first) |
| API gateway / reverse proxy | N/A | Render's edge already proxies and terminates TLS; one API, one client |
| CDN / edge caching | N/A (provided) | Netlify already serves the frontend from its CDN |
| Message queue / workers / webhooks / DLQ | N/A | No async work, no third-party callbacks |
| Retries with backoff / circuit breaker | N/A | No outbound service calls. The frontend does not auto-retry saves (a retried POST could duplicate; the user retries) |
| Idempotency keys | N/A | Duplicate creates are rejected by the unique vehicle number (409) |
| Distributed tracing | N/A | Single service; request IDs are enough |
| Distributed cache | N/A | Nothing to share between instances (one instance) |
| Microservices | N/A | One small domain |
| Infrastructure as code | Optional | Hosting is set up in two dashboards; add a `render.yaml` if environments multiply |
| API versioning | Optional | **Decision 2026-12-03:** the vehicle-list upgrade is a breaking change (array → page, new status values) shipped **without** `/api/v2`: there is exactly one client, built and deployed together with the API, and the status rename would break an old client even behind `/v2`. Cost: a few minutes of mismatch between the Netlify and Render deploys (see README → Deployment). Add `/api/v2` when a second client or a staggered release appears |

## Design patterns in use (and why)

| Pattern | Where | Problem it solves |
|---|---|---|
| Dependency injection / composition root | Spring constructor injection; Flutter `main.dart` | Classes depend on abstractions; tests swap in fakes |
| Factory method | `Vehicle.create`, `AppUser.create`, `VehicleResponse.from` | Entities are never half-built; mapping lives in one place |
| Builder | `JwtClaimsSet.builder()` (framework) | Many optional token claims |
| Repository | Spring Data repositories; Flutter `VehicleRepository` | Screens and services don't know storage details |
| Strategy (framework) | `PasswordEncoder` (delegating), `AuthenticationEntryPoint` | Swap hashing algorithm / error format without touching callers |
| Specification | `VehicleSpecifications` | The list's search and filters are optional and combine freely; one builder instead of a query method per combination, values always bound as parameters |
| Chain of responsibility (framework) | Servlet filters (`RequestIdFilter`, security chain) | Cross-cutting concerns outside the controllers |

Not used on purpose: Singleton as a global (Spring manages bean lifecycles), Abstract Factory/Prototype (no families
of objects or costly clones to justify them).
