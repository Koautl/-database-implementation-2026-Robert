# Hair Fix Salon: tasks 1, 2, and 3

Robert Martinez-Olivera and Yaswanth Gosukonda

**Update:** Tasks 4–6 extend this milestone. Use [the current drill-down/metadata guide](TASKS_4_5_6_README.md) as well; `setup:web` now applies both numbered migrations and adds the grid indexes.

This update connects the existing website to MySQL through a Node.js service. It implements the operational backend, server-enforced login/roles, and live daily metrics. It was developed against the submitted `-database-implementation-2026-Robert-main (1).zip`.

## What works

- Sign in using a database account record and a real password hash. There is no browser role selector.
- Use customer, staff, and administrator dashboards with server-enforced access.
- View daily appointment counts, status counts, collected charges, refunds, and net revenue. Staff/admin dashboards also show active staff, staff available that day, and open 15-minute intervals.
- Filter by salon date/location, refresh, and page through the selected day's appointments.
- Browse the real service catalog and available appointment times.
- Book an appointment through `sp_BookAppointment` and see it persist after a page reload.
- Change an eligible appointment's status through the existing procedure. The Actions dialog uses allowed workflow transitions. Customers can cancel only their own eligible appointments; staff can act only on assigned appointments.
- Use the reschedule API through the existing procedure. A reschedule form is not included in this milestone.
- Sign out and invalidate the server session.

The existing sharp, black-and-white page style is retained. Fake dashboard rows, numbers, and mock authentication have been removed from the connected pages.

## Apply this update to the shared repository

1. Pull your teammate's latest changes and create a working branch, for example `feature/operational-app`.
2. Extract the update ZIP outside the repository and review its file list.
3. Copy its contents into the repository root, keeping the folder structure. Merge overlapping frontend/README changes if your teammate edited those files after the submitted ZIP.
4. Keep your existing `.gitignore` rules and append the new exclusions if needed.
5. Follow the setup steps below, run the tests, then commit and push the reviewed files.

The update ZIP contains only new/changed files. It does not replace `tables.sql`, `keys.sql`, `procedures.sql`, `triggers.sql`, `security.sql`, or your other original SQL components. The adapter is in a separate migration so your partner can see exactly what changes.

Do not upload `.env`, `node_modules`, or the local database. The ZIP excludes these. Commit `package-lock.json` so both teammates install the same dependency versions.

## Requirements

- Node.js 22.14 or later, with npm.
- MySQL 8.x with the existing Hair Fix Salon ODS, procedures, triggers, and sample data installed.
- Named MySQL time zones, including `America/New_York`.
- A database-owner login for the one-time web setup. The application itself runs as the limited `hfs_web` account.

## Setup on an existing salon database

Do these steps from the repository root in a terminal. Keep MySQL Workbench open if you want to inspect the saved rows.

1. Install dependencies:

   ```bash
   npm ci --include=dev
   ```

2. Copy `.env.example` to `.env`, then edit `.env` locally:

   ```bash
   cp .env.example .env
   ```

   Set `DB_HOST` and `DB_PORT` to your Workbench connection's server. Choose a new, long `DB_PASSWORD` for the dedicated `hfs_web` account. Set `SETUP_DB_USER`/`SETUP_DB_PASSWORD` to your existing database-owner credentials. Choose `DEMO_PASSWORD` for the fictional seed users.

   Keep `APP_ORIGIN=http://localhost:3000` for the default local setup. Open that exact hostname in your browser so origin checks agree. For a remote MySQL server, supply its trusted CA certificate through `DB_SSL_CA`.

3. Run the web setup:

   ```bash
   npm run setup:web
   ```

   This adds `WebSession`, replaces `sp_ResolveActor` with the session-aware version, creates/updates the dedicated `hfs_web` account, and applies its limited grants. It sets hashed passwords only on known fictional seed accounts whose passwords are still `TEST_HASH_NOT_FOR_AUTHENTICATION_*`. Existing real hashes and business records are preserved.

   Running it again is supported. It resets the grants/password of the dedicated `hfs_web` account to the configured values, reinstalls the same actor resolver, and leaves already-initialized user hashes alone. Run it during setup or maintenance because replacing the procedure is not an atomic DDL migration.

4. Start the application:

   ```bash
   npm start
   ```

5. Open `http://localhost:3000`. Do not open the HTML files with `file://`.

The code never needs database-owner credentials while serving requests. You may remove `SETUP_DB_PASSWORD` from your local `.env` after setup and provide it again when needed.

If your shell globally sets `NODE_ENV=production`, local HTTP will intentionally fail the production HTTPS check. Use `NODE_ENV=development npm start` for the local demo, and the same prefix for setup/tests if needed. For deployment, use HTTPS and keep production mode enabled.

## Demo users

Use the `DEMO_PASSWORD` you chose during first setup. There is no default password embedded in the project.

| Role | Email |
| --- | --- |
| Customer | `alex.morgan@example.test` |
| Another customer | `jamie.patel@example.test` |
| Staff | `riley.chen@hairfix.example.test` |
| Administrator | `admin@hairfix.example.test` |

Passwords are salted scrypt hashes in `UserAccount.PasswordHash`. Other hash formats are not accepted by this implementation. Account registration and password-reset screens are later work; changing `DEMO_PASSWORD` after initialization does not reset existing hashes.

## If the ODS has not been built yet

Use the existing `schema/BUILD_README.md` to build a new disposable development database first, then run `npm run setup:web`.

The original full build drops and recreates `hair_fix_salon`. Do not rerun it on a database containing work you need to keep. The web migration is the upgrade path for an existing database.

The original `sp_VerifyCoreBuild` checks exactly the old 14-table, six-appointment seed. After this update there are 15 tables, and bookings change the seed counts. That old seed verifier is not an acceptance test for the connected application; use this milestone's tests instead.

If you deliberately rebuild the ODS from scratch, rerun `npm run setup:web` afterwards. The old build restores the old resolver and removes session storage.

## MySQL time zones

The setup checks named time-zone conversion and stops if it is unavailable. On a Linux MySQL server, the database administrator can load system zone data using:

```bash
mysql_tzinfo_to_sql /usr/share/zoneinfo | mysql -u root -p mysql
```

Run this on the MySQL server machine. The standard MySQL container normally loads its time-zone tables during initialization. In Workbench, verify:

```sql
SELECT CONVERT_TZ(UTC_TIMESTAMP(), '+00:00', 'America/New_York') AS SalonNow;
```

The result must not be `NULL`.

## How the security boundary works

1. Login accepts email/password only. Browser-supplied role or actor fields are rejected.
2. The server checks the hash and loads the account's role from MySQL.
3. A random session token is sent in an HttpOnly, SameSite cookie. Only its SHA-256 hash is stored in `WebSession`. HTTPS deployments also set Secure.
4. Each protected request reloads the current account/role, checks account/profile activity, session expiry, and the password version. Disabling an account or changing its password invalidates access; a failed validation removes the session.
5. Mutations require a session-specific CSRF token. Cross-origin writes are rejected. Login is rate limited to 20 attempts per client IP per 15 minutes for this single-process service.
6. The service uses its validated session to set a connection-local context before calling a stored procedure. `sp_ResolveActor` verifies that context against `WebSession` and independently loads the database role.
7. Connection context is cleared before a pooled connection is reused. Failed operations roll back.

The `hfs_web` database credential is a trusted server credential. It has reads needed by authentication/dashboard queries and access to session storage, plus EXECUTE on five approved procedures and the availability function. It has no direct appointment/history/payment writes and cannot call the internal `sp_ApplyStatusChange` helper. Never send this credential to the browser. Compromising it compromises the service trust boundary.

Existing named Workbench users still follow the original login-to-email/DB-role checks. The migration retains the original database-owner `root` exception for maintenance; the website is explicitly forbidden from using root as its runtime account.

## Dashboard definitions

| Metric | Definition |
| --- | --- |
| Appointments and status counts | Appointments whose salon-local start falls on the selected date, including cancelled/no-show records in the total |
| Collected charges | Succeeded Charge rows whose transaction date falls on the selected day |
| Refunds | Succeeded Refund rows whose transaction date falls on the selected day |
| Net revenue | Collected charges minus refunds; not profit |
| Active staff | Staff with active staff records and active accounts at the location |
| Staff available that day | Distinct staff with at least one 15-minute period permitted by the schedule function |
| Open 15-minute intervals | Schedule-permitted quarter-hour periods without an overlapping non-cancelled appointment; includes the whole selected day, not just future times |

Customer metrics are limited to their own appointments/payments. Staff metrics are limited to their assigned appointments/payments and their own schedule. Administrator metrics cover the selected salon location. Appointment values are not multiplied by payment joins.

The original ODS stores business DATETIME values in salon-local wall time; the adapter preserves that convention. Session timestamps use UTC. This milestone does not migrate all ODS timestamps to UTC or change the pre-existing no-show overlap policy.

The seed data is in October/November 2026. An empty dashboard today is valid when there are no appointments today. Select `2026-10-20` to see one completed appointment and $70 in succeeded charges: a $45 payment plus a $25 deposit paid that day for a different appointment.

## Tests and evidence

```bash
npm test
```

Integration tests create fixture schedules, appointments, history, and payments. Run them only against a separate test ODS, with `.env` pointing to that database server:

```bash
ALLOW_INTEGRATION_WRITES=1 npm run test:integration
```

They leave their fixture rows in that disposable database for inspection. The run prints the generated fixture date. Re-running creates a new fixture date; use a fresh disposable database for a completely clean run.

For browser tests, start the app, install Chromium once, then run:

```bash
npx playwright install chromium
npm run test:browser
```

The optional full booking/cancellation browser check uses the fixture date printed by an integration run:

```bash
ALLOW_INTEGRATION_WRITES=1 BROWSER_BOOKING_DATE=YYYY-MM-DD npm run test:browser
```

Tests use the seed demo accounts and your configured `DEMO_PASSWORD`. The default browser check is read-only apart from login/logout. Screenshots go to ignored `test-artifacts/`. A fresh server process resets the development login limiter if repeated browser test runs hit it.

See [test results and requirement mapping](docs/TASKS_1_2_3_TEST_REPORT.md). These tests cover this milestone; they are not the outstanding rerun of the original 20 SQL test cases.

## Short walkthrough for our partner

1. Sign in as the administrator and select October 20, 2026. Explain the live counts and revenue definition.
2. Sign out and sign in as Alex. Show that manually opening `/admin-dashboard.html` returns 403.
3. Use Book appointment to choose an available future slot for a qualified stylist. The original recurring schedule seed ends December 31, 2026; use a date in that range or create a new schedule in your test ODS.
4. Open the customer dashboard for the booking date and show the saved row. Refresh the page to demonstrate persistence.
5. Use Actions to cancel an eligible appointment with a reason, then show the updated dashboard and the history row in Workbench.
6. Read the JSON request logs in the terminal: request ID, actor ID, route, result/error code, and duration. Passwords, session tokens, and request bodies are excluded.

## Work still outside this milestone

At the original tasks 1–3 checkpoint, clickable drill-downs and INDICATOR/VALUE forms were still open. They are now implemented in [tasks 4–6](TASKS_4_5_6_README.md). The required temporal audit screen, columnar warehouse, incremental ETL, reporting database, all 20 original SQL reruns, and final FRD/TDD/ERD updates remain open. `reports.html` is a static layout preview restricted to administrators.

The legacy concurrency/payment-constraint issues identified in the checklist still need their own fixes and tests. The older tasks 1–3 test report is historical evidence; the new report records the tasks 4–6 verification.
