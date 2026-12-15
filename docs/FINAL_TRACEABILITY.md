# Final requirement traceability (task 23)

December 12, 2026 — Hair Fix Salon

## Meaning and source

FR-01–FR-25 are the IDs from `MidtermDocs/Hair_Fix_Salon_FRD_Revised.pdf`, not renumbered replacements. FNL-01–FNL-16 below are new final-project IDs derived from the professor's two-flow, metadata, paging, audit, data-volume and deliverable requirements. Adopt these IDs in the final FRD/TDD when tasks 19–20 are published, or reconcile them explicitly if the teammate already assigned IDs.

**PASS** means the named scope has passing execution evidence. **PARTIAL** means supporting tests passed but some promised behavior is not covered or implemented. **FAIL** means an observed acceptance check failed. **OPEN** means no completed verification. Presence of an object alone is not a pass.

The original execution links point into [the December 12 run](evidence/tasks-22-23/run-20261212/run.json). The [December 13 integrity follow-up](FINAL_INTEGRITY_FIXES.md) records the newer direct-write, scale-quality, payment-race and migration checks. Nothing here certifies the later final release until rerun.

## Original FRD

| ID | Requirement | Implementation / interface | Verification and actual status |
|---|---|---|---|
| FR-01 | Unique account identity, hash, role and timestamps | `UserAccount`, `Role`; `server/auth.js`, `server/security.js`, migration 001 | **PARTIAL:** TC-01 and login tests pass; full registration workflow not verified |
| FR-02 | Active authenticated role permissions | `WebSession`, `sp_ResolveActor`; auth middleware; `/api/v1/auth/*` | **PASS tested roles:** [integration](evidence/tasks-22-23/run-20261212/integration.log), including forged role/session/ownership |
| FR-03 | Own profile update, phone/contact validation | `Customer`, `UserAccount` CHECKs; `sp_UpdateMyProfile` | **PARTIAL:** TC-18 passes constraints; profile GUI/API update not certified |
| FR-04 | Maintain staff and qualifications | `Staff`, `StaffService`; administrator grants | **OPEN full maintenance:** qualification supports booking tests; no complete admin maintenance test |
| FR-05 | Maintain services | `Service`, `ServiceCostHistory`; grants, cost triggers | **PARTIAL:** TC-07/15 and region-cost pass; full maintenance GUI not certified |
| FR-06 | Recurring/date availability; blocked precedence | `StaffSchedule`, `sp_SaveStaffSchedule`, availability function; `/api/v1/availability` | **PARTIAL:** TC-11/17 pass; all conflicting schedule policies not covered |
| FR-07 | Eligible non-overlapping available slots | `StaffSchedule`, `StaffService`, `Appointment`; `sp_GetAvailableSlots`; booking page/API | **PASS tested slots:** TC-02/03/11, integration booking |
| FR-08 | Active qualified future booking with snapshots/history | `sp_BookAppointment` (migration 005), `Appointment`, `AppointmentHistory`, `AppointmentVersion`; POST appointments | **PASS tested booking:** TC-02/06, integration, browser; all inactive combinations still need coverage |
| FR-09 | Controlled booking/reschedule rejects overlap | locking reads in migration 005; migration 007 trigger guards and interval indexes | **PASS tested procedure/direct-write concurrency:** December 14 integrity and final-fixes logs |
| FR-10 | Own eligible cancellation/reschedule ≥24h | reschedule/cancel procedures; PATCH status/reschedule; event history | **PARTIAL:** TC-09/10/19 and browser cancellation pass; complete reschedule GUI journey not certified |
| FR-11 | Authorized status transitions and history | `AppointmentStatusTransition`, status procedures; generated controls | **PASS tested scope:** TC-04/05, integration, M04 |
| FR-12 | Assigned staff/admin-only No-Show with reason | status procedure/role check; metadata reason validation | **PASS tested scope:** TC-04, M04, integration staff actor |
| FR-13 | Valid multiple payment records including final statuses | `PaymentTransaction`, FKs/CHECKs, `sp_RecordPayment` | **PARTIAL:** TC-12/14/20 pass; duplicate concurrency intermittently returns deadlock, payment GUI not certified |
| FR-14 | Customer own, staff assigned, admin all reads | scoped server queries, `sp_GetMyAppointments`; dashboards/grids | **PARTIAL:** integration/D03 pass; full customer transaction-history interface not certified |
| FR-15 | Administrator maintenance preserving history | operational tables, restricted procedures/grants, temporal triggers | **PARTIAL:** audit preservation tests pass; complete maintenance interface not verified |
| FR-16 | Filtered ordered daily schedule | `vw_DailySchedule`, `sp_GetStaffSchedule`, appointment paging | **PARTIAL:** TC-16/date/staff ordering passes; all status-filter combinations not tested |
| FR-17 | Operational reports with selected dates | seven views in `schema/views.sql`; `server/dashboard.js`; reporting layer | **PARTIAL:** TC-14/16, D01 and quarterly reconciliation pass; seven full report interfaces not certified; old reports.html is not live reporting evidence |
| FR-18 | Immutable booked price/duration snapshots | appointment snapshot fields, booking procedure | **PASS:** TC-07, TC-02 |
| FR-19 | Reject invalid transitions | transition metadata/status procedures/final-state trigger | **PASS:** TC-05, M04 |
| FR-20 | Atomic booking/rescheduling/history | procedure transaction/savepoint handlers; temporal capture | **PARTIAL:** TC-06 proves booking rollback; injected reschedule history failure not separately tested |
| FR-21 | Cancellation/No-Show reason | status procedure and metadata field rules | **PASS tested scope:** M04, browser cancellation |
| FR-22 | Valid schedules and conflict policy | schedule CHECKs and save procedure | **PARTIAL:** TC-17 passes invalid range; all conflicting schedule policies not tested |
| FR-23 | Inactive services/staff/location block new bookings | active flags checked by booking routine | **PARTIAL:** TC-15 proves service procedure check; inactive staff/location combinations not independently tested; direct insert gap remains |
| FR-24 | Append-only appointment event history | event-history triggers, grants; temporal versions supplement it | **PASS tested scope:** TC-08 and correction/audit suites |
| FR-25 | Authorized payment writers; customer read-only | `sp_RecordPayment`, limited runtime grants and scoped reads | **PARTIAL:** TC-12/13 pass write rejection; full customer payment-history interface not certified |

TC evidence: [original20.log](evidence/tasks-22-23/run-20261212/original20.log). Additional groups: [metadata/paging](evidence/tasks-22-23/run-20261212/tasks456.log), [browser](evidence/tasks-22-23/run-20261212/browser.log), [integrity](evidence/tasks-22-23/run-20261212/integrity.log), [region/cost](evidence/tasks-22-23/run-20261212/region-cost.log).

## Final-project additions and professor feedback

| ID | Requirement | Database, service, GUI or pipeline mapping | Verification / actual status |
|---|---|---|---|
| FNL-01 | Live ODS → app service → GUI | MySQL; `server/app.js`/database.js; `hair-fix-salon-site/assets/app.js`, book.html | **PASS tested journey:** integration + browser persistent booking/cancellation |
| FNL-02 | Roles established by authenticated server session | `WebSession` + UserAccount/Role; auth.js/security.js; login.html | **PASS tested attacks:** integration; deployment HTTPS separately open |
| FNL-03 | Daily operational metrics and drill-down | dashboard.js, drilldown.js; Appointment/PaymentTransaction/StaffSchedule; dashboard cards and grids | **PASS:** D01–D03 reconcile all 13 admin metrics, browser drill-down |
| FNL-04 | Bounded server paging with separate loads | drilldown.js, audit.js and appointment queries; indexes; grid controller | **PASS tested grids:** P01/P02, B01–B05; populated deep SQL page in scale evidence |
| FNL-05 | Workflow and INDICATOR/VALUE-generated forms/validation | migration 002 metadata; `server/metadata.js`; generated booking/status controls | **PASS implemented forms:** M01–M05/B06; does not claim every screen is generated |
| FNL-06 | Temporal mirrored history and attribute-change query screen | migration 003; ten Version tables; `vw_TemporalAudit`; audit.js GET `/api/v1/audit`; audit.html | **PARTIAL:** audit API/history tests pass; full manual screen journey MAN-01 open |
| FNL-07 | Separate columnar warehouse | `warehouse/star.sql`, runtime.sql, transform.sql; DuckDB setup | **PASS load/catalog:** setup + intraday; physical compression inspection not separately measured here |
| FNL-08 | Intraday incremental extraction | etl.js; `EtlReceipt`, `RawChange`, `EtlControl`, `EtlRun`; scripts/intraday.js | **PASS executed sweeps:** ETL suite; receipt/version-based extraction, not timestamp filtering; unattended schedule open |
| FNL-09 | Safe failed-load recovery and duplicate-free replay | DuckDB transaction + ODS receipts; FAILED/ACK_PENDING status | **PASS:** WH-REC-01/02 with pending changes and pre/post-commit failures |
| FNL-10 | Separate reporting DB and BI-style query pull | reporting/refresh.js + queries.sql; QuarterlyRegion, RefreshStatus | **PASS executed pull/reconciliation:** WH-RPT-01 and reporting log |
| FNL-11 | Quarterly revenue/cost/profit by region | BookedCost snapshots, Location.Region; FactPayment/FactAppointment, QuarterlyRegion | **PARTIAL:** independent ODS aggregation passes; cross-quarter accounting sign-off MAN-03 open |
| FNL-12 | Meaningful dummy volume, filtering and scale | v2 seed-scale.js; appointment/payment/history tables and indexes | **PASS measured v2 fixture:** 100k appointments, zero staff/customer conflicts or schedule violations, 100-row deep page; v1 is not silently repaired |
| FNL-13 | Earlier requested overlap/inactive-service direct-write protection | migration 007 insert/update guards and transactionally maintained AppointmentInterval | **PASS:** December 14 direct-write and final-fixes regressions; runtime cannot edit projection |
| FNL-14 | Ordered repeatable build/migrations/security | Full_Build.sql, setup-web.js, SchemaVersion, runtime/ETL grants | **PARTIAL:** fresh/repeat setup and permissions pass; checksum drift/populated upgrade audit remains open |
| FNL-15 | Final FRD/TDD/ERDs/testing/traceability | MidtermDocs + these task 22/23 documents | **PARTIAL:** test plan and mapping produced; final FRD/TDD/ERDs remain other tasks |
| FNL-16 | Two live demo flows on same operational data | operational app; intraday script; reporting pull | **PARTIAL:** automated components pass; teammate rehearsal MAN-02 open |

Warehouse evidence: [recovery/reporting](evidence/tasks-22-23/run-20261212/warehouse-final.log), [ETL](evidence/tasks-22-23/run-20261212/etl.log), [report pull](evidence/tasks-22-23/run-20261212/reporting.log). Failures: [direct writes](evidence/tasks-22-23/run-20261212/direct-write-gaps.log), [scale](evidence/tasks-22-23/scale.json), [initial duplicate-payment race failure](evidence/tasks-22-23/test-integrity.log).

## Temporal-history inventory

All capture/protection definitions are in `schema/migrations/003_temporal_history.sql`. For each base table T below, capture triggers are `trg_T_VersionInsert`, `trg_T_VersionUpdate`, `trg_T_VersionDelete`; history protection triggers use the `trg_TVersion_Block*` naming. `ValidFrom`, `ValidTo`, actor and operation describe versions. The audit view denormalizes changes; server scoping/redaction is applied before returning a page.

| Base table | History table | Role in requirement | Execution coverage |
|---|---|---|---|
| Location | LocationVersion | FNL-06/11 salon/region history | Present; full field-by-field audit not individually tested |
| UserAccount | UserAccountVersion | FNL-02/06 identity history | Secret exclusion tested; every identity field not independently tested |
| Customer | CustomerVersion | FR-03/FNL-06 customer history | Present; complete capture not independently tested |
| Staff | StaffVersion | FR-04/FNL-06 stylist history | Present; complete capture not independently tested |
| Service | ServiceVersion | FR-05/18/FNL-06 service changes | Price-change capture tested |
| StaffService | StaffServiceVersion | FR-04/FNL-06 qualification history | Present; complete capture not independently tested |
| StaffSchedule | StaffScheduleVersion | FR-06/FNL-06 scheduling history | Fixtures captured; full independent assertions open |
| AppointmentStatusTransition | AppointmentStatusTransitionVersion | FR-19/FNL-05/06 workflow history | Present; full capture assertions open |
| Appointment | AppointmentVersion | FR-20/FNL-06 booking versions | Insert/multi-field update/delete, actor and periods tested |
| PaymentTransaction | PaymentTransactionVersion | FR-13/25/FNL-06 payments | Version count checked by integrity suite when race assertion reaches it; comprehensive capture open |

`AppointmentHistory` is the original append-only business event table; it is not a substitute for `AppointmentVersion`. Warehouse extraction uses eight of these mirrored entities, excluding StaffService and AppointmentStatusTransition; six status labels are refreshed separately. Do not claim that every audit table is a warehouse dimension or that every inventory row has complete test coverage.

## Team decisions still needed

- Reconcile the original single-location FRD with the final multi-region fictional demonstration.
- Keep one-service-per-appointment scope unless the team explicitly changes its final FRD.
- Describe payments as recorded fictional transactions, not real card processing.
- Define reported profit as the implemented revenue less recognized booked service cost, not full salon net profit including unrecorded rent/payroll/taxes.
- Link a final release tag and rerun the evidence after implementation fixes. A documented failure is traceable, not resolved.
