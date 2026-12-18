# Post-Final Responses

Team: Robert Martinez-Olivera and Yaswanth Gosukonda
Course: Database Systems Implementation, 01:198:437:01

The following is a document created after the final presentation has taken place based on further queries from the professor. The document will deal with the following aspects:
1. An explanation of your warehouse and reporting schemas and your refresh strategy.
2. The metadata alongside the forms, showing how the metadata generated the forms.

## Warehouse & Reporting Schemas + Refresh Strategy

### Warehouse schema
The warehouse uses DuckDB's columnar storage, which suits aggregate reporting over many records.

Our warehouse schema uses a star schema. Before getting into what this looks like, it is important to understand the business rationale. The salon’s live work happens in MySQL: booking a visit, changing a status, recording a charge or refund. Managers later need a different question answered, such as quarterly profit by region, service volume, cancellation and no-show rates, and staff utilization. Those questions are about events and the labels used to group them.

The events we measure are appointments and payments. Those are our facts: FactAppointment and FactPayment. One appointment fact row is one visit. One payment fact row is one charge or refund. They stay separate because one visit can have more than one payment, and because recognized cost belongs to the completed visit, not to each payment.

The labels around those facts are the dimensions: DimDate, DimLocation, DimCustomer, DimStaff, DimService, and DimAppointmentStatus. A fact row stores keys and measures. The dimension rows store the names, region, quarter, and status text used in reports.

We used a star schema because the operational MySQL design is built to run one booking safely, with normalized tables and many joins. A manager report should not have to rebuild the salon from those operational tables every time. A star keeps the numbers on the facts and the grouping labels on the dimensions, which matches the regional and quarterly questions. We also kept customer, staff, and service history on the dimensions, so a later name or price change does not have to rewrite every old visit.

The schema handles the main business problems in a technical way. FactAppointment.CostAmount stores the booked cost from the appointment, so an October haircut keeps the October cost after a November cost change. DimCustomer, DimStaff, and DimService are Type 2: a reported change adds a new dimension version with ValidFrom, ValidTo, and IsCurrent. DimLocation and DimAppointmentStatus are Type 1 and keep the current salon and status labels. DimDate turns an appointment or payment date into year and quarter. Each fact and dimension also keeps the original MySQL id, plus SourceSystem, LoadedAt, and SourceUpdatedAt, so a warehouse row can be traced back to the operational row.

A concrete example is appointment 1. In MySQL this is a completed haircut on 2026-10-20 for Alex Morgan with Riley Chen at the Northeast salon, booked price 45.00 and booked cost 18.00, plus a succeeded 45.00 charge. In the warehouse, FactAppointment stores appointment 1 with DateKey 20261020, location, customer, staff, service, and status keys, price 45, duration 45, and cost 18. FactPayment stores the 45.00 succeeded charge and leaves cost empty. The dimensions supply the labels: 2026 quarter 4, Northeast, Alex Morgan, Riley Chen, Haircut, and Completed.

The same DuckDB file also contains load tables such as RawChange, EtlControl, and EtlRun, and helper views such as src_Appointment and current_Appointment. Those objects support copying MySQL versions into the star. They are not themselves facts or dimensions.

The current schema still has limits. Location and status are Type 1, so a later region or status-name change updates the current dimension row. The appointment fact keeps the current visit state, not every earlier status. Staff schedule is copied for utilization, but it is not modeled as its own star fact. Fact-to-dimension links are logical keys in DuckDB. A later improvement would be Type 2 location history, a schedule or capacity fact, and declared or checked fact-to-dimension relationships.


### Reporting schema

The business questions surrounding the reporting shcema are quarterly revenue, recognized cost, and profit by region, plus service volume, cancellation and no-show rates, and staff utilization. Those answers have to come from the warehouse. The daily dashboard is a different question: it uses the operational database and the payment date. The quarterly report uses the appointment start, succeeded charges minus succeeded refunds, and booked cost only when the visit is completed.

The reporting schema is a second DuckDB file, reporting/hair_fix_reporting.duckdb. It attaches the warehouse read-only and stores report tables that are already grouped for a BI-style read. ReportWindow stores the date range being reported. AppointmentSummary is the working table: one row per appointment in that window, with date, quarter, region, service, staff, status, booked minutes, net revenue, and recognized cost. From that summary the refresh builds QuarterlyRegion, ServiceVolume, OutcomeRates, and StaffUtilization. RefreshStatus records when reporting was rebuilt, which warehouse run it used, and the report window. npm run reporting:pull reads these tables and stands in for a Power BI pull.

A concrete example is appointment 1 again. After the reporting refresh, AppointmentSummary stores that visit as 2026-10-20, quarter 4, Northeast, Haircut, Riley Chen, Completed, 45 booked minutes, net revenue 45, and recognized cost 18. This appointment contributes revenue 45, recognized cost 18, and profit 27 to Northeast 2026 Q4 in QuarterlyRegion; the quarterly totals also include the other appointments in that group. A manager can read that quarterly row without joining warehouse facts and dimensions.

A few limits however are the following: Report tables are rebuilt result sets and do not declare primary keys. Each refresh replaces the tables in full, even if only one appointment changed. Utilization still depends on copied schedule rows in the warehouse, because the star has no capacity fact. The website Reports page explains the commands and does not display these live totals. In hindsight, the reporting layer could keep declared keys, refresh only changed quarters, and publish the same tables on the administrator Reports page.


### Refresh strategy

The refresh strategy exists because the warehouse and reporting files are copies. After a booking, cancellation, or payment in MySQL, those copies stay stale until a refresh runs. The business need is an intraday update: copy only what changed, do not insert the same version twice, keep a failed run from leaving a half-written warehouse, and show how far behind the reports are.

The strategy has two steps. First, the warehouse sweep copies unacknowledged MySQL version rows into RawChange, rebuilds the dimensions and facts, reconciles appointment counts, payment counts, and net revenue, and records the run in EtlRun and EtlControl. A version is acknowledged in MySQL EtlReceipt only after the warehouse commit. If the commit succeeded and the acknowledgement failed, the run is ACK_PENDING and can be retried without duplicating the fact. Second, the reporting refresh rebuilds the reporting tables from the warehouse and writes RefreshStatus. npm run etl:sweep does the warehouse step, npm run reporting:refresh does the reporting step, and npm run intraday does both in that order. In this project the refresh is on demand. The same command could be scheduled every 5 to 15 minutes, but this repository does not install that schedule.

A concrete example is a new payment on an existing appointment. The payment is saved in MySQL and a PaymentTransactionVersion row is written. The next npm run intraday copies that unacknowledged version, updates FactPayment, advances the payment watermark, rebuilds AppointmentSummary and QuarterlyRegion, and writes a new RefreshStatus row with the warehouse run id and load time. A second run with no new salon changes extracts zero rows and leaves the facts unchanged.

Nothing runs the refresh unless someone starts the command, so reports can lag until that happens. Reporting is a full rebuild after every successful sweep. The website does not start the refresh. In hindsight, a scheduled intraday job, a reporting refresh that updates only changed periods, and a visible last-refresh time on the Reports page would make the lag easier to manage.



## Metadata Alongside the Forms

### Visual examples from the running application

These screenshots were captured on December 18, 2026 using the real application at commit `0060acc`, a separate MySQL 8 test database, and a signed-in Customer account. They are not mockups. The future appointment date in the status example is an isolated test fixture, not a real customer's booking. The metadata rows used for these examples are included in [metadata.json](docs/evidence/post-final-metadata/metadata.json).

#### Booking: metadata and the generated form

The following `INDICATOR` rows generate the customer-visible fields shown below. `1` means required; `0` means optional. Fields are displayed in their metadata order.

| FieldKey | Label | DataType | RequiredFlag | ValueSource | MaxLength |
|---|---|---|---|---|---|
| locationId | Salon location | select | 1 | locations | — |
| serviceId | Service | select | 1 | services | — |
| staffId | Stylist | select | 1 | staff | — |
| appointmentDate | Preferred date | date | 1 | none | — |
| startTime | Available time | select | 1 | slots | — |
| notes | Notes (optional) | textarea | 0 | none | 500 |

![Customer booking form generated from the metadata rows above](docs/evidence/post-final-metadata/booking.png)

For example, the service `VALUE` row with `ScreenKey='booking'`, `FieldKey='serviceId'`, `ValueKey='1'`, and `Label='Haircut'` allows Haircut to appear when that service is active. Staff and time options are loaded after the relevant selections. The `customerId` indicator is visible only to Administrators, so it does not appear in this Customer screenshot.

#### Change metadata, reload, and see the form change

We temporarily changed only the booking notes indicator in the isolated test database, clicked **Reload form**, and captured the result. No HTML or renderer code was changed.

| Metadata column | Before | After |
|---|---|---|
| Label | Notes (optional) | Visit code |
| RequiredFlag | 0 | 1 |
| MaxLength | 500 | 4 |

![Same booking form after the notes metadata changes to required Visit code with a four-character limit](docs/evidence/post-final-metadata/booking-changed.png)

The generated field now says **Visit code**, has the required marker, and contains the four-character example `AB12`. Browser assertions also checked that the input's `required` property is true and its `maxlength` attribute is `4`. The original metadata was restored after capture. This change illustrates rendering from metadata, not a new business feature.

#### Status: metadata and the generated workflow form

| Metadata source | Relevant row or rule | Effect on the form |
|---|---|---|
| INDICATOR | `appointment-status / status`: label `New status`, type `select`, required `1`, source `workflow` | Generates the required status dropdown |
| VALUE | `appointment-status / status / Cancelled`, active `1` | Provides the Cancelled option, subject to workflow permission |
| AppointmentStatusTransition | Customer transition from Scheduled to Cancelled; reason required | Limits this customer's action and requires a reason |
| INDICATOR | `appointment-status / reason`: type `textarea`, maximum length `500`; `RequiredWhen={"field":"status","optionFlag":"requiresReason"}` | Generates the Reason box and makes it required when Cancelled is selected |

![Generated customer status dialog with Cancelled selected and the required Reason field](docs/evidence/post-final-metadata/status.png)

The screenshot shows the customer's Actions dialog for a Scheduled appointment. Selecting Cancelled makes Reason required; a browser assertion checked that requirement. The example was captured before Save change, so no cancellation was submitted during this capture. Server-side metadata validation and the stored procedure still check permissions and workflow when a user saves.

The capture verifies form rendering and the shown required/length properties; it is not a replacement for the full regression test suite. Keep this Markdown file and the `docs/evidence/post-final-metadata` folder together in the Canvas ZIP so the relative image links work.

### Metadata tables
The screen metadata lives in MySQL. ScreenDefinition names each generated screen, stores its title, and lists the roles that may open it. The two screens are booking, allowed for customers and administrators, and appointment-status, allowed for customers, staff, and administrators. INDICATOR stores one field on one screen: field key, label, control type, required flag, visible and editable roles, minimum and maximum, length limit, optional pattern, option source, conditional-required rule, display order, active flag, and effective dates. VALUE stores an allowed choice for a field, with its own label, order, active flag, and effective dates. Booking also uses live salon tables for some choices: active locations, qualified staff, and available times. The status form also uses AppointmentStatusTransition, which stores which status may follow another, which role may make that change, and whether a reason is required. Together these rows are the metadata required to build the two forms. The booking form needs the booking screen row, the booking indicators for location, service, stylist, date, time, optional notes, and administrator-only customer ID, plus the booking service values. The status form needs the appointment-status screen row, the status and reason indicators, the status values, and the workflow transitions for the current appointment and role. These definitions are seeded in schema/migrations/002_screen_metadata.sql.


### Booking form
The booking form is the Book page in hair-fix-salon-site/book.html. That page does not contain the location, service, stylist, date, time, customer ID, or notes controls. It only contains an empty container, data-metadata-fields, plus the Reload form and Book appointment buttons. When a signed-in customer or administrator opens the page, hair-fix-salon-site/assets/booking.js asks the server for the booking screen. The server, in server/metadata.js, reads the active booking indicators and values, hides fields the role may not see, and fills each select from its value source. Location choices come from active locations. Service choices are the intersection of active services and booking VALUE rows. Stylist choices appear after a location and service are chosen, and only for qualified active staff at that salon. Time choices appear after stylist and date are chosen, from the availability procedure. The date field cannot be earlier than today in the salon time zone. Notes are optional and limited to 500 characters. An administrator also sees the required Existing customer ID field; a customer does not. hair-fix-salon-site/assets/metadata-form.js then creates the labels, required markers, inputs, and select options from that metadata. If an owner later changes a booking indicator, such as the notes label or maximum length, Reload form shows the new control without an HTML edit. The server validates the submitted booking with the same metadata before sp_BookAppointment runs.


### Status form
The status form is the Actions dialog on the customer, staff, and administrator dashboards, for example hair-fix-salon-site/admin-dashboard.html. The dialog HTML also has an empty data-metadata-fields container, a Save change button, and a Close button. It does not hard-code Complete, Cancelled, or No-show buttons. When the user opens Actions, hair-fix-salon-site/assets/dashboard.js asks the server for the appointment-status screen for that appointment. The server loads the status and reason indicators, then offers only the status values that are both in VALUE and allowed by AppointmentStatusTransition for the appointment’s current status and the signed-in role. A customer on a Scheduled visit is offered Cancelled. Staff or an administrator on that same visit may also be offered Confirmed or No-Show. Reason is optional until the chosen status has RequiresReason, at which point the metadata rule makes Reason required. The same generic renderer in metadata-form.js builds the New status select and the Reason box. The server again validates the submitted status and reason against that metadata, and the status procedure still enforces ownership and the stored workflow.

### How the metadata generated the forms
The generation path is the same for both screens. The HTML supplies an empty form body. The browser calls GET /api/v1/metadata/screens/:screenKey. server/app.js requires a signed-in session, and server/metadata.js loads ScreenDefinition, INDICATOR, and VALUE, filters by role and effective dates, and attaches the allowed options. metadata-form.js turns each returned field into a label and a control: a select, date, number, text, or textarea, with required markers and length limits taken from the indicator. On submit, the browser sends the field values, and the server rebuilds the screen from metadata and rejects a missing required field, an overlong note, a hidden field, or a status the workflow does not allow. The earlier statement that the forms were hard-coded was true of the midterm prototype and the submitted ZIP, where booking fields and status actions were written into the page. It is not true of the current booking and status fields. Those field lists now come from the metadata tables. What remains in code is the page shell, the generic renderer, the known booking and status payload names, and the server adapters that load locations, staff, slots, and workflow choices. Adding a brand-new kind of business field would still need a deliberate backend change, but changing a label, required flag, length, or allowed value on these two screens is a metadata change.
