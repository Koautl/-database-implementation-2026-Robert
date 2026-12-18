# Final merged-version verification and technical rehearsal

December 16, 2026. Robert Martinez-Olivera and Yaswanth Gosukonda.

## Tested version

Cleanup PR #10 was merged after ERD PR #9. The tested application commit is **179783ff2471beecde376be79ab412cbf233609d**. A clean detached checkout was used; the runner records `dirty: false`. No application, SQL, or migration fixes were needed during this run.

Environment: isolated MySQL 8.4.11 container on a loopback-only port, Node 22.14.0, DuckDB 2.0.1, and headless Chromium. Existing personal/presentation databases were not used. The fresh base build and migrations 001–008 completed. Local setup initially refused inherited production mode for HTTP; using the documented `NODE_ENV=development` resolved that configuration issue.

## Results

All **14 regression groups passed** from 13:59:07 to 13:59:29 UTC. [Raw run manifest and source hashes](evidence/final-release-20261216/run.json) record the exact revision, commands, timings and exit codes. The original `log` paths in that manifest refer to the execution checkout's `test-artifacts/final-release/`; the published files with the same basenames are in [this evidence folder](evidence/final-release-20261216/).

| Group | Evidence | Result |
| --- | --- | --- |
| Adapted original 20 cases | [original20](evidence/final-release-20261216/original20.log) | Passed |
| Unit checks | [unit](evidence/final-release-20261216/unit.log) | Passed |
| Authentication, ownership, operational API | [integration](evidence/final-release-20261216/integration.log) | Passed |
| Dashboard, paging, metadata | [tasks456](evidence/final-release-20261216/tasks456.log) | Passed |
| Temporal audit API/database | [audit](evidence/final-release-20261216/audit.log) | Passed |
| Region/cost snapshots | [region-cost](evidence/final-release-20261216/region-cost.log) | Passed |
| Integrity/concurrency/corrections | [integrity](evidence/final-release-20261216/integrity.log) | Passed |
| Browser B01–B08 | [browser](evidence/final-release-20261216/browser.log) | Passed |
| Intraday initial flow | [intraday](evidence/final-release-20261216/intraday.log) | Passed |
| Incremental ETL | [etl](evidence/final-release-20261216/etl.log) | Passed |
| Warehouse recovery/permissions/reconciliation | [warehouse-final](evidence/final-release-20261216/warehouse-final.log) | Passed |
| Reporting query pull | [reporting](evidence/final-release-20261216/reporting.log) | Passed |
| Direct SQL guards | [direct-write-gaps](evidence/final-release-20261216/direct-write-gaps.log) | Passed |
| Final integrity/migration regressions | [final-fixes](evidence/final-release-20261216/final-fixes.log) | Passed |
| Additional document checks | [handoff-docs](evidence/final-release-20261216/handoff-docs.log) | 3 passed |

## Linked rehearsal: both flows on the same appointment

[Rehearsal log](evidence/final-release-20261216/rehearsal.log), [structured assertions](evidence/final-release-20261216/rehearsal.json), and [actual reporting query output](evidence/final-release-20261216/rehearsal-reporting-pull.log).

1. Browser login, paged dashboard drill-down and metadata change checks ran against the actual application and MySQL.
2. Customer Alex Morgan booked appointment **315**, dated **2105-08-28**, through the generated booking form. The future date is an isolated test fixture, not a real salon reservation.
3. The customer found it through the dashboard and cancelled it with a reason through the browser.
4. Administrator and staff separately searched that appointment on the audit screen. The recorded change was **Scheduled → Cancelled**, by **Alex Morgan**, at **2026-12-16 14:01:00.683213 UTC**. The actor ID was checked against the underlying version. Customer audit access returned **403**. [Admin screenshot](evidence/final-release-20261216/audit-admin.png), [staff screenshot](evidence/final-release-20261216/audit-staff.png).
5. A fictional **$7 charge** was recorded using `sp_RecordPayment`. This is a SQL operation, not a payment-entry browser screen. A cancelled visit has zero recognized service cost under the current accounting policy.
6. With the reporting window explicitly set to the fixture date, the incremental sweep extracted **3 versions**. Regional report revenue rose **$125 → $132**, recognized cost stayed **$22**, profit rose **$103 → $110**, and appointments rose **66 → 67**. The report contained appointment 315 as Cancelled with $7 revenue and $0 recognized cost.
7. A repeat sweep extracted/inserted **0 versions** and left report totals unchanged. The reporting-pull command read the separate reporting database.

The first rehearsal attempt incorrectly filtered the audit's human-readable attribute as `StatusID`; the view exposes `Status`. The [failed harness attempt](evidence/final-release-20261216/rehearsal-first-attempt.log) is retained. Only the rehearsal filter/assertion was corrected; application code was unchanged.

## Reproduce safely

Use a fresh isolated MySQL 8 test installation with named time zones, not the presentation or production database. Follow the existing build/setup instructions and configure private local `.env` credentials. Then, from the repository root:

```sh
NODE_ENV=development ALLOW_INTEGRATION_WRITES=1 CONFIRM_TEST_DATABASE=hair_fix_salon FINAL_EVIDENCE_DIR=test-artifacts/your-new-run npm run test:final
node test/handoff-docs.test.js
NODE_ENV=development ALLOW_INTEGRATION_WRITES=1 CONFIRM_TEST_DATABASE=hair_fix_salon node --env-file=.env test/final-rehearsal.mjs
```

Set `PLAYWRIGHT_CHROMIUM_EXECUTABLE` if using an installed Chromium. The rehearsal adds fictional fixtures and refreshes warehouse/reporting data. It chooses an unused future date and sets its reporting window in-process. Its artifacts use `test-artifacts/final-release/`; preserve prior artifacts before repeating it. The published harness adds an explicit database confirmation and output-directory creation around the exercised flow. Application source remains the tested commit above.

## Remaining limits

- This is an automated technical rehearsal, **not Robert and Yaswanth's two-person presentation sign-off**. Both teammates should still practice the clicks and explanation.
- This final regression used the base seed plus test fixtures. The 100,000-appointment/524,851-combined-row scale evidence remains the December 14 run; the large seed was not rerun here.
- Cross-quarter refund acceptance, unattended ETL scheduling, backup restore, interrupted populated upgrades and production HTTPS deployment are not newly certified.
- Registration, full maintenance screens and browser payment/reschedule entry were not added by this work.
- Test execution regenerated the tracked sample reporting JSON locally; that runtime output was not substituted for application source or committed as a source change.
- This evidence is published after the tested merge. It does not claim that subsequent application changes have been tested.
