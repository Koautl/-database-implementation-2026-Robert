# -database-implementation-2026-Robert
Course work for Database Implementation.”

Latest verification: [December 16 merged-commit regression and linked technical rehearsal](docs/FINAL_RELEASE_REHEARSAL.md). All 14 groups passed on commit 179783f; the same browser appointment was verified in audit and warehouse reporting. Two-person presentation sign-off remains separate.
Files include work for Midterm Project by Robert Martinez-Olivera and Yaswanth Gosukonda

Final project ERD: [PDF](output/pdf/Hair_Fix_Salon_Final_ERD.pdf) | [editable sources and verification](docs/erd/README.md). Covers the ODS, temporal history, warehouse, and reporting schemas on a white background.

Current final submission documents: [FRD](docs/Hair_Fix_Salon_FRD.md), [TDD](docs/Hair_Fix_Salon_TDD.md), [testing plan](docs/FINAL_TESTING_PLAN.md), [final-ID traceability and actual evidence](docs/FINAL_TRACEABILITY.md). Midterm PDFs and earlier failed runs are historical. Final team acceptance and rehearsal remain pending.

Browser scope: booking, status/cancellation, dashboards, drill-down and audit search. Rescheduling is API/procedure-only; payment entry and correction notes use SQL procedures. The administrator Reporting guide explains `npm run intraday` and `npm run reporting:pull`; it does not display fictional or live warehouse totals.

## Final project: operational website milestone

Tasks 1–3 add a Node.js application service, authenticated sessions with server-side roles, and live MySQL dashboards using the existing frontend.

Start with [setup and handoff instructions](TASKS_1_2_3_README.md). The website must be opened through the running server; opening an HTML file directly no longer runs the application.

See [the milestone test report](docs/TASKS_1_2_3_TEST_REPORT.md) for current evidence. The older SQL report and midterm documents remain historical records and do not describe the whole final project.

## Tasks 4–6 update

Dashboard cards now open matching records, grids load 25 rows per page, and booking/status forms are generated from workflow and INDICATOR/VALUE metadata. The server validates those metadata rules too.

Existing users: run `npm ci`, `npm run setup:web`, then `npm start`. Keep your local `.env`; do not rebuild/reset the ODS. See [setup and demo notes](TASKS_4_5_6_README.md), [test evidence](docs/TASKS_4_5_6_TEST_REPORT.md), and the updated [task checklist](FINAL_PROJECT_CHECKLIST.md).

## Task 7 branch

`Adding-Task-7` adds validity-period history for the mutable salon tables and a staff/administrator audit screen. It does not replace the Tasks 4–6 branch. See [the Task 7 notes](TASKS_7_README.md). Run `npm run setup:web` again so migration `003_temporal_history.sql` is applied.

## Task 8 branch

`Adding-Task-8` adds an empty DuckDB star schema beside MySQL. It does not load salon rows or replace the Task 7 branch. See [the Task 8 notes](TASKS_8_README.md). Run `npm run setup:warehouse` to create the warehouse file and print the DuckDB catalog.

## Task 9 region and profit data

Locations now have an explicit region, services have an effective-dated cost, and each appointment stores the cost that applied at its start. Quarterly profit can differ by region. The DuckDB warehouse is still empty. See [the Task 9 notes](TASKS_9_README.md). Run `npm run setup:web` again so migration `004_region_and_cost.sql` is applied.

## Tasks 10–16: final data flow and integrity

The intraday warehouse/reporting flow, deterministic scale seed, performance evidence, payment constraints, concurrency policy, and audit correction path are documented in [TASKS_10_16_README.md](TASKS_10_16_README.md). The main commands are `npm run setup:etl`, `npm run intraday`, `npm run reporting:pull`, `npm run seed:demo`, `npm run seed:large`, `npm run test:etl`, `npm run test:integrity`, and `npm run test:performance`. Run the seed only against an isolated development ODS.

## December 13 integrity fixes

Stop the app, ETL worker, and other database writers before running `npm run setup:web`. This applies migrations 007–008 without rebuilding the ODS. Back up your database first. Do not rerun the destructive full build on a database you want to keep.

- Database triggers now reject overlapping staff/customer bookings and inactive services on inserts or booking changes. A derived `AppointmentInterval` table supports concurrent checks; the app cannot edit it. Cancellation releases the interval; no-shows still block it.
- Setup refuses changes to previously applied migration files. Restore the matching original file and put schema changes in a new migration; do not edit checksums to bypass the warning. Existing conflicting bookings also block migration 007 and need a separate, reviewed correction.
- Payment references remain unique. Concurrent duplicates return a business error rather than creating two payments. This is duplicate rejection, not an automatic replay of an earlier receipt.
- The v2 demo seed fits service lengths into working hours without overlapping bookings. It refuses legacy v1 fixtures instead of rewriting their appointments or history. Use a separate fresh demo database if you need the corrected large fixture. Run the seed before the tests, with the app stopped, to keep test-generated IDs out of its reserved range.

For the latest checks and remaining handoff work, see [integrity verification](docs/FINAL_INTEGRITY_FIXES.md). Yaswanth's [final FRD draft](docs/Hair_Fix_Salon_FRD.md), [TDD draft](docs/Hair_Fix_Salon_TDD.md), and [schema history](docs/SCHEMA_HISTORY.md) are merged. The [checklist](FINAL_PROJECT_CHECKLIST.md) records the replacement ERD and distinguishes delivered artifacts from final approval and the rehearsal still to verify.
