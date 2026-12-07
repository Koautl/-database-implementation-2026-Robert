# Hair Fix Salon website

The existing HTML/CSS/JavaScript frontend now runs through the Node.js service in `server/` and reads/writes the MySQL ODS.

Follow [setup instructions](../TASKS_1_2_3_README.md) from the repository root. Run `npm start` and open `http://localhost:3000`. Opening these HTML files directly is not supported.

Connected features: login/logout, server-side authorization, service catalog, availability, booking, daily role-scoped dashboards, paged appointments, and workflow-permitted status changes.

The server chooses the user's role from MySQL. Hiding buttons in JavaScript is not an authorization check. No mock fallback is used; connection failures are displayed.

The reports page remains a labeled preview. Warehouse reporting, temporal audit queries, INDICATOR/VALUE forms, registration, profile editing, and a rescheduling form are later work.

See the [API contract](docs/API_CONTRACT.md), [backend handoff](docs/BACKEND_HANDOFF.md), and [milestone test evidence](../docs/TASKS_1_2_3_TEST_REPORT.md).
