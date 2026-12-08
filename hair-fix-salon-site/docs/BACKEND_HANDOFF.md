# Backend handoff: tasks 1–6

The backend is implemented in `server/`. Start with [setup and scope](../../TASKS_1_2_3_README.md).

For the latest additive migration, use [tasks 4–6](../../TASKS_4_5_6_README.md). Daily cards and drill-downs share `server/drilldown.js`; `server/metadata.js` resolves and validates `ScreenDefinition`, `INDICATOR`, and `VALUE` for the reusable `assets/metadata-form.js` renderer. `setup:web` applies migration 002 and adds grid indexes after migration 001.

## Files to know

| File | Purpose |
| --- | --- |
| server/app.js | HTTP endpoints, authorization, CSRF/origin protection, error responses, static-page guards, request logs |
| server/auth.js | Login, persistent sessions, current role/account checks |
| server/security.js | Salted scrypt passwords, random session tokens, token hashing/comparison |
| server/database.js | Connection pool and per-request procedure context cleanup |
| server/dashboard.js | Role-scoped daily totals, capacity, and bounded appointment queries |
| server/validation.js | Input bounds, identity-field rejection, dates and DST validation |
| schema/migrations/001_web_sessions.sql | Session table and session-aware actor resolver |
| scripts/setup-web.js | Migration, restricted runtime account, fictional seed hash initialization |
| hair-fix-salon-site/assets/dashboard.js | Live metrics, date/location filters, paging, and status dialog |

Paths in the table are relative to the repository root.

## Coordinate before changing SQL

The original business procedure source remains in `schema/procedures.sql`. The web migration overrides only `sp_ResolveActor` after the base build. If procedures.sql is reapplied, rerun web setup afterwards.

The runtime account is `hfs_web`. Its trusted request context is `@hfs_web_session_hash`, validated against `WebSession`. Do not replace this with a browser-supplied user ID or role. The wrapper clears context on the same pooled connection after each call.

Any future history trigger should use the authenticated actor verified by this boundary. WebSession is authentication storage; it does not replace the required business temporal history tables.

## Next integrations

- Extend the implemented drill-downs and metadata only as new requirements need them; preserve server authorization and bounded pages.
- Add temporal history tables, a denormalized audit view, and a server-authorized audit endpoint.
- Keep warehouse/reporting reads separate from the operational daily metrics.
- Add tests for the original overlap concurrency and payment integrity issues before claiming they are fixed.

The new milestone test report is separate from the old 20-case SQL report. Record both honestly in final traceability.
