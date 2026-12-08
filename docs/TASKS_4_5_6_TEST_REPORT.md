# Tasks 4–6 test results and traceability

Team: Robert Martinez-Olivera and Yaswanth Gosukonda

Run date: December 7, 2026, approximately 7:29–7:30 PM ET (December 8 UTC).

Tested implementation commit: `c7350bc19f2108b75077e7c93f1b59cba8272bbe`.

Base: merged tasks 1–3 commit `5c91aead76c4e10b6a2bc99ceaea6fadecbe36b7`. Documentation and captured evidence are committed after the tested implementation; those subsequent changes do not change the running application.

Environment: Node.js 22.14.0, MySQL Community Server 8.4.11, Playwright 1.65.2 with locally installed Chromium revision 1248. Local HTTP/loopback preview, separate test ODS on port 3308. The user's original database was not reset. Test fixtures use fictional sample accounts and leave fictional business rows for inspection.

## Results

| Run | Actual result | Evidence |
| --- | --- | --- |
| Unit tests | 9 passed, 0 failed | [Unit TAP](evidence/tasks456-unit.tap) |
| Existing application integration regression | 18 passed, 0 failed | [Regression TAP](evidence/tasks456-regression.tap) |
| Tasks 4–6 MySQL integration | 10 passed, 0 failed | [New integration TAP](evidence/tasks456-integration.tap) |
| End-to-end browser checks | 8 check groups passed, 0 failed; no uncaught JS errors | [Browser output](evidence/tasks456-browser.txt) |
| Repeat setup | Two consecutive successful `npm run setup:web` runs; 0 passwords reinitialized each time | [Setup notes](../TASKS_4_5_6_README.md#set-it-up); index existence covered by M05 |
| Visual inspection | Desktop drill-down, generated form and 390-pixel mobile screenshots inspected | [No-show grid](evidence/tasks456-no-shows.png), [generated form](evidence/tasks456-metadata.png), [mobile](evidence/tasks456-mobile.png) |

The first development run found an over-broad index-name assertion: `LIKE 'idx_Web_%'` also matched the pre-existing WebSession index. The test was corrected to check all four exact new index names. The final run above passed. No failed application assertion was hidden by skipping a test.

## Fixture and reconciliation

The new API fixture date was **2100-04-28**. The separate browser fixture date was **2084-09-17**. Both started with 66 same-day appointments: 61 cancelled rows (non-blocking and intentionally sharing a start time for tie-breaker tests), plus one each scheduled, confirmed, in progress, completed, and no-show. Metadata/booking tests subsequently create additional records.

Expected money totals before mutations: charges **$145**, refunds **$30**, net revenue **$115**. Failed charges are excluded. A refund is deliberately tied to an appointment on a different date, proving the payment-date metric does not accidentally filter by appointment date.

D01 queried all 13 administrator metrics and traversed all their pages, comparing counts or signed money contributions. P01 and B01 recorded offsets **0, 25, 50**, returning **25, 25, 16** appointment rows with no duplicate IDs. The final page had `hasMore=false`. The suite also exercised a 100-row limit, empty page beyond the end, ascending/descending order, invalid bounds/sorts, and unknown metrics.

## Requirement mapping

These IDs cover this milestone only; they are not a replacement for the whole-project FRD/TDD traceability.

| Requirement | Implementation and data | Verification | Actual result |
| --- | --- | --- | --- |
| WEB-12: every metric has matching record drill-down | `server/drilldown.js`, `server/dashboard.js`, `GET /dashboard/drilldown`, `assets/dashboard.js`; Appointment, PaymentTransaction, Staff, schedules | D01–D02, B02 | Pass |
| WEB-13: drill-down role, date, location scope | Shared `appointmentScope`, `locationContext`; authenticated route and fixed metric allowlist | D03, P02, existing security regression | Pass |
| WEB-14: bounded stable SQL pages | `getDrilldown`, existing `getAppointments`; `LIMIT/OFFSET`, deterministic IDs, `setup-web.js` indexes | P01–P02, M05, B01 | Pass |
| WEB-15: usable paging/filter/error states | `assets/dashboard.js`, Next/Previous, filter summary, Retry, sequence guard | B01–B05; duplicate clicks, stale response, empty/error/retry, mobile | Pass |
| WEB-16: persisted screen/field/value metadata | Migration 002: ScreenDefinition, INDICATOR, VALUE; runtime SELECT-only grants | M01, M03, M05 | Pass |
| WEB-17: reusable generated forms | `assets/metadata-form.js`, `assets/booking.js`, status dialog; metadata endpoints | B06–B07 | Pass |
| WEB-18: validation uses current metadata on server | `server/metadata.js`, booking/status POST/PATCH handlers; required, type, bounds, length, pattern, editable state, options/effective period | M02–M03, unit metadata tests | Pass |
| WEB-19: role/state-specific workflow controls | AppointmentStatusTransition intersected with VALUE, owned appointment checks, `RequiresReason`, status procedure | M04, B07, original status regression | Pass |

API integration IDs and browser group IDs are embedded in test names/logs. See `test/tasks456.test.js`, `test/tasks456-browser.js`, and `test/tasks456-fixture.js` for reproducible definitions. Tests temporarily modify metadata and restore it using `finally`; run the suites sequentially on a disposable database.

## Not claimed by this report

- Full original 20-case SQL rerun or fixes to legacy payment/concurrency issues.
- 100,000-row performance testing, production query plans, or a throughput guarantee.
- Temporal history/audit query screen, warehouse, intraday ETL, reporting database or BI query flow.
- Final FRD/TDD/ERD completion or teammate reproduction from a clean clone.
- Professor confirmation of exact metadata names from class. Literal INDICATOR/VALUE objects are implemented.
- All possible future forms generated automatically. Two operational forms share the renderer; adding a new stored business field still needs schema/handler work.
- Production HTTPS deployment verification. Existing HTTPS/session configuration tests pass; browser tests used local HTTP.

The base stored procedures retain their business policies, including cancellation timing and mandatory cancellation/no-show reasons. Metadata controls available screen fields and choices, but cannot bypass those procedures. Cards and drill-downs are separate HTTP snapshots and may briefly differ during concurrent writes; a grid's own page and total share a snapshot.
