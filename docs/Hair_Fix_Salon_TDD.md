# Hair Fix Salon Technical Design Document

**Status:** Current final-project design, reconciled December 15, 2026 through migrations 001–008. Supersedes the midterm TDD for final scope; team approval and exact-final-commit testing remain pending.

This document says how the functional requirements in `docs/Hair_Fix_Salon_FRD.md` are implemented. T-01–T-18 are design scenarios, not independently executed test IDs. Actual evidence is mapped in [final traceability](FINAL_TRACEABILITY.md), with limits and manual acceptance explicitly stated. Schema changes from the midterm are listed in `docs/SCHEMA_HISTORY.md`.

## 1. Project identification

| Item | Information |
| --- | --- |
| Project title | Hair Fix Salon |
| Prepared by | Robert Martinez-Olivera and Yaswanth Gosukonda |
| Course/section | Database Systems Implementation, 01:198:437:01 |
| Date | December 15, 2026 |
| Version | Final review baseline |
| Repository | `-database-implementation-2026-Robert` |
| Companion FRD | `docs/Hair_Fix_Salon_FRD.md` |

## 2. Design overview

The operational system is a MySQL 8 database named `hair_fix_salon`. It stores salon locations, accounts, appointments, payments, workflow, screen metadata, and temporal versions. A Node.js service calls the stored procedures and returns role-scoped pages to the existing browser GUI.

A separate DuckDB warehouse stores a star schema. An incremental load copies temporal versions from MySQL into that warehouse. A second DuckDB file holds the reporting tables and attaches the warehouse read-only that simulate a Power BI read. Reporting never queries MySQL.

```mermaid
flowchart LR
  ods[MySQL_ODS]
  app[Node_service]
  gui[Browser_GUI]
  etl[Incremental_ETL]
  dw[DuckDB_warehouse]
  rpt[DuckDB_reporting]
  ods --> app --> gui
  ods --> etl --> dw --> rpt
```

## 3. Technical environment

| Component | Selected technology | Purpose |
| --- | --- | --- |
| Operational database | MySQL 8. Captured performance run used 8.4.11 | Operational records, constraints, procedures, triggers |
| Application service | Node.js, Express 5, mysql2 | Sessions, authorization, dashboard, paging, metadata |
| Browser | Existing HTML and JavaScript, server mode | Login, dashboards, generated forms |
| Warehouse | DuckDB through `@duckdb/node-api` | Columnar star schema |
| Reporting | Second DuckDB file | BI-style reads |
| Modeling | [Final ERD](../output/pdf/Hair_Fix_Salon_Final_ERD.pdf), [editable sources](erd/README.md) | ODS, temporal, warehouse and reporting; baseline 4178427 |
| Source control | Git | Scripts, service, and these Markdown documents |
| Evidence | [Latest verification](FINAL_INTEGRITY_FIXES.md), scale JSON and performance/latest.json | December 14 regression and corrected v2 fixture |

## 4. Architecture and scope

- The application uses one pooled MySQL account, `hfs_web`. That account does not decide the person's role. `sp_ResolveActor` loads the role from `UserAccount` for the session hash the service supplies.
- The ETL account, `hfs_etl`, can read temporal source rows and write receipt acknowledgements.
- Password hashes use scrypt with the parameters stored in the hash string: N 32768, r 8, p 1, and a random salt. The service compares passwords with a timing-safe check.
- Session cookies are HTTP-only and SameSite strict. The Secure flag is set when the service is configured for HTTPS.
- Logs include request ID, user ID, route, result, error, and duration. They do not include passwords or password hashes.
- `GET /api/health` checks the service and the operational database connection.
- The destructive full build remains the development reset. `schema/migrations/` is the upgrade path that keeps existing business rows.
- `SchemaVersion` records the script name, checksum, applied time, and Git commit. Creating the presentation Git tag is not part of this draft.
- Fictional data only. Real card processing, payroll, self-registration, and password reset are out of scope.

## 5. Entity-relationship design

Use the [final ERD](../output/pdf/Hair_Fix_Salon_Final_ERD.pdf). The midterm drawing is historical. Solid links are declared FKs, dashed links are logical relationships and dotted links are data flow. Temporal source identities and warehouse fact links are not enforced FKs. The ERD covers 32 ODS, 13 warehouse and 7 reporting tables; the following inventory is abbreviated.

| Entity | Purpose | Primary key | Important relationships |
| --- | --- | --- | --- |
| Role | Customer, staff, administrator | RoleID | One role, many accounts |
| UserAccount | Login and person | UserID | One role. Optional customer profile. Optional staff profile |
| Customer | Customer profile | CustomerID | One account. Many appointments |
| Staff | Stylist profile | StaffID | One account. One location. Many appointments, qualifications, and schedule rows |
| Location | Salon | LocationID | Many staff and appointments |
| Service | Offered service | ServiceID | Many costs, qualifications, and appointments |
| ServiceCost | Effective-dated cost | ServiceCostID | Many costs, one current, per service |
| StaffService | Qualification | StaffID, ServiceID | One staff member and one service |
| StaffSchedule | Availability or blocked time | ScheduleID | One staff member |
| AppointmentStatus | Workflow state | StatusID | Many appointments and transitions |
| AppointmentStatusTransition | Allowed change | FromStatusID, ToStatusID | Two statuses, plus role flags |
| Appointment | Booked visit | AppointmentID | One customer, staff, service, location, and status |
| AppointmentHistory | Event note, including a correction | HistoryID | One appointment |
| PaymentMethod | Lookup | PaymentMethodID | Many payments |
| PaymentTransaction | Charge or refund | TransactionID | One appointment, method, and recording account |
| AppointmentInterval | Transactionally maintained occupied intervals; no declared FK | AppointmentID | Logical appointment/customer/staff keys; migration 007 |
| EtlReceipt | Acknowledged source versions | ConsumerID, SourceObject, VersionID | Logical delivery identity |
| WebSession | Server session | SessionHash | One account |
| ScreenDefinition | Generated screen | ScreenKey | Many indicators |
| INDICATOR | Field on a screen | ScreenKey, FieldKey | Many values |
| VALUE | Allowed field value | ScreenKey, FieldKey, ValueKey | One indicator |
| Version tables | Temporal copy of a mutable core row | VersionID | One source row, many versions |
| DimDate, DimLocation, DimCustomer, DimStaff, DimService, DimAppointmentStatus | Warehouse dimensions | Surrogate key | Referenced by facts |
| FactAppointment, FactPayment | Warehouse facts | Surrogate key | One operational appointment or payment |
| EtlControl, EtlRun | Load watermark and run | Control or run ID | One row per source object or run |

Relationship narrative:

- One location has many staff members and many appointments. Region is a location attribute.
- One customer has many appointments. One appointment has one customer.
- One stylist has many appointments. One appointment has one stylist.
- StaffService resolves the many-to-many relationship between staff and services.
- One service has many cost periods and many appointments. The appointment stores the price and cost captured at booking.
- AppointmentStatusTransition resolves which status may follow another and which role may perform it.
- One appointment has many payments and many event-history rows.
- Customer, staff, and service warehouse dimensions keep Type 2 versions with ValidFrom, ValidTo, and IsCurrent. Location and appointment status are Type 1. FactAppointment.CostAmount is a write-once copy of BookedCost.

## 6. Relational schema

Operational core, abbreviated to keys:

```text
Role(RoleID PK, RoleName, Description)
Location(LocationID PK, SalonName, AddressLine1, AddressLine2, City, StateCode,
         Region, PostalCode, Phone, TimeZone, ActiveFlag)
UserAccount(UserID PK, Email, PasswordHash, FirstName, LastName,
            RoleID FK -> Role, AccountStatus, CreatedAt, LastUpdatedAt)
Customer(CustomerID PK, UserID FK -> UserAccount, Phone, ContactPreference, ProfileStatus)
Staff(StaffID PK, UserID FK -> UserAccount, Phone, Specialty, ActiveFlag, HireDate,
      LocationID FK -> Location)
Service(ServiceID PK, ServiceName, Description, CurrentPrice, DurationMinutes, ActiveFlag)
ServiceCost(ServiceCostID PK, ServiceID FK -> Service, CostAmount, EffectiveFrom, EffectiveTo,
            UNIQUE(ServiceID, EffectiveFrom))
StaffService(StaffID FK -> Staff, ServiceID FK -> Service, IsActive, AssignedAt,
             PK(StaffID, ServiceID))
StaffSchedule(ScheduleID PK, StaffID FK -> Staff, ScheduleType, DayOfWeek, ScheduleDate,
              StartTime, EndTime, EffectiveStartDate, EffectiveEndDate, Reason, CreatedAt)
AppointmentStatus(StatusID PK, StatusName, IsFinal, SortOrder)
AppointmentStatusTransition(FromStatusID FK, ToStatusID FK, CustomerAllowed, StaffAllowed,
                            AdministratorAllowed, RequiresReason,
                            PK(FromStatusID, ToStatusID))
Appointment(AppointmentID PK, CustomerID FK, StaffID FK, ServiceID FK, LocationID FK,
            StartDateTime, EndDateTime, BookedPrice, BookedCost, BookedDurationMinutes,
            StatusID FK, CreatedAt, UpdatedAt, CancelledAt, Notes)
AppointmentHistory(HistoryID PK, AppointmentID FK, EventType, ChangedByUserID FK,
                   ChangedAt, previous and new status, times, staff, and service,
                   Reason, RequestID)
PaymentMethod(PaymentMethodID PK, MethodName, ActiveFlag)
PaymentTransaction(TransactionID PK, AppointmentID FK, Amount, TransactionType,
                   PaymentMethodID FK, PaymentStatus, TransactionDate,
                   RecordedByUserID FK -> UserAccount, CreatedAt, ExternalReference)
WebSession(SessionHash PK, UserID FK, CsrfToken, AuthVersion, CreatedAt, ExpiresAt)
AppointmentInterval(AppointmentID PK, CustomerID, StaffID, StartDateTime, EndDateTime)
EtlReceipt(ConsumerID, SourceObject, VersionID, DeliveredAt, PK(ConsumerID, SourceObject, VersionID))
SchemaVersion(Version PK, ScriptName, Checksum, AppliedAt, GitCommit)
```

Warehouse facts keep the operational business key for lineage and a surrogate primary key. `EtlControl` stores the last timestamp, tie-breaker ID, run time, status, and row count for each source object.

## 7. Table and attribute specifications

### Appointment

Purpose: one booked visit.

| Column | Data type | Null allowed | Key or constraint | Description |
| --- | --- | --- | --- | --- |
| AppointmentID | BIGINT UNSIGNED | No | PK | Visit identifier |
| CustomerID, StaffID, ServiceID, LocationID, StatusID | Integer keys | No | FK | The parties, service, salon, and status |
| StartDateTime, EndDateTime | DATETIME | No | End after start | Visit interval |
| BookedPrice, BookedCost | DECIMAL(10,2) | No | Zero or greater | Snapshots at booking. BookedCost is filled from the effective ServiceCost when omitted |
| BookedDurationMinutes | SMALLINT UNSIGNED | No | Greater than zero, matches the interval | Duration captured at booking |
| Notes | VARCHAR(500) | Yes | None | Optional note |

Rules: FR-10, BR-03, BR-07, BR-10.

### PaymentTransaction

Purpose: one charge or refund.

| Column | Data type | Null allowed | Key or constraint | Description |
| --- | --- | --- | --- | --- |
| TransactionID | BIGINT UNSIGNED | No | PK | Payment identifier |
| AppointmentID | BIGINT UNSIGNED | No | FK | Visit being paid |
| Amount | DECIMAL(10,2) | No | CHECK Amount > 0 | Payment amount |
| TransactionType | VARCHAR(10) | No | Charge or Refund | Direction |
| PaymentMethodID | SMALLINT UNSIGNED | No | FK | Method |
| PaymentStatus | VARCHAR(12) | No | Pending, Succeeded, Failed, or Voided | Outcome |
| RecordedByUserID | BIGINT UNSIGNED | No | FK to UserAccount | Recorder |
| ExternalReference | VARCHAR(100) | Yes | UNIQUE | Duplicate non-null references are rejected. Multiple nulls are allowed |

Rules: FR-15, FR-16, BR-04, BR-14, BR-15. `sp_RecordPayment` turns MySQL duplicate-key 1062 into a business error.

### ServiceCost

Purpose: the cost of one service for a period. EffectiveTo is exclusive. Null EffectiveTo means current. The table is the cost history, so it does not also have a version table.

Rules: FR-06, BR-08, BR-10.

### Screen metadata

`ScreenDefinition` names a screen and the roles that may open it. `INDICATOR` describes one field: label, data type, required flag, visible and editable roles, range, length, pattern, value source, and effective period. `VALUE` stores an allowed choice for a field. Value sources include locations, services, staff, slots, workflow, and values. Status buttons come from `AppointmentStatusTransition`, not from hard-coded HTML labels.

Rules: FR-23, FR-24, SEC-07.

### Temporal versions

Each mutable core table has a version table: Location, UserAccount, Customer, Staff, Service, StaffService, StaffSchedule, AppointmentStatusTransition, Appointment, and PaymentTransaction. A version row copies the business columns and adds the version identifier, validity period, actor, and action. Triggers write a version for inserts, updates, and deletes, including direct SQL. `vw_TemporalAudit` is the denormalized grid. Password hashes are not returned to the audit reader. `sp_AddAppointmentCorrection` appends an AppointmentHistory correction and does not update a prior version.

Rules: FR-25, FR-26, SEC-08, SEC-09, BR-20.

### Warehouse

`DimCustomer`, `DimStaff`, and `DimService` use Type 2 columns. `DimLocation` and `DimAppointmentStatus` use Type 1. Warehouse dimension and fact rows store SourceSystem, LoadedAt, and SourceUpdatedAt; control tables use their own schemas. `FactPayment.CostAmount` is unused so recognized cost is not counted twice. `EtlRun` stores start, end, status, extracted, inserted, updated, rejected, and error text. `RawChange` stages a source version before the dimension and fact merge.

Rules: FR-27, BR-24.

The other operational tables follow the column definitions in `schema/tables.sql` and the checks in `schema/checks.sql`.

## 8. Normalization analysis

| Normal form | Design check | Evidence |
| --- | --- | --- |
| 1NF | Attributes are atomic. A stylist with several services uses several StaffService rows. A visit with several payments uses several PaymentTransaction rows. | Junction and child tables |
| 2NF | Non-key attributes depend on the whole key. StaffService facts describe the pair. Transition flags describe the from-to pair. | Composite keys |
| 3NF | Role names live in Role. Status names live in AppointmentStatus. The current service price lives on Service. Location contact data lives on Location. | Foreign keys instead of copied names |

BookedPrice and BookedCost are stored on Appointment on purpose. They describe the visit at booking time. Moving them back to the current Service or ServiceCost row would change history when the price or cost changes. That snapshot is the implementation of BR-10.

The warehouse star schema is a derived copy for reporting. It is not the normalized operational design. Type 2 dimensions keep a prior customer, staff, or service description without updating the fact's historical key.

## 9. Integrity, validation, and business-rule enforcement

| Rule | Technical implementation | Verification method |
| --- | --- | --- |
| BR-01 | Primary keys on the operational and warehouse tables | Insert rows and read distinct identifiers |
| BR-04, BR-14, BR-15 | Payment foreign keys, `chk_Payment_Positive`, type and status checks, `uq_Payment_ExternalReference` | T-04, T-05 |
| BR-07, BR-23 | `chk_Appointment_TimeRange`, `chk_StaffSchedule_TimeRange` with EndTime > StartTime | T-11 |
| BR-11, BR-12, FR-14 | Procedures and migration 007 trigger guards lock customer/staff and check AppointmentInterval; cancellations release it and no-shows retain it | T-02, T-03; direct-write/final-fixes suites |
| BR-13 | `AppointmentStatusTransition` and `sp_ApplyStatusChange` | T-06 |
| BR-10 | `sp_BookAppointment` and the before-insert cost trigger write BookedCost once | T-12 |
| BR-16 to BR-18 | Reporting SQL over warehouse facts | T-13 |
| BR-20 | Temporal triggers and `sp_AddAppointmentCorrection` | T-09, T-10 |
| BR-21, BR-22 | Session middleware, `rejectIdentityFields`, and procedure actor checks | T-07, T-08 |
| BR-24 | `EtlReceipt` advances after the DuckDB commit. `ACK_PENDING` is retryable | T-14 |
| FR-29 | `npm run seed:large` | Isolated 100,000-appointment load |

Migration 007 maintains AppointmentInterval in the same transaction; the runtime account cannot edit it. Migration 008 locks the payment appointment, uses the unique reference constraint to resolve duplicate races, maps duplicates to business errors and preserves genuine deadlock errors. Not all possible deadlocks are eliminated.

Setup checks all applied migration checksums before pending scripts and uses a named lock. Changed or unknown scripts stop setup. Back up and stop writers before upgrading; MySQL DDL is not fully transactional. Repeat setup/checksum tests passed, but interrupted populated-upgrade recovery and backup restore remain open.

A failed procedure rolls back its controlled work using its transaction/savepoint handlers. The ETL acknowledgement is withheld when the warehouse transaction does not commit.

## 10. Database objects and SQL design

| Object type | Object name | Purpose | Related requirements |
| --- | --- | --- | --- |
| Procedure | sp_BookAppointment | Lock, overlap check, insert, snapshot price and cost | FR-10, FR-11, FR-12 |
| Procedure | sp_RescheduleAppointment | Move a visit through the same overlap rules | FR-13 |
| Procedure | sp_CancelAppointment, sp_ChangeAppointmentStatus, sp_ApplyStatusChange | Allowed status changes | FR-13, FR-14 |
| Procedure | sp_RecordPayment | Validated charge or refund | FR-15, FR-16 |
| Procedure | sp_GetAvailableSlots, sp_GetMyAppointments, sp_GetStaffSchedule | Role-scoped reads | FR-19, RQ-03 |
| Procedure | sp_AddAppointmentCorrection | Append-only administrator note | FR-26 |
| Procedure | sp_ResolveActor | Load the role for the application session | FR-17, SEC-01 |
| View | vw_DailySchedule, vw_MonthlyRevenue, vw_PopularServices, vw_StaffWorkload, vw_CancellationNoShow, vw_AppointmentDetails, vw_CustomerAppointmentHistory | Operational summaries | RQ-04 |
| View | vw_TemporalAudit | Denormalized temporal grid | FR-25, SEC-09 |
| Trigger | Temporal capture triggers | Version on insert, update, and delete | FR-25 |
| Index | idx_Appointment_StaffStartStatus, idx_Appointment_CustomerStart, idx_Appointment_ServiceStartStatus | Overlap, customer history, service reporting | FR-11, RQ-09 |
| Index | idx_Payment_DateStatus, idx_Web_PaymentStatusDateID | Payment date and status | RQ-01, RQ-09 |
| Index | idx_Web_LocationStartID | Location, start, appointment order | FR-22, RQ-09 |
| Index | idx_Schedule_StaffDateTime, idx_Schedule_StaffDayTime | Availability | FR-08 |
| Reporting table | QuarterlyRegion, ServiceVolume, OutcomeRates, StaffUtilization, RefreshStatus | BI reads | FR-28, RQ-05 to RQ-08 |

Application routes (not every route has a delivered browser form):

| Route | Behavior |
| --- | --- |
| POST /api/v1/auth/login | Email and password. Role and actor fields in the body are rejected |
| GET /api/v1/auth/session | Returns the server-loaded user and the role's dashboard |
| GET /api/v1/dashboard/daily | Live metrics for the session role, date, and location |
| GET /api/v1/dashboard/drilldown | Rows for one metric, with limit and offset |
| GET /api/v1/appointments | Paged appointments in the caller's scope |
| POST /api/v1/appointments | Calls sp_BookAppointment |
| PATCH /api/v1/appointments/:id/status | Allowed status change |
| PATCH /api/v1/appointments/:id/reschedule | Calls the reschedule procedure; no browser form delivered |
| GET /api/v1/metadata/screens/:screenKey | Metadata the role may see |
| GET /api/v1/audit | Staff/admin temporal search with server scope and bounded pages |
| GET /api/health | Service and database health |

`server/validation.js` accepts limit 1 through 100, default 25, and offset 0 through 1,000,000. Each page is a separate SQL statement with LIMIT and OFFSET. The order uses the business time and the identifier as the tie-breaker. The drill-down total uses the same predicate as the dashboard card.

Commands: `npm start` runs the service. `npm run intraday` runs one warehouse sweep and a reporting refresh. `npm run etl:sweep` is the manual sweep. `npm run reporting:pull` reads `reporting/power-bi-pull.sql` from the reporting file. `npm run seed:demo` and `npm run seed:large` are separate. The large seed is for an isolated database.

## 11. Query and report design

| Query ID | Query or report | Main tables | Key SQL features | Expected result |
| --- | --- | --- | --- | --- |
| RQ-01 | Daily dashboard | Appointment, AppointmentStatus, PaymentTransaction, Staff, Location | Filter by location and local date, conditional sums | The metric set in the FRD. Money cards sum succeeded charge and refund contributions |
| RQ-02 | Drill-down | Same predicates as RQ-01 | Join, order, limit, offset | Page rows whose contributions reconcile to the card |
| RQ-04 | Operational views | Views in `schema/views.sql` | Joins and aggregates | Schedule, revenue, workload, popular services, cancellations |
| RQ-05 | Quarterly region | QuarterlyRegion | Group by year, quarter, region | Revenue, recognized cost, profit |
| RQ-06 | Service volume | ServiceVolume | Group by region and service | Appointment and completed counts |
| RQ-07 | Outcome rates | OutcomeRates | Rates from cancelled and no-show counts | Outcome rates by region and quarter |
| RQ-08 | Staff utilization | StaffUtilization | Completed minutes over available minutes | Utilization percent |
| RQ-09 | Performance plans | Appointment, PaymentTransaction | MySQL 8 EXPLAIN ANALYZE | Plans below |

Current performance evidence is linked in [latest verification](FINAL_INTEGRITY_FIXES.md). The [v2 scale check](evidence/final-integrity-20261214/scale.json) measured 100,000 seeded appointments, zero staff/customer conflicts, zero seed schedule violations and zero interval-projection mismatches. At offset 33,140 a populated page returned 100 rows in approximately 13.9 ms using idx_Web_LocationStartID. These are local SQL measurements, not browser or production guarantees.

The December 10 offset-90,000 result returned zero rows and is historical. The corrected performance script chooses a populated offset. Invisible-index comparisons and production keyset paging remain optional follow-ups, not completed claims.

## 12. Security, privacy, and recovery

- Login accepts email and password. `rejectIdentityFields` rejects `role`, `roleId`, `userId`, `actorId`, `actorUserId`, and `changedByUserId` on the login body.
- After login the server chooses `/customer-dashboard.html`, `/staff-dashboard.html`, or `/admin-dashboard.html` from the stored role.
- Protected routes use `requireAuth`. Administrator and staff routes use `allow` with the role loaded from the account. A customer session that asks for an administrator route receives HTTP 403.
- Customer and staff procedures receive the authenticated user ID and check ownership or assignment.
- MySQL roles `hair_fix_customer`, `hair_fix_staff`, and `hair_fix_administrator` grant execute on the procedures that match those duties. Administrator table grants omit `UserAccount.PasswordHash` from the general account read.
- The service cookie is HTTP-only. The browser does not store the role as the source of authorization.
- Temporal rows are closed by the capture trigger. A correction is an insert into AppointmentHistory. History is not updated to hide a prior value.
- Operational multi-step procedures use a transaction. ETL acknowledgement waits for the warehouse commit. `ACK_PENDING` means the warehouse commit succeeded and the receipt write can be retried.
- `fn_SalonNow` signals an error when the location is missing or `CONVERT_TZ` returns null because the named zone is not loaded. It does not substitute the server's local time.
- Backups for a production salon would be scheduled MySQL and DuckDB file copies plus a restore test. This course implementation documents that recovery path and does not automate an offsite backup.
- The demonstration password is local configuration. It is not written in this document.

## 13. Test plan and acceptance criteria

Actual notes refer to the December 14 suites in [final traceability](FINAL_TRACEABILITY.md). T-IDs group design scenarios, not separate executions. They do not imply complete manual acceptance.

| Test ID | Requirement or rule | Test action | Expected result | Actual result |
| --- | --- | --- | --- | --- |
| T-01 | FR-01, SEC-01 | Sign in as the seeded customer, stylist, and administrator with email and password | Each response carries the role stored on that account | Related integration login cases passed. |
| T-02 | FR-11, BR-11 | Book two appointments for the same stylist and overlapping interval, and one pair that only touches at an endpoint | The overlap is rejected. The touching pair is stored. A no-show still blocks the interval. A cancellation does not | Related integrity/final-fixes policy cases passed. |
| T-03 | FR-12, BR-12 | Book two overlapping appointments for the same customer with different stylists | The second booking is rejected | Related customer-conflict cases passed. |
| T-04 | FR-15, FR-16, BR-14 | Record a succeeded charge with a positive amount. Insert amount 0 and an unknown appointment | The valid charge is stored. The invalid inserts are rejected | Related original20/integrity constraints passed. |
| T-05 | BR-15 | Send two payments with the same external reference, including two concurrent calls | One payment is stored. The second returns a business duplicate error | Migration 008: 30 concurrent-reference rounds passed. |
| T-06 | FR-13, FR-14, BR-13 | Apply an allowed status transition and a transition that is not stored for that role | The allowed change is stored. The other is rejected | Related original20/integration/workflow cases passed. |
| T-07 | FR-18, SEC-05, BR-22 | From a customer session, call an administrator route and submit `role: admin` | The service rejects the request, normally with HTTP 403, and the role is unchanged | Integration passed: forged fields 400; forbidden role 403. |
| T-08 | FR-19, SEC-03 | As a customer, read or cancel another customer's appointment | The service rejects the request and does not return that appointment | Related integration ownership cases passed. |
| T-09 | FR-25, SEC-09 | Update a core row through a procedure and through direct SQL | `vw_TemporalAudit` shows the actor, time, attribute, old value, and new value | Audit passed selected entities/actions; not every column of all tables. |
| T-10 | FR-26, BR-20 | Call `sp_AddAppointmentCorrection` as an administrator, then attempt to change a history row | A correction event is appended. The prior history row remains | Correction/immutability SQL cases passed; no entry GUI. |
| T-11 | BR-07, BR-23 | Insert a schedule row whose end is not after its start | The check rejects the row | Original20 range check passed; full schedule policy coverage open. |
| T-12 | BR-10, BR-17 | Book an appointment, change the later service cost, and compare booked cost | Booked cost is unchanged. Only a Completed visit recognizes that cost | Region-cost cases passed; cross-quarter acceptance open. |
| T-13 | FR-28, RQ-05, BR-16, BR-18 | Run the quarterly region query after a known charge, refund, failed payment, and completed visit | Profit equals succeeded charges minus succeeded refunds minus completed booked cost, by region and appointment quarter | Warehouse-final reconciliation passed; manual accounting sign-off open. |
| T-14 | FR-27, BR-24 | Run the intraday load, change one appointment or payment, run it again, and replay a committed run | The second run loads the new version. The replay does not insert a second fact. A post-commit receipt failure stays ACK_PENDING and can be retried | ETL/recovery/replay passed; unattended schedule unverified. |
| T-15 | FR-20, FR-21, RQ-02 | Open one dashboard metric and page its drill-down | The metric value equals the drill-down total. Offsets 0, 25, and 50 are separate requests | Tasks456/browser paging and metrics passed. |
| T-16 | FR-23, FR-24 | Change an INDICATOR label or rule and submit an invalid value | The refreshed form shows the metadata change without an HTML edit. The server rejects the invalid value | Tasks456/browser metadata changes and validation passed. |
| T-17 | FR-29, RQ-09 | On an isolated database, run the large seed and `npm run test:performance` | The run writes the three plans, selected indexes, and times | V2 seed/scale passed; performance script separately executed. |

| T-18 | FR-30 | Search a known appointment in the browser audit screen | Actor, time, attributes and periods match SQL; unauthorized customer rejected | Audit API passed; manual browser journey MAN-01 pending |

## 14. Requirement traceability

[Final traceability](FINAL_TRACEABILITY.md) maps every final FR ID to executable evidence and distinguishes historical MID-FR IDs. This grouped design map is not blanket test approval.

| Functional requirement | Tables or routes | Constraints or objects | File to check | Test |
| --- | --- | --- | --- | --- |
| FR-01 to FR-09 | Role, UserAccount, Customer, Staff, Location, Service, ServiceCost, StaffService, StaffSchedule, AppointmentStatus, AppointmentStatusTransition | Primary keys, foreign keys, checks | `schema/tables.sql`, `schema/checks.sql` | T-01, T-11 |
| FR-10 to FR-14 | Appointment | sp_BookAppointment, sp_RescheduleAppointment, sp_ApplyStatusChange | `schema/migrations/005_integrity.sql`, `schema/migrations/006_salon_time.sql`, `schema/migrations/007_booking_guards.sql` | T-02, T-03, T-06 |
| FR-15, FR-16 | PaymentTransaction | Payment checks and sp_RecordPayment | `schema/migrations/005_integrity.sql`, `schema/migrations/008_payment_lock.sql` | T-04, T-05 |
| FR-17, FR-18 | WebSession | Login, cookie, rejectIdentityFields, allow() | `server/auth.js`, `server/app.js`, `schema/migrations/001_web_sessions.sql` | T-01, T-07 |
| FR-19 | Appointment scope | Server scope and procedure actor checks | `server/dashboard.js`, `schema/security.sql` | T-08 |
| FR-20, FR-21 | Dashboard and drill-down | metricLabels and metricSpec | `server/dashboard.js`, `server/drilldown.js` | T-15 |
| FR-22 | Paged reads | page() limit and offset | `server/validation.js` | T-15 |
| FR-23, FR-24 | ScreenDefinition, INDICATOR, VALUE | Metadata routes and server validation | `schema/migrations/002_screen_metadata.sql`, `server/metadata.js` | T-16 |
| FR-25, FR-26 | Version tables, vw_TemporalAudit, AppointmentHistory | Temporal triggers, sp_AddAppointmentCorrection | `schema/migrations/003_temporal_history.sql`, `schema/migrations/005_integrity.sql` | T-09, T-10 |
| FR-27 | DuckDB star, EtlControl, EtlRun, RawChange | Intraday load and receipts | `warehouse/star.sql`, `warehouse/etl.js`, `scripts/intraday.js` | T-14 |
| FR-28 | QuarterlyRegion and the other reporting tables | power-bi-pull.sql | `reporting/power-bi-pull.sql`, `TASKS_9_README.md` | T-13 |
| FR-30 | audit.html, GET /api/v1/audit | Temporal view, server scope, pagination | `server/audit.js`, `hair-fix-salon-site/assets/audit.js` | T-18, MAN-01 |
| FR-29, RQ-09 | Large seed and plans | EXPLAIN ANALYZE output | `scripts/seed-scale.js`, `performance/latest.json` | T-17 |
| SEC-01 to SEC-10 | Roles, grants, session | security.sql and auth middleware | `schema/security.sql`, `server/auth.js` | T-01, T-07, T-08 |
| BR-16 to BR-18 | Reporting calculations | Succeeded payments and completed booked cost | `TASKS_9_README.md`, `TASKS_10_16_README.md` | T-13 |
| BR-23 | Lunch gap and same-day schedule | Seed availability and EndTime check | `scripts/seed-scale.js`, `schema/checks.sql` | T-11 |

Delivered browser scope is login, booking, status/cancellation, dashboards, drill-down and audit search. Rescheduling is API/procedure-only. Payment entry, schedule maintenance and correction entry use SQL procedures. Full profile/staff/service maintenance GUIs are not delivered. The Reports page provides instructions, not live warehouse figures; reporting queries are the BI-style pull.

Deployment for a teammate follows the root README and `TASKS_10_16_README.md`: install dependencies, apply the operational build and migrations, create the warehouse, configure the ETL account, start the service, and run the intraday command. Secrets, `.env`, DuckDB runtime files, and database dumps stay out of the repository.
