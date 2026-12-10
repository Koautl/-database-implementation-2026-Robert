# Connected website API

Base path: `/api/v1`. Requests use JSON. The site and API share one origin.

## Authentication

`POST /auth/login` accepts only credentials:

```json
{"email":"alex.morgan@example.test","password":"your configured demo password"}
```

The server loads the role from MySQL, sets the HttpOnly session cookie, and returns:

```json
{
  "authenticated": true,
  "user": {
    "userId": "1",
    "email": "alex.morgan@example.test",
    "firstName": "Alex",
    "lastName": "Morgan",
    "role": "Customer",
    "customerId": "1",
    "dashboardUrl": "/customer-dashboard.html"
  },
  "csrfToken": "session-specific token"
}
```

The exact user object also includes safe profile fields such as phone and staff/location IDs where applicable. It never includes a password/hash. Roles are `Customer`, `Staff`, or `Administrator`.

`GET /auth/session` returns the validated current session and CSRF token. `POST /auth/logout` deletes that session and returns 204.

All authenticated writes require the `X-CSRF-Token` header and the session cookie. Role/actor fields supplied in a write body are rejected. Query parameters do not override session identity.

## Endpoints

| Method and path | Authorization and behavior |
| --- | --- |
| GET /services | Public active service list |
| GET /staff?serviceId=1&locationId=1 | Public active, qualified staff; returns names and service-related profile information only |
| GET /locations | Authenticated; staff receive only their assigned location |
| GET /availability?serviceId=1&date=2026-12-15&locationId=1 | Customer/admin; optional staffId; calls existing availability procedure |
| POST /appointments | Customer/admin; calls booking procedure and returns 201 with appointmentId/persisted |
| GET /dashboard/daily?date=2026-12-15&locationId=1 | All authenticated roles, scoped to their permitted records |
| GET /dashboard/drilldown?metric=noShows&date=2026-12-15&locationId=1&limit=25&offset=0&sort=asc | Matching metric records; same role scope, maximum 100 rows per page |
| GET /metadata/screens/booking?locationId=1&serviceId=1&staffId=1&appointmentDate=2026-12-15 | Customer/admin screen definition with dependent choices |
| GET /metadata/screens/appointment-status?appointmentId=1 | Owned/assigned/admin appointment; generated status/reason fields and allowed workflow choices |
| GET /admin/overview | Administrator-only alias for daily metrics |
| GET /customer/dashboard | Customer-only alias for daily metrics |
| GET /appointments?date=2026-12-15&locationId=1&limit=25&offset=0 | Authenticated, role-scoped, stable date/ID ordering |
| GET /staff/schedule | Staff/admin alias for the paged selected-day appointment list |
| GET /appointments/:id/transitions | Only an authorized appointment owner/assigned staff/admin; returns permitted workflow transitions |
| PATCH /appointments/:id/status | Authorized user; calls existing status-change procedure |
| PATCH /appointments/:id/reschedule | Authorized user; calls existing reschedule procedure |
| GET /audit?entityType=Appointment&entityId=15&limit=25&offset=0 | Staff or administrator. Optional filters: `from`, `to`, `action`, `attribute`, `changedBy`. Customers receive 403. `locationId`, `role`, and `userId` are rejected. |

Health is at `GET /api/health` (outside the v1 prefix). It checks ODS/session-table connectivity and named time-zone conversion. Unknown API routes return 404. Metadata and temporal audit endpoints are implemented; warehouse reporting endpoints are not.

## Booking body

```json
{
  "serviceId": "1",
  "staffId": "1",
  "locationId": "1",
  "appointmentDate": "2026-12-15",
  "startTime": "15:00",
  "notes": "Optional notes"
}
```

The customer ID is derived from a customer's session. Administrators must supply `customerId` for an existing customer. The generated form selects a specific stylist before loading available times. The server reloads metadata and rejects unknown, hidden, read-only, and invalid fields before calling the procedure. The server checks the stylist/location match, and the procedure enforces booking policy.

## Status and reschedule bodies

Status:

```json
{"status":"Cancelled","reason":"Plans changed"}
```

Reschedule:

```json
{"appointmentDate":"2026-12-16","startTime":"15:00","staffId":"1","reason":"New time requested"}
```

Dates/times are salon-local wall times, matching the existing ODS. Ambiguous/nonexistent daylight-saving booking times are rejected. Status names must match the database, including `No-Show`.

## Daily summary and paged rows

Daily summaries contain `date`, `location`, `scope`, `refreshedAt`, and `metrics`. Metric definitions are in [the setup guide](../../TASKS_1_2_3_README.md#dashboard-definitions).

Appointment pages contain `items`, `limit`, `offset`, `hasMore`, and `date`. The default page size is 25; the maximum is 100. Queries read at most limit + 1 rows to establish hasMore, then return at most limit rows. There is no full-table fetch into the browser.

IDs may be strings to preserve BIGINT precision. DECIMAL prices in appointment/catalog rows are serialized as strings; daily numeric display totals are formatted by the UI.

The new `/dashboard/drilldown` route reads at most `limit` result rows, plus a separate SQL aggregate in the same read-only snapshot. It returns `metric`, `title`, `columns`, `items`, `totalCount`, `value`, `unit`, `limit`, `offset`, `hasMore`, `sort`, `date`, `location`, `scope`, and `refreshedAt`. Money `value` is a sum, not `totalCount`. Unknown metrics/sorts and invalid page bounds return 400. Customers cannot query staff-capacity metrics (403).

Metadata responses contain `screenKey`, `title`, `fields`, and `fetchedAt`. Field definitions include labels, type, constraints, visibility-filtered editable state, and resolved options. Dependent booking query keys are `locationId`, `serviceId`, `staffId`, and `appointmentDate`; status metadata requires `appointmentId`. Data comes from active/effective indicators/values and fixed server adapters. Validation is repeated on the server for every booking/status write. Validation errors use `METADATA_VALIDATION`; stale slots/transitions return 409. The old transitions endpoint is now filtered through the same metadata.

## Errors

```json
{"code":"BUSINESS_RULE","message":"The requested operation is not allowed","requestId":"server-generated ID"}
```

Common statuses: 400 invalid input/identity fields, 401 no valid session, 403 forbidden/CSRF failure, 404 missing or inaccessible record, 409 procedure/business conflict, 415 wrong content type, 429 login throttling, and 503 database unavailable. A 500 response does not reveal SQL or credentials.

Response details such as `fieldErrors` from the old proposed contract are not currently implemented. Rescheduling is an API feature; a GUI form remains future work.
