# Hair Fix Salon Functional Requirements Document

**Status:** Current final-project requirements, reconciled December 15, 2026; team acceptance remains pending. This document supersedes the midterm PDF for final-project scope. The PDF is retained as a historical record.

**Review note:** Requirements describe the intended final scope, not automatic test passes. [Final traceability](FINAL_TRACEABILITY.md) maps FR-01–FR-30 to implementation, actual evidence and remaining limitations. Historical midterm IDs are prefixed MID-FR there. The professor-required audit query screen is explicitly included as FR-30; its manual acceptance is still pending.

## 1. Project identification

| Item | Information |
| --- | --- |
| Project title | Hair Fix Salon |
| Prepared by | Robert Martinez-Olivera and Yaswanth Gosukonda |
| Course/section | Database Systems Implementation, 01:198:437:01 |
| Date | December 15, 2026 |
| Version | Final review baseline |
| Repository | `-database-implementation-2026-Robert` |
| Earlier versions | `MidtermDocs/Hair_Fix_Salon_FRD_Revised.pdf` and `MidtermDocs/Hair_Fix_Salon_Technical_Design_Document.pdf` |

## 2. Business problem and purpose

Hair Fix Salon operates more than one location and needs one system for customers, stylists, services, appointments, payments, and regional results. Appointment status, price, cost, and payment outcomes have to stay consistent when two people act at the same time, and later price or cost changes must not rewrite a visit that already happened.

The purpose of this project is a relational operational database, an authenticated salon application, and a separate reporting database. Customers, staff, and administrators use the application for daily work. Managers use the reporting database for quarterly revenue and profit by region.

## 3. Scope

| In scope | Out of scope |
| --- | --- |
| Customers, staff, services, locations, schedules, appointments, and payments | Real credit-card processing |
| Server login and role-based access for customer, staff, and administrator | Payroll |
| Booking, rescheduling, cancellation, status changes, and payments through controlled operations | Customer self-registration |
| Daily location dashboard, drill-down, and paged lists | Password reset |
| Screens and validation generated from workflow and screen metadata | A public marketing site or mobile application |
| Temporal history of core business changes and an administrator correction note | |
| Region, service-cost history, and the cost captured on the appointment | |
| Incremental copy from the operational database into a columnar warehouse | |
| Quarterly revenue, profit, service volume, outcome rates, and staff utilization | |
| A deterministic data set of at least 100,000 appointments for performance evidence | |

## 4. Stakeholders and user roles

### Delivered interface boundaries

- Browser: login, daily dashboards, paged appointment/drill-down grids, generated booking/status forms, cancellation, and audit search.
- Rescheduling: server API and stored procedure; a browser reschedule form is not delivered.
- Payment recording, schedule maintenance and correction notes: controlled database procedures, not completed browser entry screens. Full profile/staff/service maintenance interfaces are also not delivered. Their absence is not a passing UI test.
- Warehouse reports: command-line reporting queries against the separate reporting database. The Reports page explains this flow; it does not display live warehouse results. Power BI integration is out of scope for the required demonstration.

These boundaries do not silently waive broader midterm promises. Remaining gaps are recorded in the historical section of the traceability matrix for team/professor review.

| Stakeholder or role | Responsibilities | Database needs | Typical access |
| --- | --- | --- | --- |
| Customer | Books and manages that customer's own appointments | Own profile, availability, own appointments, own cancellation and reschedule | Own records only |
| Staff | Works the assigned schedule and updates assigned appointments | Own schedule, assigned appointments, status changes, payments | Assigned operational records |
| Administrator | Oversees locations, staff schedules, appointments, payments, and corrections | All operational records for the selected location, schedules, corrections, audit history | Administrative access |
| Manager reading reports | Compares regions and services | Quarterly revenue, profit, volume, outcomes, and utilization | Reporting database reads |

A person has one role. The person does not choose that role in the browser. The server loads it from the account record after a successful login.

## 5. Functional requirements

| ID | Functional requirement | Priority | Related data | Related role |
| --- | --- | --- | --- | --- |
| FR-01 | The system shall store one account for each person, including name, email, account status, and one role of customer, staff, or administrator. | High | Account, role | Administrator |
| FR-02 | The system shall store one customer profile for a customer account, including phone, contact preference, and profile status. | High | Customer | Customer, administrator |
| FR-03 | The system shall store one staff profile for a staff account, including home location, specialty, hire date, and whether the stylist is active. | High | Staff, location | Administrator |
| FR-04 | The system shall store each salon location, including address, an explicit region, phone, time zone, and whether the location is active. | High | Location | Administrator |
| FR-05 | The system shall store each service, including name, current price, duration, and whether it is active. | High | Service | Administrator |
| FR-06 | The system shall store the cost of each service for an effective period, with one current cost per service. | High | Service cost | Administrator |
| FR-07 | The system shall record which active services each stylist is qualified to perform. | High | Staff service | Administrator |
| FR-08 | The system shall store stylist availability and blocked time, and shall reject a schedule interval that ends at or before it starts. | High | Staff schedule | Administrator |
| FR-09 | The system shall store the allowed appointment-status transitions and which roles may make each transition. | High | Appointment status, transition | All roles |
| FR-10 | The system shall allow an authorized customer or administrator to book an appointment with a qualified stylist at a location for a service, and shall store the price, cost, and duration that applied at the start. | High | Appointment, service, service cost | Customer, administrator |
| FR-11 | The system shall reject a second appointment that overlaps the same stylist's occupied interval, including a no-show, and shall allow two appointments that only touch at an endpoint. | High | Appointment | Customer, administrator |
| FR-12 | The system shall reject a second appointment for the same customer that overlaps in time, including an appointment with a different stylist. | High | Appointment, customer | Customer, administrator |
| FR-13 | The system shall let an authorized role reschedule or change the status of an appointment only through an allowed transition. | High | Appointment, transition | Customer, staff, administrator |
| FR-14 | The system shall treat a cancelled appointment as no longer occupying its interval, and shall keep a no-show occupying its interval. | High | Appointment | Staff, administrator |
| FR-15 | The system shall record a charge or refund against an appointment, with amount, method, status, time, and the person who recorded it. | High | Payment | Staff, administrator |
| FR-16 | The system shall reject a payment amount that is not greater than zero, a payment whose appointment, method, or recorder does not exist, and a second payment that reuses a non-empty external reference. | High | Payment | Staff, administrator |
| FR-17 | The system shall sign a person in with email and password, store the session on the server, and return the role stored for that account. | High | Account, session | All roles |
| FR-18 | The system shall reject a request that is not signed in, a request whose browser supplies a role or actor, and a request to use another role's operation. | High | Session, role | All roles |
| FR-19 | The system shall limit a customer to that customer's own appointments and shall limit a stylist to appointments assigned to that stylist, except for an administrator. | High | Appointment, customer, staff | All roles |
| FR-20 | The system shall show a daily dashboard for a selected salon date and location, using that location's time zone, with the metrics listed in RQ-01. | High | Appointment, payment, staff, location | All roles |
| FR-21 | The system shall open the records that make up a selected dashboard metric and shall keep the same date, location, and role scope. | High | Appointment, payment | All roles |
| FR-22 | The system shall return large appointment, schedule, drill-down, and audit grids one page at a time, in a stable order, with the page size and offset requested by the client. | High | Appointment, payment, schedule | All roles |
| FR-23 | The system shall build the booking form and the staff or administrator status form from stored screen metadata, including labels, required fields, and allowed values. | High | Screen metadata, workflow | Customer, staff, administrator |
| FR-24 | The system shall validate a submitted form on the server with the same metadata, and shall offer only status actions the current role is allowed to take from the current status. | High | Screen metadata, transition | Customer, staff, administrator |
| FR-25 | The system shall keep a temporal history row when a core business record is inserted, updated, or deleted, including a change made with direct SQL. | High | Version history | Administrator |
| FR-26 | The system shall allow an administrator to append a correction note to an appointment and shall leave existing history rows unchanged. | High | Appointment history | Administrator |
| FR-27 | The system shall copy new and changed operational versions into a separate columnar warehouse without loading the same version twice. | High | Warehouse, ETL control | Administrator |
| FR-28 | The system shall publish quarterly revenue, recognized cost, and profit by region, plus service volume, outcome rates, and staff utilization, from the warehouse only. | High | Reporting | Manager |
| FR-29 | The system shall load a repeatable demonstration data set of at least 100,000 appointments spread across dates, regions, statuses, services, and staff. | Medium | Appointment, payment, location | Administrator |
| FR-30 | The system shall provide an audit query screen to search a core record by entity and ID and view who changed it, when, and each changed attribute's old/new values and validity period, with bounded pages. Administrators may search all supported entities; staff access follows the location-scoped audit policy, and customers are denied. | High | Temporal versions, audit view | Staff, administrator |

## 6. Transaction flows

### Use case UC-01: Book and update an appointment

| Item | Description |
| --- | --- |
| Goal | Record a valid appointment and a later status change. |
| Primary actor | Customer for booking. Staff or administrator for a status change. |
| Trigger | The actor submits the generated booking form, or chooses an allowed status action. |
| Preconditions | The actor is signed in. The location, service, and stylist exist. The stylist is qualified and available. |
| Related requirements | FR-10, FR-11, FR-12, FR-13, FR-14, FR-23, FR-24, FR-25 |
| Main success flow | 1. The actor signs in and the server returns the stored role. 2. The server sends the booking or status screen from metadata and allowed transitions. 3. The actor submits the appointment. 4. The system locks the customer and stylist, checks overlaps, and stores the appointment with the booked price and booked cost. 5. A later allowed status change updates the appointment. 6. The temporal history records the insert and the change. |
| Alternate flow | An overlap, an unqualified stylist, a disallowed transition, or a missing sign-in rejects the request and leaves the previous rows in place. A cancelled appointment frees the interval. A no-show keeps the interval occupied. Two appointments that only touch at an endpoint are accepted. |
| Postconditions | The appointment and its history match the accepted action. A rejected action adds no appointment. |

### Use case UC-02: Publish the day's change to regional reports

| Item | Description |
| --- | --- |
| Goal | Show a new operational payment or appointment in the quarterly region report. |
| Primary actor | Administrator |
| Trigger | An appointment or payment changes after the previous warehouse copy. |
| Preconditions | The operational change is committed. The warehouse and reporting databases exist. |
| Related requirements | FR-15, FR-25, FR-27, FR-28, RQ-05 |
| Main success flow | 1. The administrator records or changes an appointment or payment. 2. The temporal history stores that version. 3. The incremental load copies versions that the warehouse has not acknowledged. 4. The reporting refresh rebuilds the quarterly, volume, outcome, and utilization results from the warehouse. 5. The refresh records the warehouse run and load time. |
| Alternate flow | A repeated load acknowledges the same versions and does not insert a second fact for a version already committed. A failure before acknowledgement can be run again. |
| Postconditions | The reporting result reflects the new succeeded payments and completed booked cost. The operational database is unchanged by the reporting read. |

## 7. Data requirements

| Data subject | Information to store | Example identifier | Likely relationships |
| --- | --- | --- | --- |
| Role | Role name and description | Role ID | One role classifies many accounts |
| Account | Email, password hash, name, role, account status | User ID | One account has at most one customer profile and at most one staff profile |
| Customer | Phone, contact preference, profile status | Customer ID | Belongs to one account. Has many appointments |
| Staff | Phone, specialty, hire date, active flag, home location | Staff ID | Belongs to one account and one location. Has many appointments and schedule rows |
| Location | Salon name, address, city, state, region, postal code, phone, time zone, active flag | Location ID | Has many staff and appointments |
| Service | Name, description, current price, duration, active flag | Service ID | Has many costs, qualifications, and appointments |
| Service cost | Cost amount and effective period | Service cost ID | Belongs to one service. One row is current |
| Staff qualification | Staff, service, active flag, assigned time | Staff ID and service ID | Links one staff member to one service |
| Staff schedule | Recurring availability, date availability, or blocked time, with start and end | Schedule ID | Belongs to one staff member |
| Appointment status | Status name, whether it is final, sort order | Status ID | Used by many appointments |
| Status transition | From status, to status, and which roles may make it | From status and to status | Links two statuses |
| Appointment | Customer, staff, service, location, start, end, booked price, booked cost, booked duration, status, notes | Appointment ID | Belongs to one customer, staff member, service, location, and status |
| Appointment event | Event type, actor, time, prior and new status or schedule values, reason | History ID | Belongs to one appointment |
| Payment | Appointment, amount, charge or refund, method, status, time, recorder, external reference | Transaction ID | Belongs to one appointment, method, and account |
| Session | Signed-in account, expiry, and a token the browser cannot use as a role | Session hash | Belongs to one account |
| Screen metadata | Screen, field label, data type, required flag, roles, and allowed values | Screen key and field key | Describes a form. Values belong to one field |
| Version history | Prior business values, who changed them, when the version was valid | Version ID | One series for each mutable core record |
| Warehouse facts | Appointment and payment measures, with the booked cost copied once | Fact keys | Refer to date, location, customer, staff, service, and status |
| Reporting result | Quarter, region, revenue, recognized cost, profit, volume, outcomes, utilization | Region and quarter | Built only from warehouse rows |

## 8. Business rules and validation rules

| ID | Business rule | Why it matters | Possible enforcement |
| --- | --- | --- | --- |
| BR-01 | Every account, customer, staff member, service, location, appointment, and payment has one identifier. | Prevents ambiguous records | Primary key |
| BR-02 | A customer profile belongs to one account. A staff profile belongs to one account and one location. | Fixes the person and the salon | Foreign key, required |
| BR-03 | An appointment belongs to one customer, one stylist, one service, one location, and one status. | Fixes the visit | Foreign keys, required |
| BR-04 | A payment belongs to one appointment, one payment method, and one recording account. | Prevents an orphan payment | Foreign keys |
| BR-05 | Account status is Active, Inactive, or Locked. Customer profile status is Active or Inactive. Contact preference is Email or Phone. | Limits allowed states | Check |
| BR-06 | A service duration is greater than zero. Current price and service cost are zero or greater. Booked price, booked cost, and booked duration follow the same rule. | Prevents a negative visit | Check |
| BR-07 | An appointment ends after it starts, and its length equals the booked duration. A schedule interval ends after it starts and does not cross midnight. | Prevents an impossible time range | Check |
| BR-08 | A service cost period ends after it starts. Each service has one current cost. | Keeps cost history unambiguous | Check and uniqueness |
| BR-09 | Region is stored on the location and is not derived from the state code. | Keeps New Brunswick, Atlanta, and Chicago in their stated regions | Required region |
| BR-10 | The booked price and booked cost stay on the appointment. A later service price or service cost does not change them. | Protects historical profit | Values written at booking |
| BR-11 | A stylist cannot have two occupied appointments in the same interval. No-show occupies the interval. Cancelled does not. Touching endpoints are allowed. | Protects the chair | Lock, then a current overlap read |
| BR-12 | A customer cannot have two appointments in the same interval, even with different stylists. | Protects the customer | Customer lock and overlap check |
| BR-13 | A status change must be one of the stored transitions allowed for that role. | Keeps the workflow in data | Transition table and procedure |
| BR-14 | A payment amount is greater than zero. Type is Charge or Refund. Status is Pending, Succeeded, Failed, or Voided. | Rejects an invalid payment | Check |
| BR-15 | A non-empty external payment reference is unique. More than one payment may omit the reference. | Stops a duplicate processor reference | Unique constraint, empty reference stored as null |
| BR-16 | Revenue is succeeded charge amounts. Succeeded refunds reduce revenue. Failed, pending, and voided payments add nothing. | Makes the report repeatable | Reporting calculation |
| BR-17 | Recognized cost is the appointment's booked cost only when the status is Completed. Cancelled, no-show, and not-yet-completed appointments contribute zero cost. A succeeded no-show fee is revenue with zero cost. | Stops cost from being counted on work that was not completed | Reporting calculation |
| BR-18 | Profit is net revenue minus recognized cost, for the appointment's location region and the calendar quarter of the appointment start. | Defines the manager's comparison | Reporting calculation |
| BR-19 | The daily dashboard uses the payment date for charge, refund, and net-revenue cards. It uses the appointment start for appointment counts. | Separates the daily screen from the quarterly report | Dashboard query |
| BR-20 | A core business change, including a direct SQL change, writes a temporal version. An administrator correction appends a note and does not rewrite a history row. | Keeps an audit trail | Triggers and correction procedure |
| BR-21 | A customer sees and changes only that customer's appointments. A stylist acts on assigned appointments. An administrator is not limited to one customer or stylist. | Enforces the role | Server authorization and procedure checks |
| BR-22 | The browser cannot submit a role or actor identifier as proof of identity. | Prevents role tampering | Session and request rejection |
| BR-23 | Generated staff schedules leave 13:00–14:00 uncovered for lunch. Schedule rows themselves cannot represent an overnight interval. | Matches the checked schedule policy | Seeded availability and the schedule time check |
| BR-24 | A warehouse version is acknowledged only after the warehouse transaction commits. Running the load again does not insert that version twice. | Makes the intraday copy safe to repeat | ETL receipt |

## 9. Security, entitlements, and auditing

| ID | Security requirement | Role affected | Protected action or data |
| --- | --- | --- | --- |
| SEC-01 | The system shall sign a person in with email and password and shall load the role from the account. | All roles | Login |
| SEC-02 | The system shall keep the session in an HTTP-only cookie and shall reject an unauthenticated request to a protected operation. | All roles | Session |
| SEC-03 | The system shall reject a customer who books, cancels, or views another customer's appointment. | Customer | Another customer's appointment |
| SEC-04 | The system shall reject a stylist who changes an appointment assigned to someone else. | Staff | Unassigned appointment |
| SEC-05 | The system shall reject a customer or stylist who calls an administrator operation, including a request that claims the administrator role. | Customer, staff | Administrator operation |
| SEC-06 | The system shall show the dashboard that matches the stored role. | All roles | Dashboard |
| SEC-07 | The system shall return screen metadata only for fields and actions the role may use. | All roles | Screen metadata |
| SEC-08 | The system shall allow only an administrator to append an appointment correction note. | Administrator | Correction |
| SEC-09 | The system shall record the actor, time, action, entity, and old and new values for a core business change. Password hashes are not shown in the audit view. | Administrator | Temporal history |
| SEC-10 | The system shall keep database privileges as a second layer behind the application session. | All roles | Procedures and grants |

Audit contents for a core change are the entity, the record identifier, the actor, the time, the action, the attribute, the old value, the new value, and the period for which that version was valid.

## 10. Reports and queries

| ID | Report or query | Business question | Required result | Likely features |
| --- | --- | --- | --- | --- |
| RQ-01 | Daily location dashboard | What happened at this salon on this local date? | Appointment counts by status, collected charges, refunds, net revenue, active staff, staff available that day, and open 15-minute intervals. Customers do not receive the staff-capacity measures. | Filtered aggregates for one location and date |
| RQ-02 | Metric drill-down | Which records make up one dashboard number? | The same rows the metric counted, one page at a time, with appointment or payment columns and a filter summary. | Join, filter, stable order, page |
| RQ-03 | Operational lists | Which appointments, schedules, or history rows match the signed-in person? | Paged rows for that customer, stylist, or administrator. | Role filter, order, page |
| RQ-04 | Operational summaries | How are schedule, revenue, workload, popular services, and cancellations summarized? | The existing operational views for those questions. | Joins and aggregates |
| RQ-05 | Quarterly region result | What revenue, recognized cost, and profit did each region produce in a quarter? | Year, quarter, region, revenue, recognized cost, profit, and appointment count. | Warehouse group and calculation |
| RQ-06 | Service volume | Which services were performed in each region? | Region, service, appointment count, and completed count. | Warehouse group |
| RQ-07 | Outcome rates | How often were appointments cancelled or marked no-show? | Region, year, quarter, counts, cancellation rate, and no-show rate. | Warehouse group |
| RQ-08 | Staff utilization | How much available time became completed service time? | Staff, region, quarter, available minutes, completed minutes, and utilization percent. | Warehouse calculation |
| RQ-09 | Performance evidence | Do the heavy operational reads use indexes on a 100,000-appointment set? | Captured MySQL 8 plans for daily appointments, payment revenue, and a deep page. | Execution plan |

The default page size is 25 rows. A client may request 1 to 100 rows. The offset starts at 0 and is rejected above 1,000,000. Appointment pages are ordered by start time and then appointment identifier. A deep offset remains available for the performance evidence. A production reader that must pass a very large offset should continue from the last start time and appointment identifier instead.

## 11. Assumptions and constraints

Assumptions:

- Each account has one role.
- Each scheduled appointment has one primary stylist.
- Each payment applies to one appointment.
- Region is an attribute of the location. The seeded comparison uses Northeast, Southeast, and Midwest.
- Status values are maintained through the status and transition tables.
- Generated demonstration schedules leave a lunch gap from 13:00 to 14:00 and do not create overnight shifts.
- The daily dashboard and the quarterly report answer different questions. The dashboard uses the payment date. The quarterly report uses the appointment start and the rules in BR-16 through BR-18.
- Fictional seed accounts exist for a customer, a stylist, and an administrator. The demonstration password is chosen in local setup and is not part of this document.

Constraints:

- The operational database is MySQL 8.
- The warehouse and reporting databases are DuckDB files.
- The application service is Node.js with Express.
- The project uses fictional sample data and does not store real card numbers.
- Documentation for this draft is Markdown under `docs/`.
- The midterm PDFs remain in `MidtermDocs/`.

## 12. Acceptance criteria

Actual pass or fail is recorded when the tests are run. This draft states the expected demonstration only.

| Requirement | Acceptance criterion | Evidence to show |
| --- | --- | --- |
| FR-01 | Insert and read an active account for each role. | Account rows and role names |
| FR-10, FR-11, FR-12 | Book a valid appointment. Reject a stylist overlap, a customer overlap, and accept appointments that only touch at an endpoint. | Procedure result and remaining rows |
| FR-13, FR-14 | Complete an allowed status change. Show that no-show still blocks the interval and cancelled does not. | Status row and a following booking attempt |
| FR-15, FR-16 | Record a positive succeeded charge. Reject amount 0, a missing appointment, and a repeated external reference. | Payment row and the rejected statements |
| FR-17, FR-18, SEC-05 | Sign in with email and password and receive the stored role. Repeat a protected administrator request from a customer session that submits `role: admin`. | Session response and HTTP 403 |
| FR-19, SEC-03 | As a customer, request another customer's appointment. | Rejection and no data from that appointment |
| FR-20, FR-21, RQ-01, RQ-02 | Open the daily dashboard and one metric. The metric value matches the paged drill-down total. | Dashboard response and drill-down pages |
| FR-22 | Request offsets 0, 25, and 50. Each request is a separate server read. | Three responses with those offsets |
| FR-23, FR-24 | Change a metadata label or rule, refresh, and see the generated form change. Submit a value the metadata rejects. | Screen before and after, and the server error |
| FR-25, FR-26, SEC-09 | Update an appointment, including a direct SQL change, and read the temporal history. Append an administrator correction and show that the prior history row is unchanged. | Audit view rows |
| FR-30 | Search a known appointment on the audit page as administrator and staff; inspect the actor, attribute changes and period; verify customer denial. | API evidence plus manual browser walkthrough (MAN-01 pending) |
| FR-27, FR-28, RQ-05 | Run the incremental load, change one appointment or payment, run it again, and show that the quarterly region result moved and the already loaded version was not inserted twice. | Warehouse run, watermark, and reporting rows |
| BR-10, BR-16, BR-17, BR-18 | Show that a later service cost does not change an earlier booked cost, and that profit follows the completed-visit and succeeded-payment rules. | Booked cost and quarterly profit |
| FR-29, RQ-09 | Load the 100,000-appointment set on an isolated database and show the captured plans. | `performance/latest.json` |
| BR-24 | Force a failure before acknowledgement and show that a later run can continue without duplicating committed facts. | ETL run status |

## 13. Requirement traceability

The technical design document maps the design scenarios. [Final traceability](FINAL_TRACEABILITY.md) maps each final functional ID to actual executable evidence and explicitly distinguishes the historical midterm IDs. [Latest verification](FINAL_INTEGRITY_FIXES.md) records the December 14 run; no new full database run is claimed by this documentation update.
