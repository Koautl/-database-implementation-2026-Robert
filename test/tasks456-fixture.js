import mysql from 'mysql2/promise';
import { DateTime } from 'luxon';
import { randomInt } from 'node:crypto';

// Test-only dummy rows; never invoke against the presentation/production ODS.
export async function createFixture(config) {
  if (process.env.ALLOW_INTEGRATION_WRITES !== '1') throw new Error('Set ALLOW_INTEGRATION_WRITES=1 only for an isolated test ODS');
  const root = await mysql.createConnection({ ...config.db, user: process.env.SETUP_DB_USER || 'root', password: process.env.SETUP_DB_PASSWORD || '' });
  let day;
  for (;;) {
    day = DateTime.fromISO('2080-01-01').plus({ days: randomInt(10000) }).toISODate();
    const [[row]] = await root.execute('SELECT COUNT(*) AS n FROM Appointment WHERE StartDateTime >= ? AND StartDateTime < DATE_ADD(?, INTERVAL 1 DAY)', [day, day]);
    if (!Number(row.n)) break;
  }
  const [[version]] = await root.query('SELECT VERSION() AS version');
  for (const member of [1, 2, 3]) await root.execute(`INSERT INTO StaffSchedule
    (StaffID, ScheduleType, ScheduleDate, StartTime, EndTime, Reason)
    VALUES (?, 'DateAvailability', ?, '09:00:00', '18:00:00', 'Tasks 4–6 isolated fixture')`, [member, day]);
  const [statuses] = await root.query('SELECT StatusID, StatusName FROM AppointmentStatus');
  const ids = Object.fromEntries(statuses.map(s => [s.StatusName, s.StatusID]));
  const insert = async (customer, staff, time, status, appointmentDay = day) => {
    const [row] = await root.execute(`INSERT INTO Appointment (CustomerID, StaffID, ServiceID, LocationID,
      StartDateTime, EndDateTime, BookedPrice, BookedDurationMinutes, StatusID, Notes)
      VALUES (?, ?, 1, 1, ?, DATE_ADD(?, INTERVAL 45 MINUTE), 45, 45, ?, 'Tasks 4–6 isolated fixture')`,
      [customer, staff, appointmentDay + ' ' + time, appointmentDay + ' ' + time, ids[status]]);
    return String(row.insertId);
  };
  // Cancelled rows do not occupy the stylist. Identical start times exercise the
  // AppointmentID tie-breaker without creating overlapping active bookings.
  for (let i = 0; i < 61; i++) await insert(i % 2 + 1, i % 2 + 1, '09:00:00', 'Cancelled');
  const scheduledId = await insert(1, 1, '10:00:00', 'Scheduled');
  const foreignId = await insert(2, 2, '10:00:00', 'Confirmed');
  await insert(1, 1, '11:00:00', 'In Progress');
  const paidId = await insert(1, 1, '12:00:00', 'Completed');
  const noShowId = await insert(2, 2, '12:00:00', 'No-Show');
  for (const [amount, kind, status] of [[120, 'Charge', 'Succeeded'], [20, 'Refund', 'Succeeded'], [900, 'Charge', 'Failed']]) {
    await root.execute(`INSERT INTO PaymentTransaction (AppointmentID, Amount, TransactionType, PaymentMethodID,
      PaymentStatus, TransactionDate, RecordedByUserID) VALUES (?, ?, ?, 1, ?, ?, 7)`, [paidId, amount, kind, status, day + ' 12:50:00']);
  }
  // Payment and appointment dates deliberately differ for this deposit.
  await root.execute(`INSERT INTO PaymentTransaction (AppointmentID, Amount, TransactionType, PaymentMethodID,
    PaymentStatus, TransactionDate, RecordedByUserID) VALUES (?, 25, 'Charge', 1, 'Succeeded', ?, 7)`, [scheduledId, day + ' 08:00:00']);
  const futureAppointment = await insert(1, 1, '10:00:00', 'Cancelled', DateTime.fromISO(day).plus({ days: 1 }).toISODate());
  await root.execute(`INSERT INTO PaymentTransaction (AppointmentID, Amount, TransactionType, PaymentMethodID,
    PaymentStatus, TransactionDate, RecordedByUserID) VALUES (?, 10, 'Refund', 1, 'Succeeded', ?, 7)`, [futureAppointment, day + ' 15:00:00']);
  const [location] = await root.execute(`INSERT INTO Location (SalonName, AddressLine1, City, StateCode, Region, PostalCode, Phone, TimeZone)
    VALUES ('Empty test salon', '1 Test Street', 'Newark', 'NJ', 'Northeast', '07102', '555-0100', 'America/New_York')`);
  return { root, day, version: version.version, scheduledId, foreignId, noShowId, emptyLocationId: String(location.insertId) };
}
