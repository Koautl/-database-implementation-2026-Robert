# Task 7: temporal history and audit screen

Robert Martinez-Olivera and Yaswanth Gosukonda

This branch is `Adding-Task-7`. It starts from the Tasks 4–6 tip and does not update `final/tasks-4-6-drilldowns-metadata`. Git cannot store the space in the title "Adding Task 7", so the branch name uses a hyphen.

The live appointment, customer, staff, service, schedule, payment, location, account, and workflow rows stay the current salon state. Each of those tables now has a parallel version table. A change closes the open version and opens the next one, including a change made directly in SQL. `AppointmentHistory` is unchanged and is still only the older event log.

`Role`, `AppointmentStatus`, `PaymentMethod`, and `WebSession` are not versioned. The first three are lookup labels. `WebSession` stores login cookies.

## Set it up

Use the Tasks 4–6 database and Node setup. Do not rerun the destructive full build.

```bash
npm ci
npm run setup:web
npm start
```

`setup:web` applies `schema/migrations/003_temporal_history.sql` again safely. It adds missing open versions and does not reset business rows. The web account can read the audit view. It cannot read `UserAccountVersion`, where password hashes are stored. The audit screen shows `(hidden)` for that attribute.

Open `http://localhost:3000`, sign in as staff or an administrator, and open Audit history. Search an appointment ID to see who changed it, when that version was valid, and the individual attributes that changed. Times are UTC. A customer account receives 403.

## Tests

```bash
npm test
ALLOW_INTEGRATION_WRITES=1 npm run test:tasks7
```

Use a disposable MySQL ODS. The Task 7 tests insert fictional appointments and one inactive user.
