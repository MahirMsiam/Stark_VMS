# Stark VMS — Vehicle Management System

A web-based admin application for registering and managing the vehicle fleet of Stark Group.
Signed-in staff can **register, view, search, update and delete vehicles**. The backend owns all
business rules, for example that a **Vehicle Number can only be registered once**.

The repository contains two independent applications:

| Folder | Application | Technology |
|---|---|---|
| [`vms-backend/`](vms-backend) | REST API, business rules, database access | Java 21, Spring Boot 4.2, MySQL 8 |
| [`vms_stark/`](vms_stark) | Admin web interface | Flutter Web (Dart 3.14), Material 3 |

```
Browser (Flutter Web) ──HTTPS/JSON + Bearer token──▶ Spring Boot API ──JPA──▶ MySQL
```

## Features
- Sign in with email and password; every vehicle operation requires a valid session.
- Dashboard after sign-in: vehicle counts by status; documents, driving licences and services that are expired or due within 30 days (each opens its vehicle or driver); maintenance cost of the last 6 months; the latest changes.
- A stored audit trail: every change and every document download is recorded with who, what and when (ids only), shown on the dashboard and in each vehicle's Activity card. Only admins see who made a change.
- Vehicle list searched, filtered (status, type, company), sorted and paged on the server, with fleet summary cards and loading / empty / error states.
- Drivers: register and edit drivers with licence expiry tracking (valid / expiring soon / expired, judged in Bangladesh time), search, filters and paging. Phone, licence number and address are hidden from viewers.
- Assign, change and unassign a vehicle's driver from the vehicle page, with the full assignment history on both the vehicle and the driver; one driver drives one vehicle at a time.
- Maintenance on each vehicle page: record date, type, cost (BDT), workshop, notes and next service due; edit or remove a record; paged history with total cost and a scheduled / due soon / overdue badge; optionally set the vehicle to Maintenance while adding.
- Documents on each vehicle page: upload registration, tax token, insurance, fitness, route permit and other papers (PDF, JPEG or PNG, up to 5 MB) with number, issue and expiry dates; valid / expiring soon / expired / replaced badges; download; delete. Renewals mark the older document as replaced.
- A page for each vehicle (`/vehicles/{id}`) that survives a browser refresh; edits that would overwrite someone else's change are refused.
- Register and edit vehicles: **Vehicle Number, Company, Type, Brand, Model, Status**.
- Validation on both sides; server errors (e.g. duplicate number) are shown under the matching field.
- Delete with confirmation; the UI changes only after the server confirms.
- Responsive phone/tablet/desktop layout, accessible labels.

**Screens:** checked in a browser at 390, 600, 800 and 1400 px wide. Under 600 px the sidebar becomes a menu drawer; 600-1099 px shows an icon sidebar; 1100 px and up shows labels.

## Technologies

**Backend (`vms-backend`)**
- Spring Boot 4.2 (Web MVC, Data JPA / Hibernate, Bean Validation, Actuator)
- Spring Security with OAuth2 Resource Server — stateless **JWT** bearer tokens (HS256), BCrypt password hashes
- MySQL 8.4 with **Flyway** migrations (explicit schema, Hibernate only validates)
- Error responses in the standard **ProblemDetail** (RFC 9457) JSON format
- Maven (wrapper included), JUnit 5, Mockito, H2 for tests

**Frontend (`vms_stark`)**
- Flutter Web 3.50 / Dart 3.14, Material 3
- `http` for API calls, `web` for browser `sessionStorage`
- Layered design: screens → repository / auth service abstractions → API client

## Prerequisites
- **JDK 21+** (`JAVA_HOME` set) — Maven is not needed, the wrapper (`mvnw`) downloads it
- **MySQL 8** running on `localhost:3306`
- **Flutter SDK 3.50+** with Chrome

## Setup and run (local)

### 1. Database (once)
Run as MySQL `root`, choosing your own password:
```sql
CREATE DATABASE stark_vms CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
CREATE USER 'vms_app'@'localhost' IDENTIFIED BY '<db password>';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, DROP, REFERENCES
  ON stark_vms.* TO 'vms_app'@'localhost';
```
Tables are created automatically on first start by Flyway (`vms-backend/src/main/resources/db/migration`).

### 2. Backend configuration
```bash
cd vms-backend
cp .env.example .env      # then edit .env — it is git-ignored, never commit it
```

| Variable | Required | Purpose |
|---|---|---|
| `DB_URL` | no | JDBC URL (default `jdbc:mysql://localhost:3306/stark_vms`) |
| `DB_USERNAME` / `DB_PASSWORD` | yes | Database login (`vms_app` and the password above) |
| `JWT_SECRET` | yes | Token signing key, **at least 32 random characters**: `python -c "import secrets; print(secrets.token_urlsafe(48))"` |
| `JWT_TTL` | no | Session length (default `8h`) |
| `ADMIN_EMAIL` / `ADMIN_PASSWORD` | yes (first run) | First login account, created on startup if missing (password 12+ characters) |
| `CORS_ALLOWED_ORIGINS` | no | Web origins allowed to call the API (default: any `localhost` port) |
| `LOGIN_MAX_FAILURES_PER_EMAIL` / `LOGIN_MAX_FAILURES_PER_ADDRESS` / `LOGIN_WINDOW` | no | Login throttling (defaults `5` / `20` / `15m`) |
| `DOCUMENTS_MAX_PER_VEHICLE` / `DOCUMENTS_MAX_TOTAL` | no | Document storage limits (defaults `100` / `1GB`); keep the total well under the database quota |
| `UPLOAD_MAX_ATTEMPTS` / `UPLOAD_WINDOW` | no | Uploads per user per window (defaults `20` / `10m`) |

Real environment variables override `.env`.

**Roles:** the admin account is `ADMIN` (full access). A read-only account is a `users` row with
`role = 'VIEWER'` (see [`API.md`](vms-backend/API.md#roles)).

### 3. Start the backend
```bash
cd vms-backend
./mvnw spring-boot:run          # Windows: mvnw.cmd spring-boot:run
```
API: `http://localhost:9001` (or `PORT`) · Health check: `http://localhost:9001/actuator/health` → `{"status":"UP",...}`

### 4. Start the frontend
```bash
cd vms_stark
flutter pub get
flutter run -d chrome           # uses http://localhost:9001 by default
```
Sign in with `ADMIN_EMAIL` / `ADMIN_PASSWORD` from `vms-backend/.env`.

## API overview
Base URL `http://localhost:9001`. JSON everywhere. Full contract with all request/response
bodies and error cases: **[`vms-backend/API.md`](vms-backend/API.md)**.

| Method | Path | Auth | Success | Errors |
|---|---|---|---|---|
| `POST` | `/api/auth/login` | public | `200` `{accessToken, tokenType, expiresAt, email}` | `400`, `401`, `429` |
| `GET` | `/api/vehicles` | Bearer | `200` one page of vehicles (`q`, `status`, `type`, `company`, `sort`, `direction`, `page`, `size`) | `400`, `401` |
| `GET` | `/api/vehicles/summary` | Bearer | `200` totals per status | `401` |
| `GET` | `/api/companies` | Bearer | `200` company names | `401` |
| `GET` `POST` `PUT` `DELETE` | `/api/drivers`, `/api/drivers/{id}` | Bearer (writes: ADMIN) | list (search, filters, paging) and driver CRUD; personal fields masked for non-admins | `400`, `401`, `403`, `404`, `409` |
| `PUT` `DELETE` | `/api/vehicles/{id}/driver` | Bearer, ADMIN | assign, change or remove a vehicle's driver | `400`, `401`, `403`, `404`, `409` |
| `GET` | `/api/vehicles/{id}/assignments`, `/api/drivers/{id}/assignments` | Bearer | one page of assignment history | `400`, `401`, `404` |
| `GET` `POST` `PUT` `DELETE` | `/api/vehicles/{id}/maintenance`, `/{recordId}` | Bearer (writes: ADMIN) | maintenance history with totals; add, edit, remove records | `400`, `401`, `403`, `404`, `409` |
| `GET` | `/api/dashboard`, `/api/vehicles/{id}/activity` | Bearer | the dashboard; one page of a vehicle's activity (actor shown to admins only) | `400`, `401`, `404` |
| `GET` `POST` `DELETE` | `/api/vehicles/{id}/documents`, `/{documentId}`, `/{documentId}/file` | Bearer (writes: ADMIN) | list documents with expiry state; upload (multipart); download; delete | `400`, `401`, `403`, `404`, `409`, `413`, `429` |
| `GET` | `/api/vehicles/{id}` | Bearer | `200` vehicle | `401`, `404` |
| `POST` | `/api/vehicles` | Bearer, ADMIN | `201` vehicle + `Location` header | `400`, `401`, `403`, `409` |
| `PUT` | `/api/vehicles/{id}` | Bearer, ADMIN | `200` vehicle | `400`, `401`, `403`, `404`, `409` |
| `DELETE` | `/api/vehicles/{id}` | Bearer, ADMIN | `204` | `401`, `403`, `404`, `409` |
| `GET` | `/actuator/health` | public | `200` | `503` if the database is down |

Vehicle JSON:
```json
{
  "id": 1,
  "vehicleNumber": "DHAKA METRO-GA-11-2345",
  "company": "Stark Logistics",
  "type": "TRUCK",
  "brand": "Tata",
  "model": "LPT 1613",
  "status": "ACTIVE",
  "version": 0
}
```
- `type`: `CAR`, `SUV`, `VAN`, `MICROBUS`, `BUS`, `TRUCK`, `PICKUP`, `MOTORCYCLE`
- `status`: `ACTIVE`, `MAINTENANCE`, `INACTIVE`
- `company` must be one of `GET /api/companies`; `PUT` must send the `version` it last read (`409` `STALE_VERSION` otherwise). Details: [`vms-backend/API.md`](vms-backend/API.md).
- `vehicleNumber` is unique, 4–30 characters, stored upper case with single spaces.

Errors always use one shape:
```json
{ "status": 409, "title": "Conflict", "detail": "Vehicle number KA-01 is already registered" }
```
Validation failures (`400`) add `"errors": { "<field>": "<message>" }`.

Example with curl:
```bash
TOKEN=$(curl -s -X POST http://localhost:9001/api/auth/login -H "Content-Type: application/json" \
  -d '{"email":"admin@starkgroup.com","password":"<password>"}' | sed -E 's/.*"accessToken":"([^"]+)".*/\1/')
curl -H "Authorization: Bearer $TOKEN" http://localhost:9001/api/vehicles
```

## Deployment
**Backend** (Render → New → Web Service → this repo)
- **Root directory** `vms-backend`, **Language/Runtime** `Docker` (Render has no native Java runtime; the
  [`Dockerfile`](vms-backend/Dockerfile) builds with the Maven wrapper and runs on Java 21).
- **Health check path** `/actuator/health`. The port comes from Render's `PORT` variable automatically.
- **Database:** Render only hosts PostgreSQL, so use a hosted **MySQL 8** (e.g. Aiven, Railway) and create
  the `vms_app` user/grants from the setup SQL above. Flyway creates the tables on first start.
- **Environment variables** (Render → Environment; never in the repo):

  | Variable | Production value |
  |---|---|
  | `DB_URL` | `jdbc:mysql://<host>:<port>/<database>?sslMode=REQUIRED` |
  | `DB_USERNAME` / `DB_PASSWORD` | the hosted database login |
  | `JWT_SECRET` | a **new** random value, 32+ characters |
  | `ADMIN_EMAIL` / `ADMIN_PASSWORD` | the first production login (**new** password, 12+ characters) |
  | `CORS_ALLOWED_ORIGINS` | the frontend URL only, e.g. `https://stark-vms.<your-subdomain>.workers.dev` |
  | `APP_TIME_ZONE` | optional: the business time zone for licence expiry, default `Asia/Dhaka` |

  Free instances sleep when idle: the first request after a pause can take a minute or more (147 s was measured on
  2026-12-03). The app waits up to 3 minutes for an answer (4 for uploads and downloads) before it reports a timeout.
- **Deploy only green builds:** Render → Settings → Auto-Deploy = **After CI Checks Pass**, and GitHub →
  Settings → Branches → protect `main` requiring the [CI](.github/workflows/ci.yml) checks. Then a failed test or a
  critical security finding blocks the deploy (policy: [`SECURITY.md`](SECURITY.md)).

- **Releasing the vehicle-list upgrade (migrations V4–V7, breaking API change):**
  1. **Back up the production MySQL first** (provider snapshot/export). V4 merges `AVAILABLE` and `IN_USE` into `ACTIVE`
     and **cannot be undone**; V6 adds a foreign key from `vehicles.company` to the new `companies` table.
  2. Merge only with CI green. Flyway applies V4–V7 when the new backend starts. MySQL cannot roll back table changes, so if a
     later step fails, the earlier ones stay applied and the old backend can no longer read the data: restore the backup
     instead of retrying by hand.
  3. The frontend and backend deploy separately, so for a few minutes the new app may call the old API (the list shows
     "Could not load vehicles"; reloading fixes it once both are live). Rolling back the backend alone is **not** possible
     after V4 has run, because the old code does not know `ACTIVE`: roll back by restoring the backup.

- **Releasing drivers (migrations V8-V9):** purely additive (a `drivers` table, a `driver_id` column on vehicles, a history table), so no existing data is rewritten. Still take a database backup first. The production database is **TiDB**, not MySQL: run the new backend against a TiDB branch of the cluster before merging (the new foreign keys and the unique key on `vehicles.driver_id` are the parts to watch), because the automated tests run on H2 and MySQL.
- **Releasing maintenance (migration V10):** purely additive (one `maintenance_records` table). Back up first. Rolling back to the previous backend should work because nothing existing changes (not tested).
- **Releasing documents (migration V11):** purely additive (`vehicle_documents` and `document_files`, the file bytes in a
  `MEDIUMBLOB`). From now on add **`--hex-blob`** to the backup command, so file bytes survive the dump exactly
  (`mysqldump --hex-blob --skip-lock-tables --column-statistics=0 ...`); a dump is about twice the size of the stored files.
  A file is at most 5 MB because TiDB limits one row to 6 MiB by default. Before merging, start the new backend against a
  TiDB branch, upload a file of exactly 5 MB, download it and compare; after deploying, watch the storage use in the TiDB
  console (uploads stop at `DOCUMENTS_MAX_TOTAL`, default 1 GB).
- **Releasing the dashboard (migration V12):** purely additive (one `audit_events` table, no foreign keys). Back up first
  (with `--hex-blob`). The activity starts empty at deploy: older changes exist only in Render's logs. After deploying,
  open the dashboard and make one change; it should appear under Recent activity.

**Frontend** (Cloudflare, static files only; any static host would work)

The [CI](.github/workflows/ci.yml) job *Deploy frontend (Cloudflare)* builds `vms_stark/` and publishes it after a push to
`main`, only when every other job passed. [`vms_stark/wrangler.jsonc`](vms_stark/wrangler.jsonc) names the site
(`stark-vms`) and [`vms_stark/web/_headers`](vms_stark/web/_headers) sets its security headers.

First-time setup, **before** the job first runs (otherwise it fails):
1. Create a Cloudflare account and choose its `workers.dev` subdomain. The site will be `https://stark-vms.<subdomain>.workers.dev`.
2. Create a custom API token with only **Workers Scripts: Edit** on that account.
3. GitHub → Settings → Environments → `production`, deployment branches **`main` only**. Add the secrets
   `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`, and the variable `API_BASE_URL` (the backend's `https://` address).
4. Add the site's address to `CORS_ALLOWED_ORIGINS` on Render.

`API_BASE_URL` is compiled into the app and is public: never put secrets in a `--dart-define`.
To roll back, choose an earlier version of the Worker in the Cloudflare dashboard (or `npx wrangler rollback`).
If Render's Auto-Deploy is *After CI Checks Pass*, a failed frontend deploy also holds back the backend: re-run the job,
or use Manual Deploy in Render.

To build by hand:
```bash
cd vms_stark && flutter build web --release --dart-define=API_BASE_URL=https://<your-backend-url>
```

## Tests
```bash
cd vms-backend && ./mvnw verify     # unit + integration tests on H2, plus real MySQL via Docker (skipped without Docker)
cd vms_stark   && flutter test      # widget, API-contract and auth tests (live tests are skipped by default)
```

## Project structure
```
vms-backend/src/main/java/com/starkgroup/vms/
  controller/   REST endpoints (HTTP only)
  service/      business rules (duplicate Vehicle Number, login, tokens)
  repository/   Spring Data JPA
  entity/       JPA entities (Vehicle, Company, Driver, VehicleAssignment, MaintenanceRecord, AppUser)
  dto/          request/response records with validation
  exception/    global error handling (ProblemDetail)
  config/       security, CORS, first admin account
vms_stark/lib/
  screens/      login, dashboard, vehicle list/detail/form, driver list/detail/form
  widgets/      reusable UI (app shell, badges, banners, dialogs)
  data/         Vehicle, Company, Driver and Assignment repositories + API implementations, ApiClient (the only HTTP code)
  auth/         AuthService, session handling
  models/ theme/
```
More detail: [`vms-backend/README.md`](vms-backend/README.md) · [`vms_stark/README.md`](vms_stark/README.md) ·
security matrix and policy: [`SECURITY.md`](SECURITY.md) · quality targets and infrastructure decisions: [`NFR.md`](NFR.md)
