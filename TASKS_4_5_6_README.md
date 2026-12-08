# Tasks 4, 5, and 6: drill-downs, paging, and generated forms

Robert Martinez-Olivera and Yaswanth Gosukonda

This update builds on the connected website. Every daily metric opens the records behind it, grids fetch one page at a time, and the booking/status forms come from MySQL metadata. The plain black-and-white layout stays the same.

## Set it up

Use Node.js 22.14+ and the existing MySQL 8 ODS. For a fresh installation, follow [the base setup guide](TASKS_1_2_3_README.md) first. Do not rerun the destructive full build on a database you want to keep.

For an existing tasks 1–3 installation:

```bash
npm ci
npm run setup:web
npm start
```

Keep your local `.env` credentials. `setup:web` uses the owner login only during setup. It applies `001_web_sessions.sql`, then `002_screen_metadata.sql`, checks/adds four grid indexes, and grants the runtime account read-only access to metadata. The running application still cannot directly modify appointments or metadata.

The metadata migration is additive. Running setup again preserves edited metadata labels, rules, allowed values, business records, and real password hashes. Missing seed definitions/values are inserted; existing rows are not reset. SQL DDL commits implicitly in MySQL, so a failed setup is not an atomic rollback; correct the cause and rerun. This is not the complete versioned migration system in checklist section 18.

Open the server URL, normally `http://localhost:3000`, not an HTML file. No new dependency or separate database engine is needed for this update.

`TASKS_1_2_3_FILES.sha256` describes the historical tasks 1–3 ZIP, not the updated working tree. The legacy-named packaging script now creates `Hair_Fix_Salon_Tasks_1_to_6_Web_Update.zip` with a new `WEB_UPDATE_FILES.sha256` manifest and both migrations.

## What changed

### 4. Metric drill-downs

Every displayed metric has a **View records** action. The selected card is outlined and the page moves to its grid. Date, location, and role scope are retained. The grid has a title, filter summary, loading/empty/error states, and Retry.

| Metric | Rows behind the number |
| --- | --- |
| Appointments and each appointment status | Appointments starting on the selected salon-local date |
| Collected charges / refunds | Succeeded transactions of that type on the selected payment date |
| Net revenue | Succeeded charges and refunds; refunds have negative contributions |
| Active staff | Current active staff/accounts at the location; this is not a historical roster |
| Staff available that day | Distinct active staff with at least one schedule-permitted 15-minute interval |
| Open 15-minute intervals | Those intervals with no overlapping non-cancelled appointment |

Money cards reconcile to the **sum of contributions**, not the number of transaction rows. Staff and appointment cards reconcile to row counts. Quarter-hour rows are capacity units, not guarantees that a full service will fit. No-show appointments continue to occupy time under the existing dashboard policy. Customers see their own appointments/payments; staff see their assigned records and own capacity; administrators see the selected location.

`server/drilldown.js` defines shared predicates for both cards and drill-downs. Each grid's aggregate and page use one read-only repeatable-read snapshot. Cards and grids are separate HTTP requests, so a concurrent booking can make their refresh timestamps differ; refresh again to compare a stable dataset.

### 5. Paging

The GUI requests 25 rows per page. The API accepts `limit=1..100`, `offset=0..1000000`, and `sort=asc|desc`. A new SQL `LIMIT/OFFSET` query runs for each page; the browser never downloads the complete grid and slices it.

Each response includes `items`, `columns`, `limit`, `offset`, `hasMore`, `totalCount`, the metric's `value`, `unit`, and filter context. Sort orders have unique tie-breakers: appointment time/ID, payment time/ID, staff ID, or interval start/staff ID. Next/Previous is disabled while loading. Filter/sort/metric changes reset the offset. Old responses are ignored if a newer selection exists.

New indexes:

- `idx_Web_LocationStartID`: selected location/date appointments in stable order.
- `idx_Web_LocationStatusStartID`: status-specific location/date reads.
- `idx_Web_PaymentStatusDateID`: succeeded payment-date reads with a transaction-ID tie-breaker.
- `idx_Web_StaffLocationActive`: active staff by location.

Existing customer/staff calendar indexes remain. Large-data `EXPLAIN ANALYZE`, keyset pagination, and the 100,000-appointment performance commitment remain separate work. A single test fixture has 66 appointments so three pages are visible; it is not the final scale dataset.

### 6. Metadata-generated forms

`ScreenDefinition` enables a screen and lists its allowed roles. Literal `INDICATOR` and backtick-quoted `VALUE` tables define fields and choices. We used those names from the assignment, but exact class-example naming still needs confirmation with Prof. Lau.

Each indicator stores the field key, label, control/data type, required flag, visible/editable roles, numeric bounds, length, optional full-match regular expression, option source, conditional-required rule, order, active flag, and UTC effective period. VALUE rows hold allowed keys/labels/order and active/effective periods.

The generic `assets/metadata-form.js` renderer creates both:

- The booking form: location, service, stylist, date, available time, optional notes, and administrator-only customer ID.
- The appointment status form used by staff/admin and eligible customers: status and reason.

Booking service choices must be active in both `Service` and `VALUE`. Staff and times come from qualified active staff and the existing availability procedure. Users now select a specific stylist before choosing a time. A new service must also be given a booking VALUE row (rerunning setup adds missing seed values).

Status choices are the intersection of `VALUE` and the appointment's permitted `AppointmentStatusTransition` rows for the authenticated role. `RequiresReason` supplies the conditional-required rule. This is a generated select-and-submit control rather than separate hard-coded Complete/No-show buttons.

The server reloads the same metadata and validates every booking/status request. Hidden, read-only, inactive, unknown, out-of-range, and disallowed values are rejected. Database procedures still enforce business rules and ownership. The metadata endpoint also checks the authenticated role and appointment ownership; browser role claims do not grant access.

Metadata is configuration, not executable code. Option sources are fixed server adapters, never SQL entered in a row. The implemented screens map to known booking/status payloads; adding a new business field or a new kind of operation still needs a deliberate backend/schema change. This is not a generic no-code system for every future screen. Regular expressions are owner-maintained JavaScript full-match rules, not untrusted user input. No web metadata-editing admin screen is included.

## Short demo

1. Sign in and select a date with records. Click No-shows, then Net revenue. Compare each number with its rows or signed contribution total.
2. On a date with more than 50 appointments, open the browser Network panel and use Next twice. Show `offset=0`, `25`, and `50` with `limit=25`.
3. In a **disposable demonstration ODS**, use an owner SQL connection to run the metadata example below. Open Book and click Reload form. The label, required marker, and maximum length change without editing HTML.
4. Submit an overlong value directly to the API to demonstrate that the server rejects it too. Restore the metadata when finished.
5. Open Actions on a Scheduled appointment and choose Cancelled. The workflow makes Reason required. Save and show the updated status and dashboard.

Example owner-only metadata change, with the original values saved in the same SQL session:

```sql
USE hair_fix_salon;
SELECT Label, RequiredFlag, MaxLength INTO @old_label, @old_required, @old_length
FROM INDICATOR WHERE ScreenKey = 'booking' AND FieldKey = 'notes';

UPDATE INDICATOR SET Label = 'Visit note', RequiredFlag = 1, MaxLength = 40
WHERE ScreenKey = 'booking' AND FieldKey = 'notes';
-- Reload the booking form and demonstrate the change.

UPDATE INDICATOR SET Label = @old_label, RequiredFlag = @old_required, MaxLength = @old_length
WHERE ScreenKey = 'booking' AND FieldKey = 'notes';
```

## Tests

Use a separate test MySQL server with the existing demo users initialized. Never run fixture tests against a database containing real customer data. Tests add fictional records and temporarily change metadata, restoring those changes in `finally` blocks. A forcibly killed test may require restoring metadata or rebuilding the disposable ODS. Test suites that edit shared metadata must run **sequentially**, not in parallel.

```bash
npm test
ALLOW_INTEGRATION_WRITES=1 npm run test:integration
ALLOW_INTEGRATION_WRITES=1 npm run test:tasks456
npx playwright install chromium
ALLOW_INTEGRATION_WRITES=1 npm run test:tasks456:browser
```

Set `NODE_ENV=development` explicitly if your shell exports production mode. The browser suite starts/stops its own loopback app, adds a 66-row fixture, and prints the fixture date. It leaves fictional business rows in the disposable ODS for inspection. Screenshots are generated in ignored `test-artifacts/`. Selected screenshots and sanitized output are checked in under `docs/evidence/`.

See [test results and traceability](docs/TASKS_4_5_6_TEST_REPORT.md). These are additional application tests, not the outstanding rerun of all 20 original SQL tests.

## Still separate

Temporal audit tables/screen (task 7), columnar warehouse/ETL/reporting (8–11), final scale data/performance, legacy ODS integrity fixes, final FRD/TDD/ERD updates, and teammate clean-install verification remain open. This update does not claim the final project is complete.
