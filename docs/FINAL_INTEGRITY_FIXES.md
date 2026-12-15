# December 13–14 integrity follow-up

Hair Fix Salon — Robert Martinez-Olivera and Yaswanth Gosukonda

This follows the December 12 audit. It does not replace the teammate's final FRD, TDD, ERD or presentation work.

## What changed

1. Migration 007 adds database-level insert/update guards for staff and customer overlaps and inactive services. Touching endpoints are allowed; cancelled appointments release their interval; no-shows keep it. The derived `AppointmentInterval` table is updated in the same transaction as each appointment. MySQL does not allow a trigger to lock its own triggering table, so the guards lock customer/staff rows and read this separate indexed projection. The runtime account has no permission to edit it.
2. The v2 seed gives long services sufficient time and keeps appointments inside the morning/afternoon availability blocks. Existing v1 data is rejected, not overwritten. The scale check examines both staff and customer conflicts using the maximum prior end time, not only the immediately previous appointment. It also checks schedule fit and projection consistency.
3. Setup validates every applied migration checksum before running pending scripts. Changed or unknown applied migrations stop setup. A named lock prevents two setup processes from running together. Previously applied files 001–006 are unchanged.
4. Migration 008 locks the payment's appointment for update and removes the pre-insert reference existence check that caused a gap-lock race. The unique reference constraint decides the winner, and the duplicate-key handler produces a business error. A separate deadlock handler preserves a genuine InnoDB deadlock error instead of masking it with a missing-savepoint error. This does not claim all possible database deadlocks are eliminated.
5. The performance script now measures a populated deep page and records its actual returned-row count.

## Safe setup

- Back up the ODS and stop all writers, including the app and ETL worker. Run `npm ci` and `npm run setup:web` with the normal setup account. This applies migrations 007–008; do not rerun the destructive full build on existing data.
- If setup reports existing overlaps, stop and review those rows. Do not delete real bookings/history to make the check pass. An old disposable v1 fixture can instead be replaced in a separate fresh demo database.
- If setup reports a checksum mismatch, recover the original applied migration from its matching release and use a new numbered migration for changes. Do not replace the recorded checksum.
- Generate the large fixture only on a fresh isolated demo ODS, before running tests or opening the app. Use `ALLOW_DEMO_WRITES=1 npm run seed:large`. Repeat with the app stopped to verify that it adds zero appointments.
- Run `ALLOW_INTEGRATION_WRITES=1 CONFIRM_TEST_DATABASE=hair_fix_salon FINAL_EVIDENCE_DIR=docs/evidence/your-new-run npm run test:final` only on an isolated test database. If needed, set `PLAYWRIGHT_CHROMIUM_EXECUTABLE` to an installed compatible Chromium executable.
- Run the scale checks with `CONFIRM_TEST_DATABASE=hair_fix_salon SCALE_EVIDENCE_FILE=docs/evidence/your-new-run/scale.json node --env-file=.env test/scale-evidence.js`.

## Verification

Verified December 14, 2026 (US/Eastern), on an isolated MySQL 8.4.11 container with Node 22.14.0, DuckDB 2.0.1 and installed Chromium. The run started at 01:20 UTC December 15 and finished at 01:25 UTC. Baseline was `40bc286` with the uncommitted fixes; this is not a final tagged-release run.

| Check | Actual result | Evidence |
| --- | --- | --- |
| Full sequential regression | All 14 groups passed, including all 20 adapted original cases, browser, audit, ETL and warehouse recovery/reporting | [Run manifest and source hashes](evidence/final-integrity-20261214/run.json) |
| Direct SQL overlap/inactive-service rejection | Both probes passed | [Direct-write log](evidence/final-integrity-20261214/direct-write-gaps.log) |
| Current-read concurrency, direct updates, rollback, runtime projection permissions | Passed | [Fix regression](evidence/final-integrity-20261214/final-fixes.log) |
| Simultaneous receipt references | 30 rounds passed, alternating same/different appointment targets; one payment/version and one duplicate business error per round | [Fix regression](evidence/final-integrity-20261214/final-fixes.log) |
| Changed migration checksum | Setup refused the mismatch without replacing the payment procedure | [Fix regression](evidence/final-integrity-20261214/final-fixes.log) |
| Repeat setup | Passed; appointment/payment/version counts and initialized password hashes preserved | [Fix regression](evidence/final-integrity-20261214/final-fixes.log) |
| Corrected large seed | 100,000 appointments created in 467.08 seconds; prepare before the presentation | [Seed log](evidence/final-integrity-20261214/seed.log) |
| Repeat seed | Zero appointments added; version/payment totals unchanged | [Repeat log](evidence/final-integrity-20261214/seed-repeat.log) |
| Large-data quality | Zero staff conflicts, customer conflicts, seeded schedule violations and interval-projection mismatches | [Scale result](evidence/final-integrity-20261214/scale.json) |
| Populated deep page | 100 rows at offset 33,140; approximately 13.9 ms for this local SQL query | [Scale result and plan](evidence/final-integrity-20261214/scale.json) |
| Browser | B01–B08 passed, including generated booking and cancellation persisted to MySQL | [Browser log](evidence/final-integrity-20261214/browser.log) |
| Intraday and recovery | Initial load reconciled 100,158 appointments and 111,328 payments including test fixtures; incremental, rollback and post-commit retry checks passed | [Load](evidence/final-integrity-20261214/intraday.log), [recovery](evidence/final-integrity-20261214/warehouse-final.log) |

Before the functional tests, the five measured appointment/payment/history tables contained **524,851 rows in total**, not 524,851 distinct appointments. Schema inspection found migrations 001–008, 32 base tables, 8 views, 15 procedures, 6 functions and 69 triggers.

The separately executed performance script also returned 100 rows at its dynamically chosen offset, and [performance/latest.json](../performance/latest.json) parses as valid JSON. Its trailing-newline serialization was corrected after the consolidated runner captured source hashes; that script was then executed separately. The application and migration code were unchanged during the regression run. Documentation was reconciled afterward. Earlier failed attempts remain historical, not passing release evidence.

## Handoff limitations

- These are local MySQL 8.4 / Chromium checks, not a production deployment or a guarantee against every possible race.
- Do not present the old December 12 direct-write/scale failures as current results without this follow-up; likewise do not erase that historical evidence.
- The teammate's final FRD/TDD drafts and schema history are now merged in `40bc286` (PR #7). Their final review, replacement ERD and complete presentation rehearsal remain to verify. The TDD explicitly says its ERD is still the historical midterm drawing. Reconcile the drafts with migration 007's derived interval table and migration 008's payment behavior. The new FRD also reuses FR IDs differently from the midterm, so a final-ID crosswalk is still needed.
- After merging all final work, run the suites again against the exact final commit and rehearse both live flows. The testing checklist is not final release approval.
