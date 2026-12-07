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
| GET /admin/overview | Administrator-only alias for daily metrics |
| GET /customer/dashboard | Customer-only alias for daily metrics |
| GET /appointments?date=2026-12-15&locationId=1&limit=25&offset=0 | Authenticated, role-scoped, stable date/ID ordering |
| GET /staff/schedule | Staff/admin alias for the paged selected-day appointment list |
| GET /appointments/:id/transitions | Only an authorized appointment owner/assigned staff/admin; returns permitted workflow transitions |
| PATCH /appointments/:id/status | Authorized user; calls existing status-change procedure |
| PATCH /appointments/:id/reschedule | Authorized user; calls existing reschedule procedure |

Health is at `GET /api/health` (outside the v1 prefix). It checks ODS/session-table connectivity and named time-zone conversion. Unknown API routes return 404; metadata/audit/reporting endpoints have not been implemented in this milestone.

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

The customer ID is derived from a customer's session. Administrators must supply `customerId` for an existing customer. Selecting a time from the availability response supplies the actual stylist even when the user chose “No preference.” The server checks the stylist/location match, and the procedure enforces booking policy.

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

## Errors

```json
{"code":"BUSINESS_RULE","message":"The requested operation is not allowed","requestId":"server-generated ID"}
```

Common statuses: 400 invalid input/identity fields, 401 no valid session, 403 forbidden/CSRF failure, 404 missing or inaccessible record, 409 procedure/business conflict, 415 wrong content type, 429 login throttling, and 503 database unavailable. A 500 response does not reveal SQL or credentials.

Response details such as `fieldErrors` from the old proposed contract are not currently implemented. Rescheduling is an API feature; a GUI form remains future work.
