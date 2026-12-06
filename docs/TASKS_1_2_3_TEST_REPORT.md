# Tasks 1–3: implementation and test report

**Team:** Robert Martinez-Olivera and Yaswanth Gosukonda  
**Run date:** December 5, 2026 (US/Eastern)  
**Base source:** `-database-implementation-2026-Robert-main (1).zip`  
**Base ZIP SHA-256:** `bb99364c063c03af03095f0dcbb52624154211888e6906099ce5321fe9f1df74`  
**Runtime:** Node.js 22.14.0; MySQL Community Server 8.4.11  
**Database used:** Separate local MySQL 8.4 container containing the submitted ODS and fictional test fixtures  
**Git commit:** Not yet assigned; this update has not been committed or pushed. Record the reviewed commit when merging it.

## Results

| Check | Actual result | Evidence |
| --- | --- | --- |
| Unit tests | 7 passed, 0 failed, 0 skipped | [Raw unit output](evidence/tasks123-unit.tap) |
| MySQL integration tests | 18 passed, 0 failed, 0 skipped | [Raw integration output](evidence/tasks123-integration.tap) |
| Browser scenarios | 7 scenario groups passed | [Browser output](evidence/tasks123-browser.txt) |
| Repeat web setup | Passed; 0 additional demo hashes initialized | Setup repeated successfully against the populated isolated database |
| Desktop/mobile inspection | Passed after correcting a mobile layout overflow | [Desktop](evidence/admin-desktop.png), [mobile](evidence/admin-mobile.png) |

The browser run used the real Node service and MySQL database, not an in-memory repository stub. It created an appointment, navigated away, found the saved appointment, cancelled it through the GUI, and confirmed the refreshed row showed Cancelled. Fixtures used the date printed in the integration log: `2089-01-12`. Future dates keep test bookings outside the original sample appointments.

## Scope and traceability

These are milestone requirement IDs, to be reconciled with the final FRD's IDs later.

| ID | Requirement | Implementation | Verification |
| --- | --- | --- | --- |
| WEB-01 | Existing GUI communicates with the MySQL ODS through an application service | `server/app.js`, `server/database.js`, frontend API client | Health test, catalog browser scenario, booking integration/browser scenarios |
| WEB-02 | Authenticate with a real stored password hash | `server/security.js`, `server/auth.js`, setup seed initialization | Salt/password unit test, wrong-password integration test, browser sign-in |
| WEB-03 | Enforce roles on the server using authenticated identity | Server `allow` middleware, session loader, page guards | Customer/admin rejection, forged cookie and role tampering tests, browser 403 |
| WEB-04 | Restrict customers to their own records and staff to assigned records | `appointmentScope`, `ownedAppointment`, database procedure checks | Scoped daily metrics/grid tests and unauthorized modification tests |
| WEB-05 | Expiry, logout, account status, role and password changes invalidate or restrict access | `WebSession`, auth loader, cookie handling | Expiry/logout, account disabling, role/password change tests |
| WEB-06 | Protect mutations from cross-site requests and forged actor fields | Origin/content-type checks, CSRF token, identity-field validation | CSRF/cross-origin/actor integration test and validation unit test |
| WEB-07 | Execute business writes through the existing transactional procedures | `withActor`, session-aware `sp_ResolveActor`, booking/status/reschedule handlers | Persistent booking, authenticated history, invalid transition rollback, SQL grant/context tests |
| WEB-08 | Display live daily operational metrics with date/location filters | `server/dashboard.js`, `assets/dashboard.js`, three portal pages | Counts, refunds/net revenue, capacity and role-scope integration tests; browser date filter |
| WEB-09 | Display loading, error, empty, and refreshed states | Dashboard/client JavaScript | Browser successful-load/error capture and manual desktop/mobile inspection; dedicated outage simulation remains unrun |
| WEB-10 | Bounded selected-day appointment reads | LIMIT/OFFSET query and Previous/Next controls | Page-boundary/injection unit tests and distinct-page integration test |
| WEB-11 | Structured operational logs without credential disclosure | Request middleware and sanitized errors | Request log integration test |

## Security evidence

- Requests without a valid session cannot read protected APIs.
- Changing a login body to claim an administrator role is rejected.
- Adding `role=Administrator` to a customer's request does not grant access.
- Direct navigation to the administrator page is blocked for customers.
- The response contains no password hash.
- Cookies are HttpOnly and SameSite=Strict in the local HTTP test. Secure is enabled by configuration for HTTPS; HTTPS deployment itself was not tested here.
- Customer and unassigned-staff modifications fail before a business write.
- The runtime database account cannot update Appointment directly or execute the internal helper that accepts a role argument.
- Calls without validated web-session context fail, and the context is cleared after procedure use.
- Disabling an account, changing its role, changing its password, expiring a session, and logging out are covered by tests.

## Live dashboard evidence

Integration fixtures had five appointments in different statuses, a $100 succeeded charge, a $20 succeeded refund, and a $500 failed charge. The API returned five appointments and $80 net revenue; the failed payment was excluded. A subsequent procedure-created booking increased the appointment count to six.

The browser checked the original sample day `2026-10-20`: one completed appointment and $70 net revenue. That total includes a separate $25 deposit collected that day, so it correctly differs from the single appointment's $45 booked price.

## Limits of this evidence

- This is **not** the missing rerun of all 20 original SQL test cases. That work remains on the final checklist.
- Sequential overlap rejection passed. Simultaneous booking concurrency was not established by this run and still needs the dedicated two-session test/fix.
- Payment table integrity defects identified in the earlier feedback were not changed by this milestone.
- The current history table is still the old event-style AppointmentHistory. The required temporal history tables and audit query screen remain open.
- A bounded selected-day grid is implemented, but clicking every metric into its own filtered drill-down is later work.
- The workflow-based status dialog is implemented; INDICATOR/VALUE-driven forms are not.
- Warehouse, incremental ETL, reporting database, large-data performance tests, and final document updates remain open.
- The repeat setup check ran against the isolated copy. No change was applied to the existing Workbench database or the shared GitHub repository.
- Production HTTPS, multi-process rate limiting, registration/password reset, and a full production deployment were not tested.

Use the exact dependency lockfile, rerun the tests on the merged source, and record the final Git commit and actual results before claiming final-project acceptance.
