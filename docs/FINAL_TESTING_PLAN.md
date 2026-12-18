# Final testing plan (task 22)

Hair Fix Salon — Robert Martinez-Olivera and Yaswanth Gosukonda
December 12, 2026

## Scope and authoritative evidence

This plan and [current results](FINAL_TEST_RESULTS.md) supersede the October MariaDB test report for the tested candidate. The old PDF/text and SQL remain historical artifacts; their zero-procedure/zero-trigger counts do not describe this build. Do not execute the old truncating SQL script on a demo or development database.

Original TC-01–TC-20 retain the intent and IDs in the TDD, section 13, pages 17–18, and the revised FRD. They are adapted in [original20.test.js](../test/original20.test.js) for the current schema and procedures. The [traceability matrix](FINAL_TRACEABILITY.md) preserves FR-01–FR-25 and adds FNL IDs for the professor's final requirements. Final FRD/TDD replacement work remains tasks 19–20, not silently completed by this plan.

## Test environment and safety

- MySQL 8.4.11, Node 22.14.0 and the locked project dependencies; separate DuckDB warehouse/reporting files.
- A disposable MySQL instance only. The review used container `hfs-tasks22-20261212` on loopback port 13320, not the team's existing database.
- Build `schema/Hair_Fix_Salon_Full_Build.sql`, then run `setup:web`, `setup:warehouse`, and `setup:etl` with private `.env` values. Run `npm ci --include=dev` when reproducing on a new machine.
- Test passwords are private fixture configuration and are not included in evidence. No real customer or payment data is used.
- Suites intentionally add fixtures; use a fresh disposable build for an acceptance run. TC-06 creates a temporary failure trigger and removes it in `finally`; if the process is killed, rebuild the disposable instance before reuse.
- Business dates are synthetic; TC-10 calculates a relative 12-hour boundary in salon time. Scale figures are measured separately from the smaller functional fixtures.
- Original tests mostly roll back their changes. Other existing suites leave fixtures. No claim is made that the combined suite is suitable for a live database or safe to run concurrently.

## Repeatable commands

After isolated setup, set `NODE_ENV=development`, `ALLOW_INTEGRATION_WRITES=1`, and `CONFIRM_TEST_DATABASE=hair_fix_salon`. The database name confirmation is an operator safeguard, not proof that a database is disposable. Independently verify host and port.

```bash
# Choose a new evidence directory on each run.
FINAL_EVIDENCE_DIR=docs/evidence/my-final-run npm run test:final

# Individual suites:
npm run test:original20
npm run test:final-warehouse

# Optional large fixture; disposable database only:
ALLOW_DEMO_WRITES=1 npm run seed:large
node --env-file=.env test/scale-evidence.js
npm run intraday
```

The final runner records each command, exit code, timestamps and source SHA-256 hashes in `run.json`, and continues to collect evidence after a failed suite. It returns nonzero if any suite fails. It refuses to overwrite a recorded `run.json`. Set `PLAYWRIGHT_CHROMIUM_EXECUTABLE` only if using an explicitly installed compatible browser instead of Playwright's default. This review used the local Chromium 1248 executable; it does not claim cross-browser coverage.

## Cases and acceptance conditions

| Group | Executable source | What must be demonstrated |
|---|---|---|
| Original 20 | `test/original20.test.js` | All original IDs below execute, with specific expected SQL errors and postconditions |
| Security/API | `test/integration.test.js` | Credential verification, trusted roles, ownership, CSRF, denied direct writes, real persistence |
| Dashboard/paging/metadata | `test/tasks456.test.js` | Metric reconciliation, bounded offset pages, role-filtered controls and server rules |
| Browser | `test/tasks456-browser.js` | Separate page requests, stale-response protection, errors/retry, responsive layout, generated fields and persisted writes |
| Temporal audit | `test/tasks7.test.js` | Mirrored versions, validity periods, actors, immutable history, filtered/paged API and secret exclusion |
| Region/cost | `test/tasks9.test.js` | Explicit regions, effective cost snapshots, historical cost preservation |
| Integrity | `test/tasks141516.test.js` | Concurrent bookings, customer/staff conflicts, payment uniqueness, protected corrections |
| Incremental ETL | `test/etl.test.js` | New version only, no-change/replay idempotency |
| Recovery/reporting | `test/final-warehouse.test.js` | Pending-delta rollback, post-commit acknowledgement recovery, ETL grants and independent ODS reconciliation |
| Direct-write protection | `test/direct-write-gaps.test.js` | Requested overlap/inactive-service rules also reject direct writes; see December 13 follow-up |
| Integrity regression | `test/final-fixes.test.js` | Direct-write concurrency, update guards, projection rollback/permissions, 30 payment races, checksum drift and repeat setup |
| Scale | `test/scale-evidence.js` | Populated deep page, no staff/customer conflicts, schedule fit and projection consistency; see December 13 follow-up |

### Original acceptance cases

| ID | Action and expected result |
|---|---|
| TC-01 | Duplicate email fails with duplicate-key error; row count unchanged |
| TC-02 | Qualified open future booking stores snapshots and Booked history |
| TC-03 | Partial overlap through booking procedure rejected; appointment/history counts unchanged |
| TC-04 | Customer cannot assign No-Show; appointment/history unchanged |
| TC-05 | Completed → Scheduled rejected; no extra history |
| TC-06 | Injected history failure rolls back appointment, event history and temporal version |
| TC-07 | Service price/duration edits do not rewrite appointment snapshots |
| TC-08 | Ordinary runtime database account cannot update/delete event history |
| TC-09 | Owned reschedule >24h preserves ID and captures old/new time |
| TC-10 | Owned reschedule <24h rejected without state/history change |
| TC-11 | Blocked interval absent from available slots and rejected by booking |
| TC-12 | Assigned staff charge stores amount, timestamp and actor |
| TC-13 | Customer payment creation rejected; direct runtime payment editing denied |
| TC-14 | Succeeded 100 charge − 20 refund = 80; failed/pending amounts excluded |
| TC-15 | Inactive service blocks controlled booking; existing history remains |
| TC-16 | Schedule query filters date/staff and sorts by start time |
| TC-17 | Reversed schedule interval rejected by CHECK |
| TC-18 | Blank phone/unsupported contact preference rejected; profile unchanged |
| TC-19 | Reschedule preserves original appointment/payment relationship |
| TC-20 | Authorized refund/charge on Cancelled/No-Show saves without changing status |

Adaptations: TC-08 exercises `hfs_web`, the current ordinary service account, rather than inventing a customer MySQL login. TC-13 combines customer actor rejection with service-account DML rejection; it does not certify a payment-entry GUI. TC-18 updates an existing profile to exercise the same constraints without creating a duplicate user/profile FK; insertion-specific behavior beyond those constraints is not claimed. TC-03/15 cover controlled procedures; GAP-01/02 separately expose the direct-insert gap. TC-16 tests date/staff ordering, not every status-filter combination. Temporal history adds protection beyond the original event-history design.

## Remaining manual/boundary acceptance

Record the tester, date, commit and evidence for each before marking it passed:

- MAN-01: [December 16 technical rehearsal](FINAL_RELEASE_REHEARSAL.md) automated staff/admin audit-screen search for a known browser-booked appointment, checked actor/old-new status/time, and denied customer audit access. Team presentation acceptance remains separate.
- MAN-02: Both teammates rehearse the two live flows from the same candidate. Use fictional service payments; do not imply a real card processor exists.
- MAN-03: Confirm refund/appointment quarter attribution against the final FRD. Current reporting is appointment-quarter based; cross-quarter accounting acceptance remains open.
- MAN-04: Reproduce setup on the presentation machine; verify timezone/DST boundaries, missing-zone failure and any production HTTPS claim separately.
- MAN-05: December 14 final-fixes verified checksum mismatch rejection and repeat setup preservation. Interrupted populated-upgrade recovery and backup restore remain unverified; do not claim those passed.
- MAN-06: Confirm all promised profile/service/staff maintenance screens and report date filters are implemented. Do not substitute prototype pages for real actions.

## Release gate

Executing the tests completes evidence collection, not release acceptance. The [December 14 follow-up](FINAL_INTEGRITY_FIXES.md) records passing checks for the payment race, corrected sample scheduling and direct-write protection. A release still needs finished final documents, manual sign-off and a rerun on the exact final tag. Failed/unexecuted requirements remain visible in the matrix. No failing probe is inverted into an expected pass.
