# Hair Fix Salon Final Project Checklist

December 16 update: cleanup and ERD are merged. [Exact merged-version verification and linked rehearsal](docs/FINAL_RELEASE_REHEARSAL.md) passed all 14 regression groups on 179783f, plus the browser appointment → audit → warehouse/reporting journey. This is technical execution evidence, not the teammates' presentation sign-off. Large-scale evidence remains the December 14 run.

**Team:** Robert Martinez-Olivera and Yaswanth Gosukonda  
**Course:** Database Systems Implementation, 01:198:437:01  
**Baseline review date:** December 5, 2026<br>
**Presentation:** Tuesday, December 15, 2026 at 2:00 PM ET  
**Final deliverables due:** Friday, December 18, 2026 at 11:59 PM ET  
**Progress updated:** December 8, 2026 (tasks 1–9 implementation status)<br>
**Submitted ZIP:** `-database-implementation-2026-Robert-main (1).zip`

## How to use this checklist

This tracks the remaining work identified by comparing our submitted ZIP with the final project requirements, the November 9 audit-trail update, Prof. Lau's email, and `Professor_Follow_Up_Responses.md`.

The submitted ZIP and the previously reviewed `(1)(1).zip` copy have identical SHA-256 hashes. The findings apply to the submitted ZIP. They describe that snapshot, not any later or unpushed work.

- Assign an owner to each workstream below. Leave ownership unassigned until we agree who will do it.
- Keep a task unchecked until its implementation and relevant verification are complete.
- Link the implementing commit or pull request and the test output in the evidence column.
- Existing components marked checked mean the source is present, not that the final system has passed its tests.
- P0 identifies the main live-demo blockers. P1 work still needs attention before submission; the label does not make it optional.
- Technology choices, route names, metrics, table lists, page sizes, and schedules described as examples or recommendations are design suggestions. The professor requires the capabilities, not those exact names.
- The 100,000-appointment target comes from our written follow-up commitment. The final assignment itself asks for enough data to make pagination and aggregation meaningful.

## Navigation

- [Progress tracker](#progress-tracker)
- [Reviewed snapshot](#reviewed-snapshot)
- [Existing components](#existing-components)
- [P0: operational application](#p0-operational-application)
- [P0: warehouse and reporting](#p0-warehouse-and-reporting)
- [P1: data volume and performance](#p1-data-volume-and-performance)
- [P1: open ODS feedback](#p1-open-ods-feedback)
- [P1: final documents and tests](#p1-final-documents-and-tests)
- [P1: repository and presentation](#p1-repository-and-presentation)
- [Recommended work order](#recommended-work-order)
- [Completion rules](#completion-rules)

## Progress tracker

Statuses: **Open**, **In progress**, **Implemented/tested**, **Blocked**, or **Verified**. Implemented/tested means the code has local test evidence; it does not replace the final-document and teammate-reproduction requirements for Verified.

Tasks 4–6 tested implementation: [c7350bc](https://github.com/Koautl/-database-implementation-2026-Robert/commit/c7350bc19f2108b75077e7c93f1b59cba8272bbe). The accompanying documentation commit updates this checklist and adds the recorded evidence.

| Sections | Workstream | Owner | Status | Commit / PR / test evidence |
| --- | --- | --- | --- | --- |
| 1 | Application service and real ODS connection | Robert | In progress | [Merged PR #1](https://github.com/Koautl/-database-implementation-2026-Robert/pull/1); operational routes tested; audit endpoint remains task 7 |
| 2 | Server authentication and role enforcement | Robert | Implemented/tested | [PR #1](https://github.com/Koautl/-database-implementation-2026-Robert/pull/1), [regression evidence](docs/evidence/tasks456-regression.tap) |
| 3 | Live daily dashboard | Robert | Implemented/tested | Live metrics tested; documented in the merged final FRD draft. [Report](docs/TASKS_4_5_6_TEST_REPORT.md) |
| 4–5 | Metric drill-downs and server paging | Robert | Implemented/tested | [Tasks 4–6 guide](TASKS_4_5_6_README.md), [D01–D03 / P01–P02 / browser tests](docs/TASKS_4_5_6_TEST_REPORT.md) |
| 6 | Workflow and INDICATOR/VALUE metadata screens | Robert | Implemented/tested | [M01–M05 / browser tests](docs/TASKS_4_5_6_TEST_REPORT.md); exact class naming confirmation still open |
| 7 | Temporal history and audit query screen | Yaswanth Gosukonda | Implemented; database/API tests passed | [Notes](TASKS_7_README.md), [regression results](docs/FINAL_TEST_RESULTS.md); final manual audit-screen rehearsal remains open |
| 8 | Columnar warehouse schema | Yaswanth Gosukonda | Implemented and integrated with ETL | [Notes](TASKS_8_README.md), [tasks 10–16](TASKS_10_16_README.md); the earlier empty-warehouse milestone is historical |
| 9 | Region and profit reporting data | Yaswanth Gosukonda | Implemented/tested | [Task 9 notes](TASKS_9_README.md), [final FRD draft](docs/Hair_Fix_Salon_FRD.md); region, cost history and booked-cost snapshots feed reporting |
| 10 | Intraday incremental ETL | Robert | Implemented; regression evidence linked below | [Tasks 10–16 guide](TASKS_10_16_README.md), [test results](docs/FINAL_TEST_RESULTS.md) |
| 11 | Reporting database and BI simulation queries | Robert | Implemented; regression evidence linked below | [Tasks 10–16 guide](TASKS_10_16_README.md) |
| 12–13 | Dummy data and performance evidence | Robert | v2 verified: 100k appointments, zero conflicts, populated deep page | [Integrity follow-up](docs/FINAL_INTEGRITY_FIXES.md) |
| 14–16 | Payment, booking and audit integrity | Robert | Implemented/tested; direct-write guards and 30 payment races passed | [Integrity follow-up](docs/FINAL_INTEGRITY_FIXES.md) |
| 17 | Time-zone and workflow cleanup | Yaswanth Gosukonda | Time-zone changes implemented; workflow cleanup remains partial | Migration 006; unchecked items in section 17 remain open |
| 18 | Versioning and migration support | Yaswanth Gosukonda | Implemented; final tag still open | [Schema history](docs/SCHEMA_HISTORY.md); checksum safety strengthened in this follow-up |
| 19 | Final FRD | Team | Reconciled December 15; team acceptance remains | [FRD](docs/Hair_Fix_Salon_FRD.md); explicit audit screen, interface limits and final-ID crosswalk added |
| 20 | Final TDD | Team | Reconciled through migrations 001–008; final sign-off remains | [TDD](docs/Hair_Fix_Salon_TDD.md); actual evidence references and manual limitations recorded |
| 21 | Final ODS and warehouse/reporting ERDs | Team | Final PDF and editable sources added; static SQL coverage verified | [Final ERD and verification](docs/erd/README.md), SQL baseline 4178427 |
| 22 | Test rerun and evidence | Robert | Candidate passed; exact final-tag sign-off still open | [December 14 follow-up](docs/FINAL_INTEGRITY_FIXES.md): all 14 groups and 20 original cases passed; direct-write and v2 scale-quality failures resolved |
| 23 | Requirement traceability | Robert | Implemented: final-document reconciliation pending | [FR-01–25 and FNL-01–16 matrix](docs/FINAL_TRACEABILITY.md), including failed/partial/open requirements |
| 24–26 | Repository setup, live demo, and submission | Unassigned | Open | Pending |

## Reviewed snapshot

**Historical baseline, not the current implementation:** The following paragraph describes the submitted ZIP. Tasks 1–3 are merged in PR #1; tasks 4–6 add drill-downs and generated forms as documented in [the current guide](TASKS_4_5_6_README.md). The warehouse, temporal audit screen, final documents, scale tests, and original 20-test rerun are still separate work.

The reviewed ZIP contains our midterm ODS and a static front-end prototype. It has a useful MySQL ODS foundation, including 14 operational tables, workflow metadata, procedures, views, triggers, roles, a build script, and static front-end pages. The front end is explicitly configured for mock mode, has no application server, does not persist GUI actions, and allows a user to choose a role in the browser. The ZIP has no warehouse, columnar database, incremental ETL, reporting database, metadata-generated screens, server-paged grids, or compliant temporal audit screen.

The old FRD, TDD, ERD, test report, and traceability only describe the midterm ODS. They do not cover the final two-part architecture.

## Existing components

- [x] MySQL ODS schema with operational salon entities.
- [x] Appointment workflow tables: `AppointmentStatus` and `AppointmentStatusTransition`.
- [x] Stored procedures for booking, rescheduling, cancellation, status changes, schedules, payments, and operational reads.
- [x] Transaction and rollback patterns in the operational procedures.
- [x] MySQL roles and grants as a database security layer.
- [x] Static GUI pages and an API client abstraction that can be switched from mock mode to server mode.
- [x] Existing operational views for schedules, revenue, workload, popular services, and cancellations.
- [x] Existing appointment event history as a starting point, although it does not meet the final temporal-history requirement.

## P0: operational application

### 1. Build a real application service between the ODS and GUI

- [x] Choose and document the server technology. The simplest fit with the existing JavaScript front end is Node.js with Express and a MySQL driver, but another server framework is acceptable.
- [x] Add a server project with a dependency file, start command, environment configuration, and `.env.example` containing no real passwords.
- [x] Add a pooled MySQL connection used only by the application service.
- [ ] Implement the existing API contract instead of leaving it as documentation only.
- [ ] Implement routes covering the following capabilities; route names below are suggestions to align with the existing API contract:
  - [x] `POST /api/v1/auth/login`
  - [x] `POST /api/v1/auth/logout`
  - [x] `GET /api/v1/auth/session`
  - [x] `GET /api/v1/services`
  - [x] `GET /api/v1/staff`
  - [x] `GET /api/v1/availability`
  - [x] `POST /api/v1/appointments`
  - [x] `PATCH /api/v1/appointments/:id/status`
  - [x] `GET /api/v1/dashboard/daily`
  - [x] paged drill-down endpoints
  - [x] metadata endpoints
  - [ ] audit-trail endpoint
- [x] Call the existing stored procedures from the server rather than rebuilding booking rules only in JavaScript.
- [x] Return stable HTTP status codes and error bodies for validation, authorization, conflict, not-found, and server errors.
- [x] Add server-side logging with request ID, authenticated user ID, route, result, error, and duration. Do not log passwords or password hashes.
- [x] Add a health endpoint that verifies both the application service and ODS connection.
- [x] Change `assets/config.js` from `mode: 'mock'` to server mode for the final demo.
- [x] Remove the mock-data scripts from production pages or guarantee they cannot silently replace server failures during the demo.
- [x] Update the front-end README because it currently says there is no server, authentication, persistence, or database connection.

**Current evidence:** Operational API and real GUI writes are implemented and regression-tested. The complete original contract is not claimed: audit/reporting capabilities remain separate. [Setup](TASKS_1_2_3_README.md), [current tests](docs/TASKS_4_5_6_TEST_REPORT.md).

**Acceptance evidence:** Create an appointment in the GUI, refresh the browser, and show that the same appointment still exists in MySQL and in the GUI.

### 2. Fix role enforcement on the server

This is the specific open issue identified by Prof. Lau.

- [x] Remove the role selector from `login.html`.
- [x] Remove `role` from the login request body in `app.js` and `API_CONTRACT.md`.
- [x] Authenticate only with credentials, then load the user's role from `UserAccount -> Role` on the server.
- [x] Store only trusted identity information in the authenticated server session, such as `UserID` and a server-loaded role.
- [x] Use a secure, HTTP-only, SameSite session cookie. Use the Secure flag when running over HTTPS.
- [x] Add server middleware that rejects unauthenticated requests.
- [x] Add server authorization middleware for customer, staff, and administrator routes.
- [x] Never accept a role or actor ID from the browser as proof of authorization.
- [x] For customer operations, derive the customer profile from the authenticated user rather than accepting another `CustomerID` without checking ownership.
- [x] For staff operations, derive the staff profile from the authenticated user and verify assignment to the appointment.
- [x] For administrator operations, verify the administrator role from the session before the handler runs.
- [x] Make the server choose the dashboard route from the authenticated role. Do not let the browser choose its own admin route after login.
- [x] Protect the HTML/API routes so manually opening `admin-dashboard.html` does not provide administrator data or actions.
- [x] Decide how the pooled application database account works with `sp_ResolveActor`. The current routine expects the MySQL session login to match `UserAccount.Email`, which will not work cleanly with one pooled service account.
- [x] Update `sp_ResolveActor` or the service design so the trusted application service supplies the authenticated user ID and the database independently loads the role from `UserAccount`; never let the browser supply the role.
- [x] Keep the database grants as a second layer, but do not treat browser navigation as security.
- [x] Add a negative test that supplies `role: admin` from a customer session and proves it cannot elevate privileges. The protected admin request must be rejected, normally with HTTP 403.
- [x] Add a negative test that a customer cannot call an admin endpoint directly.
- [x] Add a negative test that a customer cannot book, cancel, or view another customer's appointment.

**Current evidence:** Server-loaded roles, ownership checks, session revocation and role-tampering rejection are covered by the current regression run. HTTPS cookie behavior is configured; a production HTTPS deployment has not been exercised. [Test report](docs/TASKS_4_5_6_TEST_REPORT.md).

**Acceptance evidence:** Log in as a customer, alter the request in browser developer tools to claim `admin`, call an admin endpoint, and show a server-side 403 response with no protected data returned.

### 3. Replace static dashboards with live daily ODS metrics

- [ ] Define the exact daily metrics in the FRD. Recommended minimum:
  - [x] total appointments today
  - [x] scheduled or confirmed appointments
  - [x] in-progress appointments
  - [x] completed appointments
  - [x] cancellations
  - [x] no-shows
  - [x] collected revenue today
  - [x] refunds today
  - [x] staff working today
  - [x] open capacity or available slots
- [x] Create an ODS query, view, or stored procedure that calculates the metrics for a requested salon date and location.
- [x] Make the server call that database object and return live metric values.
- [x] Replace the hard-coded numbers in the admin and staff dashboards.
- [x] Display the selected date, location, last refresh time, and loading/error states.
- [x] Add refresh behavior that refetches the server rather than rereading local mock data.
- [x] Ensure salon-local date calculations use the location time zone.

**Current evidence:** The live metrics and refresh behavior are tested. Exact definitions are in the setup guides; moving them into the final FRD remains open. [Test report](docs/TASKS_4_5_6_TEST_REPORT.md).

**Acceptance evidence:** Change an appointment status in the GUI and show the relevant dashboard metric change after refresh.

### 4. Add drill-down grids for every dashboard metric

- [x] Make each metric card clickable or provide a clear “View records” action.
- [x] Pass the metric, date, location, and any other dashboard filters to the drill-down endpoint.
- [x] Return only the records that make up the selected metric.
- [x] Show a grid title and filter summary so the user knows why those rows are shown.
- [x] Include useful columns such as appointment ID, time, customer, staff, service, status, amount, and location.
- [x] Add loading, empty, error, and retry states.
- [x] Preserve the user's dashboard filters when opening and closing a drill-down.
- [x] Verify that the metric count matches the total count represented by its drill-down query.

**Current evidence:** All 13 administrator metrics reconcile with their paged rows (D01–D03). Money cards reconcile to signed contribution sums, not row counts; cards and grids are separate requests and can change during concurrent activity. [Test report](docs/TASKS_4_5_6_TEST_REPORT.md).

**Acceptance evidence:** Click the “No-shows today” metric and show the exact no-show appointment rows returned from the ODS.

### 5. Implement server-side paged grid loading

The submitted grids are small hard-coded HTML tables and do not paginate.

- [x] Add `limit` and `offset` or cursor parameters to every large-grid API endpoint.
- [x] Choose and document a maximum page size, such as 25 or 50 rows.
- [x] Use a deterministic order with a tie-breaker key, such as `StartDateTime, AppointmentID`.
- [x] Execute a separate database query for each page. Do not load the full table and slice it in the browser.
- [x] Return page metadata such as `limit`, `offset`, `hasMore`, and optionally `totalCount`.
- [x] Add Next/Previous controls or incremental loading as the user scrolls.
- [x] Prevent duplicate requests while a page is loading.
- [x] Cancel or ignore stale requests when filters change.
- [x] Reset the offset when a filter or sort changes.
- [x] Add indexes supporting the grid's filters and stable order.
- [x] Demonstrate network requests for offset 0, then offset 25, then offset 50.
- [x] Test empty final pages, invalid offsets, maximum limits, sorting, and changed filters.

**Current evidence:** P01–P02 and B01–B05 cover bounded pages, offsets 0/25/50, deterministic asc/desc ordering, errors/retry, stale responses, and filter reset. Supporting indexes exist. Large-data plans and deep-page performance remain section 13. [Test report](docs/TASKS_4_5_6_TEST_REPORT.md).

**Acceptance evidence:** Use browser network tools to show that the first screen loads only one page and that navigating causes a separate request for the next offset.

### 6. Generate screens and validation from workflow and INDICATOR/VALUE metadata

At the submitted-ZIP baseline, workflow transition metadata existed but forms/status controls were hard-coded and there was no INDICATOR/VALUE model. Migration 002 and the generic renderer now implement these two operational screens; the remaining class-example confirmation is noted below.

- [ ] Confirm the exact metadata naming expected by the professor. Use literal `INDICATOR` and `VALUE` objects if that matches the class examples.
- [x] Add metadata tables that describe at least:
  - [x] screen or form key
  - [x] indicator or field key
  - [x] label
  - [x] data type
  - [x] required flag
  - [x] visible/editable roles
  - [x] minimum and maximum
  - [x] length limit
  - [x] pattern or validation rule
  - [x] display order
  - [x] active flag
  - [x] allowed values and labels
  - [x] effective dates if metadata can change over time
- [x] Seed INDICATOR/VALUE metadata for at least the booking form and one staff/admin form.
- [x] Add server endpoints that return screen metadata and value lists.
- [x] Build a reusable GUI renderer that creates labels, controls, required markers, select options, and validation messages from metadata.
- [x] Use `AppointmentStatusTransition` to generate allowed status-action buttons instead of hard-coding “Complete” and “No-show” in HTML.
- [x] Make the server validate against the same metadata. Client validation alone is not sufficient.
- [x] Test changing a metadata row, refreshing the page, and seeing the screen or validation change without editing HTML/JavaScript.
- [x] Add authorization so users receive only metadata for fields/actions they are allowed to use.

**Current evidence:** Both booking and the staff/admin status form use one renderer and server metadata validator (M01–M05, B06–B07). Literal INDICATOR/VALUE objects are implemented; class-example naming is not yet confirmed. Workflow actions are generated select options plus Save, not hard-coded status buttons. [Test report](docs/TASKS_4_5_6_TEST_REPORT.md).

**Acceptance evidence:** Change one allowed value or validation rule in metadata and show the GUI update without a code change.

### 7. Implement the required temporal audit design and query screen

The current `AppointmentHistory` is an event table containing selected previous/new fields. It does not mirror the complete `Appointment` row, does not keep a validity period, and does not satisfy the Nov. 9 temporal-history direction by itself.

**Current evidence:** `Adding-Task-7` adds one version table per mutable core table, capture triggers, `vw_TemporalAudit`, and `/audit.html`. `Role`, `AppointmentStatus`, `PaymentMethod`, and `WebSession` are excluded. Password hashes stay in `UserAccountVersion` and the screen receives `(hidden)`. Unit tests cover the audit filters. The database tests in `test/tasks7.test.js` still need to be run with `npm run setup:web` and `ALLOW_INTEGRATION_WRITES=1 npm run test:tasks7`. [Notes](TASKS_7_README.md).

- [ ] Define which tables are “core” in the FRD. The safest mutable-core list includes `UserAccount`, `Customer`, `Staff`, `Service`, `StaffService`, `StaffSchedule`, `Appointment`, `PaymentTransaction`, `Location`, and workflow metadata. If static lookup tables are excluded, document why.
- [ ] Create one history table per core table.
- [ ] Make each history table mirror the business columns of its source table.
- [ ] Add temporal and audit columns to each history table:
  - [ ] `ValidFrom`
  - [ ] `ValidTo`
  - [ ] `ChangedByUserID`
  - [ ] change type such as INSERT, UPDATE, or DELETE
  - [ ] version or request ID
- [ ] Decide how password hashes are handled in `UserAccountHistory`. Do not expose them in the audit GUI.
- [ ] Add triggers or controlled database logic that records every version automatically.
- [ ] Capture direct privileged changes too, not only changes made through one stored procedure.
- [ ] Prevent arbitrary edits/deletes of historical business values. If the temporal design closes an open version by updating `ValidTo`, allow only that controlled operation and test it.
- [ ] Preserve the original event-style history only if it still adds value; do not confuse it with the required temporal copy.
- [ ] Create a denormalized audit grid view that combines the history tables.
- [ ] Produce one grid row whenever an important attribute changes, with:
  - [ ] entity type
  - [ ] entity ID
  - [ ] change time
  - [ ] changed by
  - [ ] action
  - [ ] attribute name
  - [ ] old value
  - [ ] new value
  - [ ] validity period
- [ ] Add an audit API endpoint with filters for entity type, entity ID, date range, user, action, and attribute.
- [ ] Paginate the audit endpoint on the server.
- [ ] Build a real audit query screen rather than the current three-row static “Appointment audit preview.”
- [ ] Restrict the audit screen to authorized staff/administrators and remove sensitive values.
- [ ] Add tests for insert, update, delete, multiple-field update, direct SQL bypass attempt, pagination, and unauthorized access.

**Acceptance evidence:** Search for one appointment ID and show every version, who changed it, when it was valid, and individual important attributes that changed.

## P0: warehouse and reporting

### 8. Create a separate columnar warehouse database

- [ ] Choose and document a columnar storage technology. The existing MySQL ODS alone does not meet this requirement.
- [ ] Create a separate warehouse database or file, not merely more views in the ODS.
- [ ] Create a star schema suitable for salon reporting. Recommended starting objects:
  - [ ] `DimDate`
  - [ ] `DimLocation`
  - [ ] `DimCustomer`
  - [ ] `DimStaff`
  - [ ] `DimService`
  - [ ] `DimAppointmentStatus`
  - [ ] `FactAppointment`
  - [ ] `FactPayment`
  - [ ] ETL control tables
- [ ] Add surrogate warehouse keys and keep ODS business keys for lineage.
- [ ] Decide whether mutable dimensions require Type 2 history and document the decision.
- [ ] Include load timestamps, source system, and source update timestamps on warehouse rows.
- [ ] Add schema/build scripts for the warehouse.
- [ ] Add a verification query that proves the tables are in the selected columnar engine.

### 9. Add data needed for region and profit reporting

The original ODS had one location and no cost model, so it could not produce meaningful quarterly profit by region. Migration `004_region_and_cost.sql` adds `Location.Region`, effective-dated `ServiceCost`, and `Appointment.BookedCost`.

**Current evidence:** Northeast, Southeast, and Midwest locations are seeded with a completed visit, a partial payment, a refunded cancellation, a failed no-show charge, and a succeeded no-show fee. A later haircut cost does not change the October booked cost. `FactAppointment.CostAmount` is the write-once warehouse copy of `BookedCost` and is still empty; `FactPayment.CostAmount` stays unused so profit is not counted twice. The calculation rules are in [the Task 9 notes](TASKS_9_README.md) until the final FRD in section 19. Run `ALLOW_INTEGRATION_WRITES=1 npm run test:tasks9`.

- [x] Add or derive a `Region` attribute for locations.
- [x] Seed multiple locations across more than one region so the report comparison is visible.
- [x] Add a service cost or cost-history model that allows profit calculation.
- [x] Snapshot the applicable cost in the warehouse fact so later cost changes do not rewrite historical profit.
- [x] Define revenue, refunds, cost, and profit clearly in the Tasks 9 and 10–16 addenda linked from the README.
- [x] Decide how cancelled appointments, no-shows, failed payments, refunds, and partial payments affect revenue and profit.

### 10. Build an intraday incremental ODS-to-warehouse load

- [x] Add reliable change tracking for every extracted mutable ODS entity through the temporal version tables.
- [x] Create `EtlControl` plus source `EtlReceipt` tracking with source object, timestamp, tie-breaker ID, run, status, and row count.
- [x] Build an initial full-load process.
- [x] Build an incremental version-ID/timestamp process that is safe for late commits.
- [x] Extract only versions not acknowledged for the warehouse consumer.
- [x] Load into DuckDB `Stage`/`RawChange` before replacing dimension and fact rows.
- [x] Make the merge and receipt acknowledgement idempotent.
- [x] Advance receipts only after the warehouse transaction commits; keep `ACK_PENDING` for a retryable post-commit failure.
- [x] Record ETL run start/end time, extracted, inserted, updated, rejected, and error fields in `EtlRun`.
- [x] Preserve deletion/deactivation versions and derive current rows from successor versions.
- [x] Provide repeatable `npm run intraday` sweeps; scheduling can invoke the same command every 5–15 minutes.
- [x] Add `npm run etl:sweep` for a manual presentation sweep.
- [x] Reconcile ODS appointment/payment counts and net revenue after each run.

**Acceptance evidence:** Run the sweep, add or update an ODS appointment/payment, run the sweep again, and show that only the new delta was loaded and the watermark advanced.

### 11. Create a separate reporting database layer

- [x] Create a separate DuckDB reporting database attached read-only to the warehouse.
- [x] Add reporting tables designed for BI-style reads.
- [x] Implement quarterly revenue/profit by region, service volume, outcome rates, and staff utilization.
- [x] Make reporting reads use only the warehouse attachment, never MySQL ODS tables.
- [x] Include `npm run reporting:pull` to simulate Power BI reads.
- [x] Save representative results through the refresh output and `RefreshStatus` table.
- [x] Record the warehouse run ID and load timestamp so reporting lag is visible.

**Acceptance evidence:** After the incremental load, run a quarterly revenue/profit query by region and show that it changed based on the new ODS transaction.

## P1: data volume and performance

### 12. Generate enough dummy data

- [x] Keep the six-row seed for quick setup and add a deterministic scale seed for demonstrations.
- [x] Add `npm run seed:demo` and `npm run seed:large` with reserved-ID checks and advisory-lock protection.
- [x] Seed customers, staff, services, locations, schedules, appointments, temporal versions, and payments.
- [x] Support at least 100,000 appointments.
- [x] Spread generated data across dates, quarters, locations, regions on a clean Task 9 build, statuses, services, and staff.
- [x] Include refunds, failed payments, cancellations, no-shows, reschedules, and effective price/cost changes.
- [x] Generate qualified staff and non-overlapping active appointments; negative concurrency cases are isolated in tests.
- [x] Print seed size, progress, and elapsed seconds.
- [x] Keep small and large seed commands separate.

### 13. Produce performance evidence

- [x] Identify three heavy ODS queries and the warehouse/reporting query set.
- [x] Run MySQL 8 `EXPLAIN ANALYZE` with the 100,000-row seed.
- [x] Save rows examined, access type, selected indexes, and timing in `performance/latest.json`.
- [x] Document the repeatable invisible-index comparison procedure.
- [x] Retain/reuse workload indexes based on the captured plans.
- [x] Test a deep offset and document the cursor alternative.
- [x] Add performance instructions and evidence links to the task addendum.

## P1: open ODS feedback

### 14. Payment integrity

- [x] Add foreign keys from `PaymentTransaction` to `Appointment`, `PaymentMethod`, and `UserAccount`.
- [x] Add `CHECK (Amount > 0)`.
- [x] Add checks for valid transaction type and payment status.
- [x] Add `UNIQUE (ExternalReference)` while allowing multiple null references.
- [x] Update `sp_RecordPayment` to turn duplicate-key 1062 into a clean business error.
- [x] Test two simultaneous payment requests with the same external reference.
- [x] Payment temporal history is included in `PaymentTransactionVersion` and the audit view.

### 15. Booking concurrency and policy

- [x] Make overlap checks run after deterministic staff/customer locks and use a locking current read.
- [x] Run a two-session concurrency test for the same staff and interval.
- [x] No-Show blocks its occupied interval; the booking and verification predicates use that policy.
- [x] Disallow simultaneous customer appointments, even with different stylists, using a customer-row lock/check.
- [x] Test customer overlap and endpoint-touching appointments.
- [x] Document lunch breaks and same-day/overnight policy in the task addendum.

### 16. Complete audit and correction behavior

- [x] Core business changes are captured by source-table temporal triggers, including direct SQL changes.
- [x] Replace the misleading correction message with a real correction-note path.
- [x] Add administrator-only `sp_AddAppointmentCorrection`; it appends a correction event and never rewrites history.
- [x] Service `CurrentPrice` and appointment `BookedPrice` changes are captured and tested in the temporal audit view.

### 17. Time-zone and workflow cleanup

- [x] Make the build verify that named MySQL time zones are loaded.
- [x] Do not silently fall back to server local time when `CONVERT_TZ` fails.
- [ ] Reconcile hard-coded status-name logic with workflow metadata.
- [ ] Consider adding a metadata flag such as `BlocksSchedule` instead of treating Cancelled/No-Show differently in different routines.
- [ ] Move enforcement triggers before operational sample-data loading or load operational seed data through the controlled procedures.

### 18. Versioning and migration support

- [x] Add a `SchemaVersion` or migration-history table.
- [x] Create numbered, non-destructive migration scripts for final changes.
- [x] Add checksums and applied timestamps.
- [x] Make the build report the Git tag/commit and schema version.
- [ ] Create a final Git tag and use that exact tag for the presentation and test run.
- [x] Keep the destructive clean build for development, but provide an upgrade path that preserves production data.

## P1: final documents and tests

### 19. Functional Requirements Document

Reconciled December 15 against source baseline 4178427. The current FRD supersedes midterm scope; old PDFs remain historical. Final FR-01–FR-30 and historical MID-FR-01–MID-FR-25 are mapped in final traceability. Team acceptance remains pending.

- [ ] Replace the September midterm FRD with a final version.
- [x] Add functional requirements for the application service and authenticated sessions.
- [x] Add server-side authorization and role-tampering rejection.
- [x] Add daily dashboard metrics and drill-down behavior.
- [x] Add server-side paged grids.
- [x] Add workflow-generated controls and INDICATOR/VALUE-generated screens and validations.
- [ ] Add the temporal audit history and audit query screen.
- [x] Document temporal history and the required audit query screen (FR-30); manual audit-screen acceptance remains pending.
- [x] Add the columnar warehouse, incremental intraday load, watermarks, and reporting database.
- [x] Add quarterly revenue/profit by region and define the calculations.
- [x] Add data-volume and performance requirements.
- [x] Add acceptance criteria for both live demo flows.
- [x] Update assumptions, scope, roles, and out-of-scope statements.

### 20. Technical Design Document

The current Markdown design includes migrations 007–008, corrected scale evidence, audit-screen/API scope, and consistent final requirement IDs. T-scenarios reference related executed suites without claiming full scenario coverage. Final approval and the live rehearsal remain pending.

- [ ] Replace the October midterm TDD with a final version.
- [x] Add an architecture diagram showing `ODS -> App Service -> GUI` and `ODS -> Incremental ETL -> Columnar DW -> Reporting DB`.
- [x] Document server framework, routes, session storage, password hashing, and role middleware.
- [x] Document the metadata schema and dynamic-screen renderer.
- [ ] Document pagination request/response shapes and database queries.
- [x] Document paging limits, offsets and SQL behavior; explicit request/response examples remain to be added.
- [x] Document the temporal history-table pattern and denormalized audit view.
- [x] Document the warehouse star schema, columnar engine, ETL flow, watermark, retry, and idempotency.
- [x] Document reporting tables/views and Power BI simulation queries.
- [x] Document security boundaries and prove the client never decides its own role.
- [x] Document deployment, configuration, logs, backup, recovery, and migration/version strategy.
- [ ] Include current performance evidence.

### 21. ER diagrams

Updated December 15: [final ERD](output/pdf/Hair_Fix_Salon_Final_ERD.pdf) and [editable sources/verification](docs/erd/README.md) cover SQL baseline 4178427. Static checks cover all 32 ODS, 13 warehouse and 7 reporting tables and all 25 distinct enforced FK parent/child pairs. Pages were visually reviewed. This does not replace live application testing or final FRD/TDD approval. The old midterm diagram remains historical.

- [x] Provide a final replacement for the ODS-only ERD.
- [x] Include all final ODS changes, metadata tables, and temporal history tables.
- [x] Add separate warehouse/reporting pages showing dimensions, facts, control tables, and reporting objects.
- [x] Show keys and cardinalities consistently; distinguish logical links from enforced FKs.
- [x] Reconcile the ERD with SQL, including payment FKs added by migration 005.
- [x] Export on a light background for readability.
- [x] Include editable Python/Graphviz sources alongside the PDF.

### 22. Testing plan and evidence

- [x] Supersede the October 25 MariaDB report with a current candidate report; retain old files as historical evidence, not current results.
- [ ] Run all original 20 tests on the exact final MySQL 8 build.
- [x] Run all original 20 adapted tests on the task 17–18 candidate on MySQL 8.4.11 (20 passed). Rerun after final fixes/tag before checking the final-build item above.
- [x] Add server authentication and authorization tests.
- [x] Add role-tampering tests.
- [x] Add dashboard metric-to-drill-down reconciliation tests.
- [x] Add pagination tests.
- [x] Add metadata-driven rendering and validation tests.
- [ ] Add temporal-history and audit-screen tests.
- [x] Execute temporal-history and audit API tests; manual audit-screen walkthrough remains open.
- [x] Add initial and incremental ETL tests.
- [x] Add failed-load and control-state/receipt rollback tests, including post-commit acknowledgement retry.
- [x] Add warehouse reconciliation tests.
- [ ] Add reporting calculation tests for revenue, refunds, costs, profit, quarter, and region.
- [x] Execute independent ODS-to-report quarter/region aggregation; cross-quarter refund policy acceptance remains open.
- [x] Add large-data performance tests (December 14 populated deep page and corrected v2 scheduling quality passed).
- [x] Record actual pass/fail results, server versions, timestamps, source hashes and evidence.
- [x] Identify unexecuted checks and limitations instead of silently marking them passed.

December 12 candidate evidence: [results](docs/FINAL_TEST_RESULTS.md), [reproduction and original case definitions](docs/FINAL_TESTING_PLAN.md). No application defect is fixed merely by documenting it. Task 22 release sign-off remains open for the recorded failures and final-tag rerun.

December 14 follow-up: [all 14 groups passed](docs/FINAL_INTEGRITY_FIXES.md), including the original 20 cases and the fixes for direct writes, payment races and scale quality. The earlier failures are historical. Final-tag testing, final document reconciliation and manual rehearsal remain open.

### 23. Traceability

- [x] Assign new final-project requirement IDs (FNL-01–FNL-16; preserve FR-01–FR-25).
- [x] Map every requirement to its implementation or an explicit open gap.
- [x] Map GUI requirements to page/component and API endpoint.
- [x] Map metadata requirements to metadata tables, renderer, server validation, and tests.
- [x] Map warehouse requirements to ETL code, warehouse objects, reporting objects, and tests.
- [x] Inventory all ten mirrored history tables and map capture/protection, audit view, endpoint and screen; distinguish tested from unverified coverage.
- [x] Include actual result/evidence links, not only planned test IDs.
- [x] Record implementation/test evidence or explicit failed/partial/open status for each requirement.
- [ ] Reconcile final FRD/TDD IDs with this matrix when tasks 19–20 are published and attach final-tag rerun evidence.

Current deliverable: [Final traceability](docs/FINAL_TRACEABILITY.md). Mapping a failure does not resolve it.

## P1: repository and presentation

### 24. Repository cleanup and setup

- [ ] Push all latest work. Prof. Lau specifically said the repository does not look finished.
- [ ] Add the attached follow-up responses to the repository if the professor still expects them in the final ZIP.
- [ ] Update the root README with architecture, prerequisites, exact build order, server start, GUI URL, ETL command, reporting command, test command, and demo accounts.
- [ ] Add `.env.example` and make sure secrets, database passwords, generated logs containing secrets, and local database files that should not be submitted are ignored.
- [ ] Add one command or documented sequence to build the ODS, warehouse, reporting layer, and sample data.
- [ ] Add one command to start the application service.
- [ ] Add one command to run tests.
- [ ] Add one command to perform an incremental warehouse sweep.
- [ ] Remove temporary files and duplicate/outdated documents from the final package.
- [ ] Make sure `Hair_Fix_Salon_Full_Build.sql` is regenerated from the final component files.
- [ ] Verify a teammate can clone the repo and reproduce the system from the README.

### 25. Live presentation script

- [ ] Prepare the environment before the presentation but keep the demo actions live.
- [ ] Show the exact Git tag and software/database versions.
- [ ] Log in without choosing a role and show that the server returns the correct role.
- [ ] Attempt role tampering and show the server rejection.
- [ ] Show the live daily dashboard.
- [ ] Click a metric and show its paged drill-down records.
- [ ] Navigate to another page and show a separate offset request.
- [ ] Change metadata and show the generated GUI respond without an HTML change.
- [ ] Create or update an appointment and show the ODS change.
- [ ] Query that appointment in the temporal audit screen.
- [ ] Show the current warehouse watermark.
- [ ] Run the intraday incremental load.
- [ ] Show the new warehouse rows and advanced watermark.
- [ ] Run the reporting query that simulates Power BI.
- [ ] Show quarterly revenue and profit by region.
- [ ] Keep the live demonstration focused enough to fit the assigned time.
- [ ] Prepare screenshots and saved outputs only as backup for a technical failure, not as the main demo.

### 26. Final ZIP validation

- [ ] FRD is final and covers both parts.
- [ ] TDD is final and covers both parts.
- [x] ODS and warehouse/reporting ERDs are included.
- [x] Editable ERD source is included if available.
- [ ] Testing plan and actual results are included.
- [ ] Traceability is complete and current.
- [ ] ODS build and migrations are included.
- [ ] Application-service source is included.
- [ ] GUI source is included and configured for the real server.
- [ ] Metadata seed/build scripts are included.
- [ ] Temporal history and audit-screen implementation are included.
- [ ] Warehouse build scripts are included.
- [ ] ETL and watermark scripts are included.
- [ ] Reporting database objects and Power BI simulation queries are included.
- [ ] Data generator and meaningful dummy data are included.
- [ ] README/setup instructions are included.
- [ ] Follow-up responses are included if required.
- [ ] No secrets or real customer data are included.
- [ ] Extract the final ZIP into a clean directory and follow the README from start to finish.
- [ ] Run an integrity check on the ZIP before upload.

## Recommended work order

1. Fix server authentication and role enforcement.
2. Connect one complete ODS flow from login through dashboard/drill-down and booking/status update.
3. Implement server pagination.
4. Implement INDICATOR/VALUE metadata and metadata-generated controls.
5. Implement temporal history and the audit query screen.
6. Build the columnar warehouse and star schema.
7. Add the intraday watermark load and reporting database queries.
8. Generate realistic high-volume data and run performance tests.
9. Update the FRD, TDD, ERDs, testing plan, results, and traceability from the finished code.
10. Rehearse the exact live presentation and package a clean final ZIP.

## Completion rules

A workstream is **Verified** when:

1. Its implementation is committed and pushed to the shared repository.
2. Another team member can run it using the README.
3. Relevant positive and negative tests have actual recorded results.
4. The FRD, TDD, ERD, and traceability entries reflect the implemented behavior where applicable.
5. The evidence identifies the tested Git commit, database/software versions, and run date.

Do not use this checklist as a replacement for the required testing plan or traceability document. Keep historical reports clearly labeled, and link the current report from the root README.

For the final handoff, record:

| Item | Value |
| --- | --- |
| Final Git commit / tag | Pending |
| MySQL version | Pending |
| Columnar warehouse engine and version | Pending |
| Full test run date and results link | Pending |
| Operational demo rehearsal result | Pending |
| Intraday load and reporting rehearsal result | Pending |
| Final ZIP filename | Pending |
