# Performance evidence

Run `NODE_ENV=development npm run test:performance` after the large seed. The runner executes three representative ODS queries with MySQL 8 `EXPLAIN ANALYZE`, records the optimizer plan and the relevant index count in `performance/latest.json`, and includes a deep-offset page.

The index comparison is reproducible: run the command once, save the JSON, then temporarily mark one nonessential index invisible in an isolated copy of MySQL, rerun, and restore it. The application indexes are workload-specific: staff/date/status for overlap and calendars, customer/date for customer history, service/date/status for service reporting, payment date/status for revenue, and schedule staff/date/time for availability. Deep offset is retained for evidence; the application API bounds offsets at one million and returns stable ID tie-breakers. For a production-scale API, replace deep offsets with a cursor `(StartDateTime, AppointmentID)`.

Never run the large seed or index experiment against the presentation database.
