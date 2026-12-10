# Tasks 10–16 implementation notes

This addendum is the implementation record for the intraday warehouse, reporting, scale data, performance evidence, payment integrity, booking concurrency, and audit corrections.

## Presentation flow

1. Run `npm run setup:warehouse` once.
2. Run `npm run setup:etl` with a separate ETL password. The `hfs_etl` account can read the temporal source rows and write only receipt acknowledgements.
3. Run `ALLOW_DEMO_WRITES=1 npm run seed:demo` for a quick demo, or `ALLOW_DEMO_WRITES=1 npm run seed:large` for the 100,000-row performance dataset. Run these only on an isolated ODS.
4. Run `npm run intraday`. It performs one warehouse sweep followed by a reporting refresh.
5. Run `npm run reporting:pull`. These queries read the reporting DuckDB file; the reporting database attaches the warehouse read-only and never reads MySQL.
6. In the presentation, update one non-final appointment or record one payment, run `npm run intraday` again, and show the extracted delta, `EtlControl`, `EtlRun`, `RefreshStatus`, and changed quarterly result.

## Task 10: incremental ETL

Temporal version tables provide an immutable source change stream, including inserts, updates, deletes, deactivations, payment rows, and price changes. The loader uses a stable `VersionID` tie-breaker and records the timestamp from each source version. `EtlReceipt` is acknowledged only after DuckDB commits; a repeated run therefore does not duplicate facts. A lock prevents two sweeps from running together. A post-commit failure is recorded as `ACK_PENDING` and is safe to replay.

## Task 11: warehouse and reporting

`warehouse/hair_fix_warehouse.duckdb` is the columnar warehouse. `reporting/hair_fix_reporting.duckdb` is a separate BI-facing database. `reporting/power-bi-pull.sql` returns quarterly revenue, recognized cost, profit, service volume, outcome rates, staff utilization, and refresh lag. Revenue uses successful charges less successful refunds. Cost is recognized only for completed appointments using the booked cost snapshot.

## Task 12: deterministic volume

`seed-scale.js` reserves and validates its ID ranges, uses an advisory lock, batches inserts, prints progress/time, and creates qualified staff schedules without active overlaps. The large mode targets 100,000 appointments and includes realistic outcomes, refunds, failed payments, reschedules, and a service-cost change.

## Task 13: performance

`npm run test:performance` saves MySQL 8 `EXPLAIN ANALYZE` and JSON plans to `performance/latest.json` for daily appointment aggregation, payment revenue, and a deep offset page. `performance/queries.sql` contains copyable statements. The deep offset is evidence; a production cursor should use `(StartDateTime, AppointmentID)`.

## Tasks 14–16: integrity, locking, and audit

Payment FKs/checks and a nullable-safe unique external reference prevent invalid or duplicated payments. Booking locks the customer and staff rows in deterministic order, then checks overlaps using a locking current read. No-Show occupies its interval; cancelled rows do not; touching endpoints are allowed; customer overlaps are rejected. Temporal triggers capture service-price and booked-price changes. Only administrators may append a correction note through `sp_AddAppointmentCorrection`; history rows remain immutable.

## Verification

- `npm test`: unit suite passed.
- `npm run setup:warehouse`: all nine DuckDB tables created.
- `test/tasks141516.test.js`: payment constraints, two-session booking conflict, endpoint/No-Show/customer policy, duplicate payment idempotency, correction restrictions, and price auditing passed.
- `test/etl.test.js`: full/replay/delta/replay ETL behavior passed on the isolated 100,000-row ODS.
- Existing authentication, dashboard, metadata, temporal, region, and cost suites passed on MySQL 8.4.11. The detailed task 7–9 review is in `TASKS_7_8_9_REVIEW.md`.

Do not commit `.env`, passwords, DuckDB runtime files, or a production database dump.
