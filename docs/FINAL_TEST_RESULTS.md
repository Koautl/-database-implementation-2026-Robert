# Final-project test results: candidate review

December 13 update: see [integrity fixes and verification](FINAL_INTEGRITY_FIXES.md) for the follow-up code changes and rerun. The December 12 results below are preserved as historical evidence, not silently changed to passing results.

Hair Fix Salon — Robert Martinez-Olivera and Yaswanth Gosukonda
Executed December 12, 2026. This is candidate evidence, not approval of the final release.

## Outcome

**All 20 adapted original acceptance cases executed and passed.** The operational API, metadata, pagination, browser, temporal-audit, region/cost and warehouse recovery suites also passed in the consolidated run. Two direct-write protection probes failed, sample-data conflicts remain, and a duplicate-payment concurrency check failed intermittently in an earlier run. The release is therefore **not all green**.

This report supersedes `Hair_Fix_Salon_SQL_Test_Report.pdf` and `Hair_Fix_Salon_SQL_Test_Results.txt` for this candidate. Those files retain their historical results and are not current acceptance evidence. The old SQL test file truncates tables and must not be run on the presentation database.

## Provenance and environment

- Application baseline: `7ef2f218674d62d069a40995d858b648691f33bf` (`feature/tasks-17-18`). Task 22/23 adds tests, a runner, documents and checklist changes; it does not fix application/schema defects.
- MySQL **8.4.11**, Node **22.14.0**, DuckDB **2.0.1**; isolated container and local warehouse/reporting files.
- Functional run began `2026-12-12T17:31:28.482Z`; exact end time and per-suite exits are in [run.json](evidence/tasks-22-23/run-20261212/run.json).
- The checkout was intentionally dirty with the added tests. `run.json` records the baseline and source SHA-256 hashes; do not call this a clean tagged-release run. Documentation added afterward explains the evidence rather than changing tested application code.
- Browser tests used an explicit installed Chromium executable override. No claim is made about other browsers, a public HTTPS deployment, or production infrastructure.
- [Actual schema inventory](evidence/tasks-22-23/schema-inventory.txt): **31 base tables, 8 views, 14 procedures, 6 functions and 64 triggers**, with migrations 001–006 recorded. These replace the old report's zero-procedure/zero-trigger description. Counts include final infrastructure and ETL receipt tracking.

## Executed results

| Group | Actual result | Evidence |
|---|---|---|
| Original TC-01–TC-20 | 20 passed, 0 failed | [Original cases](evidence/tasks-22-23/run-20261212/original20.log) |
| Unit tests | 10 passed | [Unit](evidence/tasks-22-23/run-20261212/unit.log) |
| Authentication/operational integration | 18 passed | [Integration](evidence/tasks-22-23/run-20261212/integration.log) |
| Dashboard/paging/metadata | 10 passed | [Tasks 4–6](evidence/tasks-22-23/run-20261212/tasks456.log) |
| Temporal audit API/database | 4 passed | [Audit](evidence/tasks-22-23/run-20261212/audit.log) |
| Region/cost snapshots | 6 passed | [Region/cost](evidence/tasks-22-23/run-20261212/region-cost.log) |
| Integrity/concurrency/corrections | Consolidated run: 7 child tests passed (TAP reports 8 including parent); earlier race failure remains open | [Consolidated](evidence/tasks-22-23/run-20261212/integrity.log), [earlier failure](evidence/tasks-22-23/test-integrity.log) |
| Browser | B01–B08 passed | [Browser](evidence/tasks-22-23/run-20261212/browser.log) |
| Initial intraday flow | Load and reporting refresh succeeded | [Intraday](evidence/tasks-22-23/run-20261212/intraday.log) |
| Existing incremental ETL suite | 1 passed | [ETL](evidence/tasks-22-23/run-20261212/etl.log) |
| New recovery/permissions/reporting cases | 4 passed | [Warehouse final](evidence/tasks-22-23/run-20261212/warehouse-final.log) |
| Reporting pull | Executed successfully | [Reporting](evidence/tasks-22-23/run-20261212/reporting.log) |
| GAP-01 direct overlapping insert | **FAIL:** prohibited insert accepted; rolled back | [Direct-write probes](evidence/tasks-22-23/run-20261212/direct-write-gaps.log) |
| GAP-02 direct inactive-service insert | **FAIL:** prohibited insert accepted; rolled back | [Direct-write probes](evidence/tasks-22-23/run-20261212/direct-write-gaps.log) |
| Scale: populated deep page | 100 rows returned at offset 33,432 | [Scale JSON](evidence/tasks-22-23/scale.json) |
| Scale: scheduling quality | **FAIL:** 6,621 adjacent non-cancelled seed overlaps | [Scale JSON](evidence/tasks-22-23/scale.json) |
| Scale warehouse reconciliation | Success: 100,305 appointments, 111,342 payments, net revenue 5,654,043 | [Scale intraday](evidence/tasks-22-23/scale-intraday.log) |

The original case definitions and adaptation limits are in [the testing plan](FINAL_TESTING_PLAN.md). Passing these selected cases does not prove every FRD requirement or every UI screen is implemented.

## New warehouse checks

- **WH-REC-01:** With a pending appointment version, an injected pre-commit failure preserves raw row count, control state and source receipt count. A retry loads exactly one version, and a repeat loads zero.
- **WH-REC-02:** A post-commit/pre-acknowledgement failure leaves the warehouse version committed but the source receipt absent. Retry rereads one version without another insertion, acknowledges it, and the following run reads zero.
- **WH-SEC-01:** The ETL account cannot update appointments or execute the payment writer.
- **WH-RPT-01:** Reporting quarter/region revenue, recognized cost, profit and appointment counts match an independent MySQL aggregation. A reporting freshness record exists.

The accounting oracle implements the current appointment-quarter convention and costs recognized for Completed appointments. It does not resolve whether that convention is the team's desired final accounting policy. A refund crossing quarters and final-FRD sign-off remain open.

## Scale evidence and interpretation

The published `seed:large` command generated 100,000 appointments. At the measurement checkpoint:

| Table | Rows |
|---|---:|
| Appointment | 100,305 |
| AppointmentHistory | 100,553 |
| AppointmentVersion | 101,375 |
| PaymentTransaction | 111,342 |
| PaymentTransactionVersion | 111,342 |
| Combined | 524,917 |

These counts include test fixtures and history versions, not 524,917 distinct appointments. Location 1 had 33,632 appointments; the new read-only scale probe chose offset 33,432 and returned a real 100-row page in approximately 5.3 ms on this local test instance. EXPLAIN ANALYZE recorded the supporting covering-index lookup. This is one local query measurement, not a production latency guarantee or end-to-end browser benchmark.

The old `scripts/performance.js` still uses offset 90,000 and was not silently changed. The new measurement supplements that evidence. The 6,621 adjacent conflicts remain a real sample-data defect and mean the scale probe returns nonzero even though its page test passes. Generation and loading logs are [seed](evidence/tasks-22-23/scale-seed.log) and [intraday](evidence/tasks-22-23/scale-intraday.log).

## Open findings and release decisions

| Finding | Evidence / required action |
|---|---|
| Direct writes bypass overlap/inactive-service policy | GAP-01/02. Implement the requested protection or obtain explicit acceptance of a different enforcement boundary. Controlled procedures and runtime DML denial passing do not remove this gap. |
| Intermittent duplicate-payment race outcome | Earlier integrity run returned SQLSTATE `40001` instead of expected `45000`. Rerun passed without changing the application. Determine and document retry/error semantics; do not claim the race is fixed. The failed run stops before its final count assertions, so that log alone does not prove the persisted count. |
| Invalid sample scheduling | Fix generator and rerun data-quality checks and warehouse reconciliation. |
| Migration checksum drift | Prior source review identified old changed migrations being replayed while newer ones are skipped. No populated upgrade/drift regression was added in this task; remains OPEN. |
| Missing final documents / UI promises | Final FRD/TDD/ERDs and several maintenance/reporting UI promises require team reconciliation. See individual matrix rows. |
| Manual acceptance | Audit-screen journey, teammate rehearsal, production HTTPS, full timezone/DST boundary testing, backup restore and unattended ETL schedule are not marked passed. |

## Handoff

Tasks 22–23 now have executable cases, a repeatable runner, current evidence and explicit requirement mapping. The checklist must distinguish this deliverable work from final release sign-off. After application fixes and task 19–21 updates, rerun from the agreed final tag and publish a new evidence directory rather than overwriting this record.
